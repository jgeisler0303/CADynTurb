% Unit tests for mpcController with a small turbine model, run with runtests('matlab/tests/test_mpcController.m')
code_dir= tempname; mkdir(code_dir)
clean= onCleanup(@() rmdir(code_dir, 's'));
[def, s, g]= ocpTestMPC('mpcctrl', code_dir);
[solver, sc]= ocpBuild(def);
F= ocpExplicitDynamics(g.model);
wind= @(t) 8 + 0.5*t;

%% above rated: rated speed and power, all solutions converged
o= struct('lambda_E', 0, 'log_trajectories', true);
[x, L]= closed_loop(mpcController(solver, sc, o), F, g, @(t) 15, [0.2; 42000; 0.12; 0; 1.2], 20);
assert(abs(x(5, end) - 1.25) < 0.02 && abs(97*x(2, end)*x(5, end)/5.3e6 - 1) < 0.01, 'end: %g rad/s, %g Nm', x(5, end), x(2, end))
assert(numel(L) == 200 && all([L.status] == 0) && all([L.fallback] == 0), 'status %s', mat2str(unique([L.status])))
assert(all(abs([L.vwind_mean] - 15) < 1e-9))

% the commands follow the prediction: next node of the first solution, without steps in between
assert(max(abs(x(2:3, 11) - L(1).traj.x(2:3, 2))./[47400; 0.7]) < 1e-9)
assert(all(abs(diff(x(3, :))) <= 0.14*0.01*1.001))

%% mean wind, prediction of the wind and stored energy table
T= struct('omega', [0.5; 1.5], 'v_mean', [5 20], 'v', {{[0 30], [0 30]}}, 'lamE', {{[1 1; 1 1]*0.8, [1 1; 1 1]*0.2}});
[~, L]= closed_loop(mpcController(solver, sc, struct('lambda_E', T, 'T_mean', 2, 'wind_decay_time', 1)), F, g, wind, [0.2; 2e4; 0; 0; 0.95], 4);
t= (0:39)*0.1;
assert(max(abs([L.vwind_mean] - (wind(t) + wind(max(t - 2, 0)))/2)) < 1e-9)
assert(max(abs([L.lambda_E] - (0.8 - 0.6*([L.vwind_mean] - 5)/15))) < 1e-9)
[~, L]= closed_loop(mpcController(solver, sc, struct('lambda_E', T, 'lambda_E_min', 0.75)), F, g, wind, [0.2; 2e4; 0; 0; 0.95], 0.1);
assert(L(1).lambda_E == 0.75)

%% estimator
est= struct('init', @(meas) 0, 'step', @(s, meas) deal(setfield(meas, 'vwind', 7), s + 1));
[~, L]= closed_loop(mpcController(solver, sc, struct('estimator', est)), F, g, wind, [0.2; 2e4; 0; 0; 0.95], 0.3);
assert(all([L.vwind] == 7))

%% a failed solution: the last good one is followed
bad= solver_with_failure(solver, 3);
c= mpcController(bad, sc, struct('lambda_E', 0, 'log_trajectories', true));
[x, L]= closed_loop(c, F, g, @(t) 15, [0.2; 42000; 0.12; 0; 1.2], 0.5);
assert(isequal([L.fallback], [0 0 1 0 0]))
assert(max(abs(x(2:3, 31) - L(2).traj.x(2:3, 3))./[47400; 0.7]) < 1e-9)

%% errors
for f= {@() mpcController(solver, sc, struct('dt', 0.03)), @() mpcController(solver, sc, struct('nothing', 1)), ...
        @() mpcController(solver, setfield(sc, 'x_names', {'a', 'b'})), @() closed_loop(mpcController(solver, setfield(sc, 'x_names', strrep(sc.x_names, 'tow_fa', 'x'))), F, g, wind, [0.2; 2e4; 0; 0; 0.95], 0.1)}
    msg= ''; try, f{1}(); catch e, msg= e.message; end
    assert(startsWith(msg, 'mpcController:'), 'message: %s', msg)
end

%% help functions
function [x, L]= closed_loop(c, F, g, wind, x0, T_end)
h= c.dt; n= round(T_end/h); x= zeros(5, n + 1); x(:, 1)= x0; L= {}; p= g.p_values;
for k= 1:n
    t= (k-1)*h; xk= x(:, k); p(1)= wind(t);
    meas= struct('t', t, 'vwind', wind(t), 'Tgen', xk(2), 'pitch', xk(3), 'tow_fa', xk(1), 'tow_fa_d', xk(4), 'phi_rot_d', xk(5));
    if k == 1, s= c.init(meas); end
    [cmd, s, info]= c.step(s, meas);
    if ~isempty(info), L{end+1}= info; end %#ok<AGROW>
    xk(2:3)= [cmd.Tgen; cmd.pitch]; x(2:3, k)= xk(2:3);
    f= @(x) full(F(x, [0; 0], p));
    k1= f(xk); k2= f(xk + h/2*k1); k3= f(xk + h/2*k2); k4= f(xk + h*k3);
    x(:, k+1)= xk + h/6*(k1 + 2*k2 + 2*k3 + k4);
end
L= [L{:}];
end
