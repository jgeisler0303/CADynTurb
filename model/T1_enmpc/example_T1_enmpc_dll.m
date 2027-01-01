%% Example: economic MPC as controller DLL in OpenFAST
% Compiles the MPC of example_T1_enmpc_ocp and its Kalman filter to a DLL, simulates the NREL 5 MW turbine at 8, 13 and 18 m/s
% and compares energy and loads with the standard controller in the same wind.
% One simulation per wind speed shows how the controller works, but does not prove an improvement: that needs several
% simulations with different wind at each wind speed (kpiPairedCompare).
%
% Run the whole script (F5) or section by section. The folder matlab must be on the path, see README. Linux only.
% Duration: 8 minutes; the first time 10 minutes more for the aerodynamic coefficients and 5 minutes for the simulations with
% the standard controller.

setupCADynTurb(true)
cdt_dir= getenv('CADYNTURB_DIR'); model_dir= fullfile(cdt_dir, 'model', 'T1_enmpc'); addpath(model_dir)
fst_file= fullfile(cdt_dir, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst');
out_dir= fullfile(model_dir, 'generated_mpc');
run_dir= fullfile(model_dir, 'generated_openfast', char(datetime('now', 'Format', 'yyyyMMdd-HHmmss')));   % results
cfg_dir= fullfile(run_dir, 'config'); log_dir= fullfile(run_dir, 'log'); mkdir(cfg_dir), mkdir(log_dir)

%% Simulations with OpenFAST and the standard controller at 8, 13 and 18 m/s
v= [8 13 18];
if ~isfolder(refSimSetDir('5MW-standard')), makeRefSimSet(fullfile(cdt_dir, 'ref_sim', 'openFAST_config_standard.xlsx'), '5MW-standard'), end
ref= cell(size(v));
for i= 1:numel(v), r= getRefSimSet('5MW-standard', sprintf('1p2_URef-%d_maininput.fst', v(i))); ref{i}= r.files{1}; end

%% MPC, Kalman filter and DLL
D= T1_enmpc_dll(T1_enmpc_settings(fst_file), fst_file, out_dir, ref); s= D.s;

%% One parameter file per wind speed
% The value of stored energy comes from a finished table. T1_enmpc_energy_table(D.g, s, 1) calculates it again after changes.
lambda_E= T1_enmpc_energy_table(D.g, s);
cfg_file= @(v) fullfile(cfg_dir, sprintf('v%d.cfg', v)); log_file= @(v) fullfile(log_dir, sprintf('v%d', v));
for i= 1:numel(v)
    set= struct('nlp_max_iter', 1, 'lambda_E', lambda_E, 'wind_decay_time', D.ekf(i).wind_decay_time, ...
        'gate_revolution', T1_enmpc_gate(D.ekf(i).v_mean), 'pitch_meas', true, 'notch_on', v(i) > 9.27, 'log_file', log_file(v(i)), ...
        'start_omega', D.start_omega, 'start_Tgen', D.start_Tgen);
    param= collectENMPCParams(D.build, D.scaled_ocp, D.ekf(i), set);
    writeModelParams(param, cfg_dir, fieldnames(param), sprintf('v%d.cfg', v(i)));
end

%% OpenFAST with the MPC, in the same wind
S= deriveSimSet('5MW-standard', fullfile(run_dir, 'sim'), struct('v', v, 'dll', D.build.dll, 'infile', cfg_file));

%% Results
% The first 30 s are left out: the simulation does not start in equilibrium with the turbulent wind.
% At 8 m/s the tower load is higher than with the standard controller, a known weakness of this controller in low wind.
clear d K M
for i= 1:numel(v)
    d{i, 1}= loadData(ref{i}); d{i, 2}= loadData(S.cases{i}); %#ok<SAGROW>
    for k= 1:2
        c= computeControlKPIs(d{i, k}, 'GB', s.get('GBRatio'), 'dTgen_max', s.get('dTgen_max'), 'dpitch_max_deg', s.get('dpitch_max')*180/pi);
        l= computeKPIs(d{i, k});
        K(i, k)= struct('energy', c.E_kWh, 'tower_DEL', l.TwrBsFA_del, 'blade_DEL', l.Flap_del, 'pitch_travel', c.Pitch_travel, 'max_speed', c.GenSpd_max); %#ok<SAGROW>
    end
    M(i)= computeMPCKPIs(loadENMPCLog(log_file(v(i))), d{i, 2}); %#ok<SAGROW>
end
q= {'energy', 'kWh'; 'tower_DEL', 'kNm'; 'blade_DEL', 'kNm'; 'pitch_travel', 'deg'; 'max_speed', 'rpm'};
rows= compose('%d m/s', v);
for j= 1:size(q, 1)
    x= reshape([K.(q{j, 1})], [], 2);
    fprintf('\n%s (%s)\n', strrep(q{j, 1}, '_', ' '), q{j, 2})
    disp(array2table([x 100*(x(:, 2)./x(:, 1) - 1)], 'VariableNames', {'standard', 'MPC', 'change in %'}, 'RowNames', rows))
end
disp(struct2table(M, 'RowNames', rows))   % one iteration per step: max_iter_share 1 is normal

%% Time series at 13 m/s, and the estimated wind speed
% The estimate is fast and noisy on purpose: a delay of the wind speed harms the MPC more than noise, which it smooths itself
% by the cost of the pitch rate. About a third of the noise comes from the blades passing through different wind (3 times per
% revolution), which the filter takes for changes of the wind speed. The rotor average does not contain it.
d_standard= d{2, 1}; d_mpc= d{2, 2};
figure
plot_timeseries_cmp(d_standard, d_mpc, {'RAWS', 'BlPitchC', 'LSSTipVxa', 'GenTq', 'GenPwr', 'TwrBsMyt'}, [], 'standard controller', 'MPC');
ctrl_log= loadENMPCLog(log_file(13));
figure, plot(ctrl_log.t, ctrl_log.vwind, d_mpc.Time, d_mpc.RAWS.Data), grid on
xlabel('time (s)'), ylabel('wind speed (m/s)'), legend('estimate of the Kalman filter', 'rotor average', 'Location', 'southoutside')
