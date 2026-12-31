%% Example: optimal control problem (OCP) of an economic MPC for the NREL 5 MW turbine
% Shows how T1_enmpc_ocp is built, what its solutions look like, and that it converges from all realistic initial states.
% The next examples use it as controller: example_T1_enmpc_mpc with a simple model, example_T1_enmpc_dll with OpenFAST.
%
% Run the whole script (F5) or section by section. The folder matlab must be on the path, see README.
% Duration: 5 minutes; the first time 10 minutes more for the aerodynamic coefficients.

setupCADynTurb(true)
model_dir= fullfile(getenv('CADYNTURB_DIR'), 'model', 'T1_enmpc'); addpath(model_dir)
fst_file= fullfile(getenv('CADYNTURB_DIR'), '5MW_Baseline', '5MW_Land_DLL_WTurb.fst');
out_dir= fullfile(model_dir, 'generated_mpc');

%% Settings, model and OCP
% The horizon is 60 s here, so that the turbine nearly reaches its new steady state. The MPC has 10 s.
s= T1_enmpc_settings(fst_file);
s= s.add('T_horizon', 60, 's', 'numerical', 'long enough for a complete transition');
s= s.add('nlp_max_iter', 300, '-', 'numerical', 'solve until converged');
[solver, scaled_ocp, def, g, s]= T1_enmpc_ocp(s, fst_file, out_dir);   % lists the limits and costs
disp(s.table())
x_names= scaled_ocp.x_names;
display= struct('name', {'phi_rot_d', 'theta', 'Tgen', 'P_gen', 'tow_fa'}, 'factor', {30/pi, -180/pi, 1e-3, 1e-6, 1}, ...
    'label', {'rotor (rpm)', 'pitch (deg)', 'torque (kNm)', 'power (MW)', 'tower (m)'});

%% Steady-state optimum at each wind speed
% The value of stored energy (lambda_E) is 1 below and 0 above rated wind speed.
v= 4:22;
P= repmat(scaled_ocp.p_values, 1, numel(v));
P(scaled_ocp.p_idx.vwind, :)= v; P(scaled_ocp.p_idx.gate_revolution, :)= T1_enmpc_gate(v); P(scaled_ocp.p_idx.lambda_E, :)= 0;
clear steady
for i= 1:numel(v)
    steady(i)= ocpSteadyOptimum(scaled_ocp, P(:, i), [], 2); %#ok<SAGROW> 2 start values per state
    lambda_E= ocpStoredEnergyValue(scaled_ocp, P(:, i), steady(i));
    P(scaled_ocp.p_idx.lambda_E, i)= min(max(lambda_E.mult, 0), 1);
end
X= [steady.x]; Y= [steady.y];
figure, tiledlayout(numel(display), 1, 'TileSpacing', 'compact', 'Padding', 'compact')
for d= display
    nexttile, all_names= [x_names(:); scaled_ocp.y_names(:)]; Z= [X; Y];
    plot(v, Z(find(strcmp(all_names, d.name), 1), :)*d.factor, '.-'), grid on, ylabel(d.label)
end
xlabel('wind speed (m/s)'), sgtitle('steady-state optimum')

%% One transition: from the steady state at 13 m/s to that at 15 m/s
i= find(v == 13); k= find(v == 15);
traj= ocpSolve(solver, scaled_ocp, steady(i).x, P(:, k));
fprintf('13 to 15 m/s: status %d (0: converged), %d iterations, %.2f s\n', traj.status, traj.sqp_iter, traj.time_wall)

%% The same with a 100 times higher cost of the tower motion: more pitch activity, the tower comes to rest sooner
% The weight is a parameter, so nothing has to be built again.
p= P(:, k); p(scaled_ocp.p_idx.w_tower)= 100*s.get('w_tower');
traj_tower= ocpSolve(solver, scaled_ocp, steady(i).x, p);
ocpPlotTrajectories({traj, traj_tower}, {'as set', '100 x w_tower'}, display, steady(k), 'Title', 'wind speed from 13 to 15 m/s');

%% Transitions from extreme but realistic states at all wind speeds
% The initial states are from simulations with the standard controller (T1_enmpc_envelope). Many of them above rated wind
% speed are beyond the soft limits of speed and power, that is intended. In low wind the pitch angle does not vary.
% T1_enmpc_envelope(sim_files) calculates them again from other simulations.
E= T1_enmpc_envelope(); n= height(E);
trajs= cell(n, 1); converged= false(n, 1); dist= nan(n, 1);
for j= 1:n
    k= find(v == E.v(j));
    x0= zeros(numel(x_names), 1);   % rates of torque and pitch are zero
    for f= {'tow_fa', 'tow_fa_d', 'phi_rot_d', 'Tgen', 'theta'}, x0(strcmp(x_names, f{1}))= E.(f{1})(j); end
    init= struct('x', steady(k).x + (x0 - steady(k).x).*exp(-scaled_ocp.t(:)'/5));   % start of the iteration: towards the optimum
    trajs{j}= ocpSolve(solver, scaled_ocp, x0, P(:, k), init);
    converged(j)= trajs{j}.status == 0;
    dist(j)= max(abs(trajs{j}.x(:, end) - steady(k).x)./scaled_ocp.Sx);
end
fprintf('%d of %d transitions converged\n', sum(converged), n)

for vi= [8 11 13 18]
    ocpPlotTrajectories(trajs(E.v == vi), {}, display, steady(v == vi), 'Title', sprintf('%d m/s, all initial states', vi));
end
figure, semilogy(E.v(converged), dist(converged), 'o', E.v(~converged), dist(~converged), 'rx'), grid on
xlabel('wind speed (m/s)'), ylabel('largest scaled distance from the steady-state optimum after 60 s')
title(sprintf('%d of %d transitions converged', sum(converged), n))
