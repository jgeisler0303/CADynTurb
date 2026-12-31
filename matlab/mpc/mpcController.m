function ctrl= mpcController(solver, scaled_ocp, opts)
% MPC with a solver from ocpBuild as controller for simulateController. It solves the OCP every time step of the OCP (e.g.
% 0.1 s) and is called every time step of the simulation (e.g. 0.01 s). In between, torque and pitch follow a cubic polynomial
% through the values and rates of the current and the next node of the OCP. DISCON_ENMPC.cpp works in the same way.
%
% The inputs of the OCP model must be turned into states (ocpInputsToStates), so that the OCP has the states Tgen, theta
% (negative to feather), dTgen and dtheta. They are taken from the controller's own commands, all other states from the
% measurements of the same name.
%
% opts: optional struct
%   .dt              time step of the simulation (s), default 0.01
%   .p               parameter vector, default scaled_ocp.p_values; vwind and lambda_E are set in every step
%   .lambda_E        for an OCP with the parameter lambda_E: number or table from ocpStoredEnergyTable, default 1
%   .lambda_E_min    lower limit for values from the table, default 0
%   .lambda_E_clamp  limit values from the table to 0 ... 1, default true
%   .T_mean          the mean wind speed is that of the last T_mean seconds, default 300
%   .wind_decay_time prediction of the wind: it returns to its mean with this time constant (s). Default inf: constant wind
%   .estimator       struct with .init(meas) -> s and .step(s, meas) -> [meas, s], called in every time step; it can replace
%                    measurements, e.g. by the estimates of a Kalman filter. Default: exact measurements
%   .internal_states struct with the start values of states that only the controller knows (ocpAddFilterState)
%   .log_trajectories  also log the predicted trajectories, default false
%
% Start of each iteration: the last solution, shifted by one step. A solution that has only reached the iteration limit is
% used, that is normal with few iterations per step. After any other failure the last solution is followed further.
%
% Log (one entry per solution): status, iterations, fallback (1: last solution used), max_iter_reached, time (s), vwind,
% rot_speed, vwind_mean, lambda_E, and traj (.t, .x, .u) with log_trajectories
o= struct('dt', 0.01, 'p', scaled_ocp.p_values, 'lambda_E', 1, 'lambda_E_min', 0, 'lambda_E_clamp', true, 'T_mean', 300, ...
    'wind_decay_time', inf, 'estimator', [], 'internal_states', struct(), 'log_trajectories', false);
if nargin > 2
    for f= fieldnames(opts)'
        if ~isfield(o, f{1}), error('mpcController: unknown option "%s"', f{1}), end
        o.(f{1})= opts.(f{1});
    end
end
if ~all(ismember({'Tgen', 'theta', 'dTgen', 'dtheta'}, scaled_ocp.x_names)), error('mpcController: the OCP needs the states Tgen, theta, dTgen and dtheta, see ocpInputsToStates'), end
o.dt_mpc= scaled_ocp.time_steps(1);
o.n_sub= round(o.dt_mpc/o.dt);
if abs(o.n_sub*o.dt - o.dt_mpc) > 1e-9*o.dt_mpc, error('mpcController: the time step of the OCP (%g s) is not a multiple of %g s', o.dt_mpc, o.dt), end
if numel(o.p) ~= numel(scaled_ocp.p_values), error('mpcController: opts.p needs %d values', numel(scaled_ocp.p_values)), end
if ~isfield(scaled_ocp.p_idx, 'lambda_E') && nargin > 2 && isfield(opts, 'lambda_E'), error('mpcController: the OCP has no parameter lambda_E'), end

ctrl.dt= o.dt;
ctrl.init= @(meas) start(meas, o);
ctrl.step= @(state, meas) step(state, meas, solver, scaled_ocp, o);
end

function s= start(meas, o)
% a: present position and rate of torque and pitch, theta is negative towards feather
a= struct('Tgen', meas.Tgen, 'theta', -mean(meas.pitch), 'dTgen', 0, 'dtheta', 0);
s= struct('k', 0, 'a', a, 'a_start', a, 'a_next', a, 'sol', [], 'n_fail', 0, 'internal', o.internal_states, 'est', [], ...
    't', [], 'v', [], 'int_v', []);
if ~isempty(o.estimator), s.est= o.estimator.init(meas); end
end

function [cmd, s, info]= step(s, meas, solver, sc, o)
if ~isempty(o.estimator), [meas, s.est]= o.estimator.step(s.est, meas); end
% wind history for the mean
if isempty(s.t), s.int_v= 0; else, s.int_v(end+1)= s.int_v(end) + (meas.t - s.t(end))*(meas.vwind + s.v(end))/2; end
s.t(end+1)= meas.t; s.v(end+1)= meas.vwind;

cmd= struct('Tgen', s.a.Tgen, 'pitch', -s.a.theta);
info= [];
if mod(s.k, o.n_sub) == 0
    [s, info]= solve(s, meas, solver, sc, o);
    s.a_start= s.a;
end
s.a= interpolate(s.a_start, s.a_next, o.dt_mpc, (mod(s.k, o.n_sub) + 1)*o.dt);
s.k= s.k + 1;
end

function [s, info]= solve(s, meas, solver, sc, o)
x0= zeros(numel(sc.x_names), 1);
for i= 1:numel(x0)
    n= sc.x_names{i};
    if isfield(s.a, n), x0(i)= s.a.(n);
    elseif isfield(s.internal, n), x0(i)= s.internal.(n);
    elseif isfield(meas, n), x0(i)= meas.(n);
    else, error('mpcController: no measurement for the state "%s"', n)
    end
end
v= meas.vwind;
v_mean= trailing_mean(s, o.T_mean);
P= repmat(o.p(:), 1, sc.N + 1);
P(sc.p_idx.vwind, :)= v_mean + (v - v_mean)*exp(-sc.t/o.wind_decay_time);
if isinf(o.wind_decay_time), P(sc.p_idx.vwind, :)= v; end
lambda_E= NaN;
if isfield(sc.p_idx, 'lambda_E')
    lambda_E= o.lambda_E;
    if isstruct(lambda_E), lambda_E= max(ocpStoredEnergyLookup(lambda_E, meas.phi_rot_d, v, v_mean, o.lambda_E_clamp), o.lambda_E_min); end
    P(sc.p_idx.lambda_E, :)= lambda_E;
end
init= [];
if ~isempty(s.sol)
    init.x= [x0 s.sol.x(:, 3:end) s.sol.x(:, end)];
    init.u= [s.sol.u(:, 2:end) s.sol.u(:, end)];
end
tr= ocpSolve(solver, sc, x0, P, init);
max_iter_reached= tr.status == 2 && all(isfinite([tr.x(:); tr.u(:)]));
info= struct('status', tr.status, 'iterations', tr.sqp_iter, 'fallback', 0, 'max_iter_reached', double(max_iter_reached), ...
    'time', tr.time_tot, 'vwind', v, 'rot_speed', meas.phi_rot_d, 'vwind_mean', v_mean, 'lambda_E', lambda_E);
if tr.status == 0 || max_iter_reached || isempty(s.sol)
    s.sol= struct('x', tr.x, 'u', tr.u);
    s.n_fail= 0;
else
    info.fallback= 1;
    s.n_fail= s.n_fail + 1;
end
x_next= s.sol.x(:, min(s.n_fail + 2, end));
for f= fieldnames(s.a)', s.a_next.(f{1})= x_next(strcmp(sc.x_names, f{1})); end
for f= fieldnames(s.internal)', s.internal.(f{1})= x_next(strcmp(sc.x_names, f{1})); end
if o.log_trajectories, info.traj= struct('t', meas.t + sc.t, 'x', tr.x, 'u', tr.u); end
end

function m= trailing_mean(s, T)
if numel(s.t) < 2, m= s.v(end); return, end
t0= max(s.t(end) - T, s.t(1));
m= (s.int_v(end) - interp1(s.t, s.int_v, t0))/(s.t(end) - t0);
end

function a= interpolate(a0, a1, T, t)
% torque and pitch at the time t: cubic polynomial through their values and rates at 0 (a0) and T (a1)
x= t/T;
h= [2*x^3 - 3*x^2 + 1, T*(x^3 - 2*x^2 + x), -2*x^3 + 3*x^2, T*(x^3 - x^2)];
dh= [(6*x^2 - 6*x)/T, 3*x^2 - 4*x + 1, (-6*x^2 + 6*x)/T, 3*x^2 - 2*x];
for n= {'Tgen', 'theta'}
    v= n{1}; r= ['d' v];
    c= [a0.(v) a0.(r) a1.(v) a1.(r)];
    a.(v)= c*h'; a.(r)= c*dh';
end
end
