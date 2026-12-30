function [d_out, cpu_time, int_err, n_steps, n_backsteps, n_sub_steps, Q, R, x_end_est, P_end, ctrl_log]= run_simulation(model, d_in, param, opts, step_predict, do_est, Q, R, N, x0_est_, P0, controller)
% controller (optional): sets generator torque and pitch before each step, see simulateController

sys_mex= str2func([model '_mex']);
get_ekf_config= str2func([model '_ekf_config']);
ekf_mex= str2func([model '_ekf_mex']);

if ~exist('step_predict', 'var') || isempty(step_predict)
    step_predict= 0;
end
if ~exist('do_est', 'var')
    do_est= 0;
end
if ~exist('N', 'var')
    N= [];
end
if ~exist('opts', 'var') || isempty(opts)
    % standard
    % opts= struct('StepTol', 1e-8, 'AbsTol', 1e-6, 'RelTol', 1e-6, 'hminmin', 1E-8, 'jac_recalc_step', 4, 'max_steps', 10);
    % one step
    opts= struct('StepTol', 1e6, 'AbsTol', 1e6, 'RelTol', 1e6, 'hminmin', 1E-8, 'jac_recalc_step', 10, 'max_steps', 2);
end
if ~exist('P0', 'var')
    P0= [];
end

if endsWith(model, 'RK1')
    ode1 = true;
    model_indices_ode1
    indices_script_name = 'model_indices_ode1';
else
    ode1 = false;
    model_indices
    indices_script_name = 'model_indices';
end

ctrl_log= [];
with_ctrl= exist('controller', 'var') && ~isempty(controller);
if with_ctrl && (step_predict || do_est)
    error('run_simulation: a controller cannot be combined with step_predict or do_est')
end

t= d_in.Time;
dt= t(2)-t(1);
param.ts= dt;
nt= length(t);

if ~isfield(param, 'Tadapt') || isempty(param.Tadapt)
    param.Tadapt= -1;
end
if ~isfield(param, 'adaptScale') || isempty(param.adaptScale)
    param.adaptScale= ones(1, ny);
end

[x_ref, u, y_meas, x0_est]= convertFAST_CADyn(d_in, param, do_est | step_predict, indices_script_name);
if ode1
    x= x_ref;
    xdot= zeros(nx, size(x_ref, 2));
else
    q= x_ref(1:nq, :);
    dq= x_ref(nq+1:end, :);
    ddq= zeros(size(q));
end

if exist('x0_est_', 'var') && ~isempty(x0_est_)
    x0_est= x0_est_;
end

if do_est
    if ~isnan(x0_est)
        if ode1
            x_ref(:, 1)= x0_est;
        else
            q(:, 1)= x0_est(1:nq);
            dq(:, 1)= x0_est((nq+1):end);
        end
    end
    ekf_config= get_ekf_config();
    if ~isfield(param, 'fixedQxx') || isempty(param.fixedQxx)
        if ode1
            param.fixedQxx= zeros(nx, 1);
        else
            param.fixedQxx= zeros(length(ekf_config.estimated_states), 1);
        end
    end
    if ~isfield(param, 'fixedRxx') || isempty(param.fixedRxx)
        param.fixedRxx= zeros(ny, 1);
    end
    u_offset= 1;
else
    u_offset= 0;
end

cpu_time= zeros(1, nt);
int_err= zeros(1, nt);
n_steps= zeros(1, nt);
n_backsteps= zeros(1, nt);
n_sub_steps= zeros(1, nt);

y_pred= zeros(ny, nt);
Sigma_est= [];

tic
if do_est<2
    if ~ode1
        % initial value for accelration should be consistent
        [~, ~, ddq(:, 1)]= ...
            sys_mex(q(:, 1), dq(:, 1), ddq(:, 1), u(:, 1), param, t(2)-t(1), opts);
    end

    if with_ctrl
        % outputs at the start: the mex without time step
        if ode1
            [~, xdot_1]= sys_mex(x(:, 1), xdot(:, 1), u(:, 1), param, t(2)-t(1), opts);
            y_pred(:, 1)= sys_mex(x(:, 1), xdot_1, u(:, 1), param);
        else
            y_pred(:, 1)= sys_mex(q(:, 1), dq(:, 1), ddq(:, 1), u(:, 1), param);
        end
        if exist('in_theta_idx', 'var')
            pitch_idx= in_theta_idx;
        elseif exist('in_theta1_idx', 'var')
            pitch_idx= [in_theta1_idx in_theta2_idx in_theta3_idx];
        else
            error('run_simulation: a controller needs a model with the input theta or theta1 to theta3')
        end
        if abs(controller.dt/dt - 1) > 1e-6
            error('run_simulation:controllerStep', 'the controller runs every %g s, but the time step of d_in is %g s', controller.dt, dt)
        end
        if isfield(controller, 'close'), closer= onCleanup(controller.close); end %#ok<NASGU>
        if ~ismember('RAWS', gettimeseriesnames(d_in))
            error('run_simulation: d_in needs the wind speed RAWS')
        end
        ctrl_info= cell(1, nt);
        ctrl_state= [];
    end
    
    for i= 2:nt
        if with_ctrl
            if ode1, x_ctrl= x(:, i-1); else, x_ctrl= [q(:, i-1); dq(:, i-1)]; end
            meas= measurements(t(i-1), d_in.RAWS.Data(i-1), x_ctrl, y_pred(:, i-1), state_names, output_names, param);
            meas.Tgen= u(in_Tgen_idx, i-1);
            meas.pitch= -u(pitch_idx, i-1)';
            if i==2, ctrl_state= controller.init(meas); end
            [cmd, ctrl_state, ctrl_info{i-1}]= controller.step(ctrl_state, meas);
            u(in_Tgen_idx, i)= cmd.Tgen;
            u(pitch_idx, i)= -cmd.pitch;
        end
        if ode1
            if step_predict
                x_in= x_ref(:, i-1);
            else
                x_in= x(:, i-1);
            end
            [x(:, i), xdot(:, i), y_pred(:, i), AB, CD, res, cpu_time(i), int_err(i), n_steps(i), n_backsteps(i), n_sub_steps(i)]= ...
                sys_mex(x_in, xdot(:, i-1), u(:, i-u_offset), param, t(i)-t(i-1), opts);
        else
            if step_predict
                q_in= x_ref(1:nq, i-1);
                dq_in= x_ref(nq+1:end, i-1);
            else
                q_in= q(:, i-1);
                dq_in= dq(:, i-1);
            end
            [q(:, i), dq(:, i), ddq(:, i), y_pred(:, i), AB, CD, res, cpu_time(i), int_err(i), n_steps(i), n_backsteps(i), n_sub_steps(i)]= ...
                sys_mex(q_in, dq_in, ddq(:, i-1), u(:, i-u_offset), param, t(i)-t(i-1), opts);
        end

        if ~res
            if with_ctrl, warning('run_simulation:stepFailed', 'integration failed at t = %g s, the results after that are zero', t(i)), end
            break
        end
    
        if do_est
            if ode1
                error('not implemented')
            else
                [q(:, i), dq(:, i), Sigma_est, Q, R]= ...
                    EKF_autotuning(q(:, i), dq(:, i), y_pred(:, i), y_meas(:, i), param, ekf_config, Sigma_est, AB, CD, Q, R, N, t(i));
            end
        end
    end
    P_end = Sigma_est;
    if with_ctrl, ctrl_log= collect_log(t, ctrl_info); end
else
    if ode1
        [x, ~, y_pred, Q, R, cpu_time, d_norm, p_xx, r_xx, s_xx, P_end]= ekf_mex(x(:, 1), u, y_meas, param, dt, ekf_config.x_ul, ekf_config.x_ll, Q, R, param.Tadapt, param.adaptScale, param.fixedQxx, param.fixedRxx, opts, P0);
    else
        [q, dq, ~, y_pred, Q, R, cpu_time, d_norm, p_xx, r_xx, s_xx, P_end]= ekf_mex(q(:, 1), dq(:, 1), u, y_meas, param, dt, ekf_config.x_ul, ekf_config.x_ll, Q, R, param.Tadapt, param.adaptScale, param.fixedQxx, param.fixedRxx, opts, P0);
    end
end
toc
y_pred(:, 1)= y_pred(:, 2);

if step_predict
    d_out.x= x_ref;
    if ode1
        d_out.x_pred= x;
    else
        d_out.x_pred= [q; dq];
    end
    d_out.y= y_meas;
    d_out.y_pred= y_pred;    
else
    if ode1
        d_out= convertFAST_CADyn(t, x, [], xdot, u, y_pred, param, indices_script_name);
    else
        d_out= convertFAST_CADyn(t, q, dq, ddq, u, y_pred, param,indices_script_name);
    end
    if do_est==2
        d_out= add_timeseries(d_out, 'd_norm', '-', d_norm');
        d_out= add_timeseries(d_out, 'p_xx', '-', p_xx');
        d_out= add_timeseries(d_out, 'r_xx', '-', r_xx');
        d_out= add_timeseries(d_out, 's_xx', '-', s_xx');
    end
    if ode1
        x_end_est= x(:, end);
    else
        x_end_est= [q(:, end); dq(:, end)];
    end
end
end

function meas= measurements(t, vwind, x, y, state_names, output_names, param)
meas= struct();
for i= 1:numel(output_names), meas.(output_names{i})= y(i); end
for i= 1:numel(state_names), meas.(state_names{i})= x(i); end
meas.t= t;
meas.vwind= vwind;
if isfield(meas, 'phi_rot_d')
    meas.rot_speed= meas.phi_rot_d;
    if ~isfield(meas, 'gen_speed'), meas.gen_speed= param.GBRatio*meas.phi_rot_d; end
end
end

function ctrl_log= collect_log(t, info)
% steps without log entry are left out; numbers become row vectors, everything else cells
k= find(~cellfun(@isempty, info));
ctrl_log= struct('t', reshape(t(k), 1, []));
for i= 1:numel(k)
    for f= fieldnames(info{k(i)})'
        v= info{k(i)}.(f{1});
        is_num= (isnumeric(v) || islogical(v)) && isscalar(v);
        if ~isfield(ctrl_log, f{1})
            if is_num, ctrl_log.(f{1})= nan(1, numel(k)); else, ctrl_log.(f{1})= cell(1, numel(k)); end
        end
        if iscell(ctrl_log.(f{1})), ctrl_log.(f{1}){i}= v; else, ctrl_log.(f{1})(i)= v; end
    end
end
end
