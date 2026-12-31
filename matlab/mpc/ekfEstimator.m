function est= ekfEstimator(ekf, dt)
% Kalman filter as estimator for mpcController (opts.estimator): it replaces the exact wind speed and states of the simulation
% by estimates from the measured outputs, torque and pitch. DISCON_ENMPC.cpp works in the same way.
%
% ekf  .dir, .name    folder of the generated and compiled code and name of the estimator model, with the inputs dvwind, Tgen
%                     and theta and the state vwind
%      .param         its parameters
%      .Q0, .R0       start values of the covariances
%      .q_wind        variance of the change of wind speed per time step
%      .T_adapt       time constant with which the other covariances are adapted (s)
%      e.g. from T1_enmpc_ekf
% dt   time step of the simulation (s), default 0.01
%
% The filter starts with the exact wind speed and rotor speed; all other states start with 0.
if nargin < 2, dt= 0.01; end
old= cd(ekf.dir); c= onCleanup(@() cd(old));   % files of this model
m= read_model();
cfg= feval([ekf.name '_ekf_config']);
m.mex= str2func([ekf.name '_ekf_mex']);
m.param= ekf.param; m.param.ts= dt; m.dt= dt;
m.x_ul= cfg.x_ul; m.x_ll= cfg.x_ll; m.T_adapt= ekf.T_adapt;
m.fixed_Q= ekf.q_wind*double(cfg.estimated_states == m.x.vwind);
m.opts= struct('StepTol', 1e6, 'AbsTol', 1e6, 'RelTol', 1e6, 'hminmin', 1E-8, 'jac_recalc_step', 10, 'max_steps', 2);   % as run_simulation
est.init= @(meas) start(m, meas, ekf);
est.step= @(s, meas) step(m, s, meas);
end

function s= start(m, meas, ekf)
x= zeros(2*m.nq, 1); x(m.x.vwind)= meas.vwind; x(m.x.phi_rot_d)= meas.phi_rot_d;
s= struct('q', x(1:m.nq), 'dq', x(m.nq+1:end), 'ddq', zeros(m.nq, 1), 'P', [], 'Q', ekf.Q0, 'R', ekf.R0, 'first', true);
end

function [meas, s]= step(m, s, meas)
if ~s.first
    u= zeros(m.nu, 1); u(m.u.Tgen)= meas.Tgen; u(m.u.theta)= -mean(meas.pitch);
    y= cellfun(@(n) meas.(n), m.y_names(:));
    [q, dq, ddq, ~, s.Q, s.R, ~, ~, ~, ~, ~, s.P]= m.mex(s.q, s.dq, [u u], [y y], m.param, m.dt, m.x_ul, m.x_ll, s.Q, s.R, m.T_adapt, ...
        ones(1, numel(y)), m.fixed_Q, zeros(numel(y), 1), m.opts, s.P, s.ddq);
    s.q= q(:, 2); s.dq= dq(:, 2); s.ddq= ddq(:, 2);
end
s.first= false;
x= [s.q; s.dq];
for n= fieldnames(m.x)', meas.(n{1})= x(m.x.(n{1})); end
meas.rot_speed= meas.phi_rot_d;
end

function m= read_model()
nq= []; nu= []; state_names= {}; input_names= {}; output_names= {};
model_indices
m= struct('nq', nq, 'nu', nu, 'y_names', {output_names}, 'x', index(state_names), 'u', index(input_names));
end

function i= index(names)
i= cell2struct(num2cell(1:numel(names))', names(:));
end
