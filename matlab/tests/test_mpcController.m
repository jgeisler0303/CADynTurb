% Unit tests for mpcController with a small turbine model, run with runtests('matlab/tests/test_mpcController.m')
code_dir= tempname; mkdir(code_dir)
clean= onCleanup(@() rmdir(code_dir, 's'));
[def, s, g]= ocpTestMPC('mpcctrl', code_dir);
[solver, sc]= ocpBuild(def);
i= g.idx; i_cmd= [i.Tgen i.theta];
wind= @(t) 8 + 0.5*t;

%% above rated: rated speed and power, all solutions converged
o= struct('lambda_E', 0, 'log_trajectories', true);
[x, L]= ocpTestClosedLoop(mpcController(solver, sc, o), g, @(t) 15, [0.2; 42000; -0.12; 0; 1.2], 20);
om= x(i.phi_rot_d, end); Tgen= x(i.Tgen, end);
assert(abs(om - 1.25) < 0.02 && abs(97*Tgen*om/5.3e6 - 1) < 0.01, 'end: %g rad/s, %g Nm', om, Tgen)
assert(x(i.theta, end) < -0.05, 'theta must be negative above rated')
assert(numel(L) == 200 && all([L.status] == 0) && all([L.fallback] == 0), 'status %s', mat2str(unique([L.status])))
assert(all(abs([L.vwind_mean] - 15) < 1e-9))

% the commands follow the prediction: next node of the first solution, without steps in between
assert(max(abs(x(i_cmd, 11) - L(1).traj.x(i_cmd, 2))./[47400; 0.7]) < 1e-9)
assert(all(abs(diff(x(i.theta, :))) <= 0.14*0.01*1.001))

%% mean wind, prediction of the wind and stored energy table
T= struct('omega', [0.5; 1.5], 'v_mean', [5 20], 'v', {{[0 30], [0 30]}}, 'lamE', {{[1 1; 1 1]*0.8, [1 1; 1 1]*0.2}});
[~, L]= ocpTestClosedLoop(mpcController(solver, sc, struct('lambda_E', T, 'T_mean', 2, 'wind_decay_time', 1)), g, wind, [0.2; 2e4; 0; 0; 0.95], 4);
t= (0:39)*0.1;
assert(max(abs([L.vwind_mean] - (wind(t) + wind(max(t - 2, 0)))/2)) < 1e-9)
assert(max(abs([L.lambda_E] - (0.8 - 0.6*([L.vwind_mean] - 5)/15))) < 1e-9)
[~, L]= ocpTestClosedLoop(mpcController(solver, sc, struct('lambda_E', T, 'lambda_E_min', 0.75)), g, wind, [0.2; 2e4; 0; 0; 0.95], 0.1);
assert(L(1).lambda_E == 0.75)

%% estimator
est= struct('init', @(meas) 0, 'step', @(s, meas) deal(setfield(meas, 'vwind', 7), s + 1));
[~, L]= ocpTestClosedLoop(mpcController(solver, sc, struct('estimator', est)), g, wind, [0.2; 2e4; 0; 0; 0.95], 0.3);
assert(all([L.vwind] == 7))

%% a failed solution: the last good one is followed
bad= solver_with_failure(solver, 3);
c= mpcController(bad, sc, struct('lambda_E', 0, 'log_trajectories', true));
[x, L]= ocpTestClosedLoop(c, g, @(t) 15, [0.2; 42000; -0.12; 0; 1.2], 0.5);
assert(isequal([L.fallback], [0 0 1 0 0]))
assert(max(abs(x(i_cmd, 31) - L(2).traj.x(i_cmd, 3))./[47400; 0.7]) < 1e-9)

%% errors
for f= {@() mpcController(solver, sc, struct('dt', 0.03)), @() mpcController(solver, sc, struct('nothing', 1)), ...
        @() mpcController(solver, setfield(sc, 'x_names', {'a', 'b'})), @() ocpTestClosedLoop(mpcController(solver, setfield(sc, 'x_names', strrep(sc.x_names, 'tow_fa', 'x'))), g, wind, [0.2; 2e4; 0; 0; 0.95], 0.1)}
    msg= ''; try, f{1}(); catch e, msg= e.message; end
    assert(startsWith(msg, 'mpcController:'), 'message: %s', msg)
end
