%% Example: economic MPC with a simple model as turbine
% The OCP of example_T1_enmpc_ocp as controller of the model T1 (tower and rotor) in turbulent wind of 13 m/s, first with exact
% states and wind speed, then with those estimated by a Kalman filter. It is a quick test before the simulation with OpenFAST
% (example_T1_enmpc_dll).
%
% Run the whole script (F5) or section by section. The folder matlab must be on the path, see README. Linux only.
% Duration: 5 minutes; the first time 10 minutes more for the aerodynamic coefficients and 8 minutes for the simulations with
% OpenFAST, from which the wind and the settings of the filter are taken.

setupCADynTurb(true)
cdt_dir= getenv('CADYNTURB_DIR'); model_dir= fullfile(cdt_dir, 'model', 'T1_enmpc'); addpath(model_dir)
fst_file= fullfile(cdt_dir, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst');
out_dir= fullfile(model_dir, 'generated_mpc');
T_sim= 200;   % s

%% Simulations with OpenFAST and the standard controller at 8, 13 and 18 m/s
if ~isfolder(refSimSetDir('5MW-examples')), makeRefSimSet(fullfile(cdt_dir, 'ref_sim', 'openFAST_config_examples.xlsx'), '5MW-examples'), end
ref= getRefSimSet('5MW-examples', '1p2_URef-13_maininput.fst');
d_ref= getsampleusingtime(loadData(ref.files{1}), 0, T_sim);

%% MPC and Kalman filter
[solver, scaled_ocp, def, g, s]= T1_enmpc_ocp(T1_enmpc_settings(fst_file), fst_file, out_dir);
ekf= T1_enmpc_ekf(g, s, out_dir, ref.files{1});

%% Model T1 as turbine
sim_dir= fullfile(model_dir, 'generated_T1');
P= load(fullfile(out_dir, 'params.mat'));
param= P.param; param.GenEff= s.get('GenEff');
files= {'_direct.hpp', '_param.hpp', 'model_indices.m', 'model_parameters.m'};
genCode(fullfile(cdt_dir, 'model', 'T1', 'T1.mac'), sim_dir, files, param, P.tw_sid, P.bd_sid, [0 1])
compileModel('T1', fullfile(cdt_dir, 'model', 'T1'), sim_dir, files)

%% Settings of the controller
% The value of stored energy comes from a finished table. T1_enmpc_energy_table(g, s, 1) calculates it again after changes.
opts= struct('lambda_E', T1_enmpc_energy_table(g, s));
opts.wind_decay_time= ekf.wind_decay_time;
opts.p= scaled_ocp.p_values; opts.p(scaled_ocp.p_idx.gate_revolution)= T1_enmpc_gate(ekf.v_mean);
opts.log_trajectories= true;

%% Closed loop with exact states, then with the Kalman filter
old_dir= cd(sim_dir);   % simulateController needs the files of the model T1
[d_exact, log_exact]= simulateController('T1', mpcController(solver, scaled_ocp, opts), d_ref, param);
opts.estimator= ekfEstimator(ekf);
[d_ekf, log_ekf]= simulateController('T1', mpcController(solver, scaled_ocp, opts), d_ref, param);
cd(old_dir)

%% Results
% The first 30 s are left out.
kpis= @(d) computeControlKPIs(d, 'GB', s.get('GBRatio'), 'dTgen_max', s.get('dTgen_max'), 'dpitch_max_deg', s.get('dpitch_max')*180/pi);
disp(struct2table([kpis(d_exact) kpis(d_ekf)], 'RowNames', {'exact states', 'Kalman filter'}))
disp(struct2table([computeMPCKPIs(log_exact, d_exact) computeMPCKPIs(log_ekf, d_ekf)], 'RowNames', {'exact states', 'Kalman filter'}))
figure('Position', [100 50 900 850])
plot_timeseries_cmp(d_exact, d_ekf, {'RAWS', 'BlPitchC', 'LSSTipVxa', 'GenTq', 'GenPwr', 'Q_TFA1'}, [], 'exact states', 'Kalman filter');

%% Estimated wind speed, and one predicted trajectory
% The estimate is about 0.2 m/s too high, because the coefficients of the model T1 differ slightly from those of the filter.
[~, k]= min(abs(log_ekf.t - 45)); traj= log_ekf.traj{k};
figure, tiledlayout(3, 1, 'TileSpacing', 'compact', 'Padding', 'compact')
nexttile, plot(log_ekf.t, log_ekf.vwind, d_ekf.Time, d_ekf.RAWS.Data), grid on, ylabel('wind speed (m/s)'), legend('estimated', 'exact', 'Location', 'best')
for f= {'theta', 'BlPitchC', -180/pi, 'pitch (deg)'; 'phi_rot_d', 'LSSTipVxa', 30/pi, 'rotor (rpm)'}'
    nexttile, plot(d_ekf.Time, d_ekf.(f{2}).Data, traj.t, traj.x(strcmp(scaled_ocp.x_names, f{1}), :)*f{3}, '--', 'LineWidth', 1)
    grid on, xlim([35 60]), ylabel(f{4}), legend('simulated', 'predicted at 45 s', 'Location', 'best')
end
xlabel('time (s)')
