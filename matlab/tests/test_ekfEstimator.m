% Unit test for ekfEstimator with the model T1_est generated in a temporary folder, run with
% runtests('matlab/tests/test_ekfEstimator.m'). Needs Maxima and a C++ compiler.
repo= fileparts(fileparts(fileparts(mfilename('fullpath'))));
d= tempname; mkdir(d)
old_dir= pwd;
cleaner= onCleanup(@() cellfun(@feval, {@() cd(old_dir), @() clear('T1_est_mex', 'T1_est_ekf_mex'), @() rmdir(d, 's')}));
files= {'_direct.hpp', '_param.hpp', 'model_indices.m', 'model_parameters.m'}; model_dir= fullfile(repo, 'model', 'T1_est');
[param, ~, tw_sid, bd_sid]= FAST2CADynTurb(fullfile(repo, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst'), {[1 -2]}, 1);
genCode(fullfile(model_dir, 'T1_est.mac'), d, files, param, tw_sid, bd_sid, [0 1])
copyfile(fullfile(model_dir, 'T1_est_Externals.hpp'), d), copyfile(fullfile(model_dir, 'T1_est_ekf_config.m'), d)
compileModel('T1_est', model_dir, d, files)

% 40 seconds of measurements, simulated with the same model
t= (0:0.01:40)';
d_in= tscollection(t);
d_in= add_timeseries(d_in, 'RAWS', 'm/s', 13 + sin(t/3));
d_in= add_timeseries(d_in, 'GenTq', 'kNm', 40 + sin(2*t));
d_in= add_timeseries(d_in, 'BlPitchC', 'deg', 6 + cos(t));
d_in= add_timeseries(d_in, 'LSSTipVxa', 'rpm', 12 + 0*t);
d_in= add_timeseries(d_in, 'LSSTipPxa', 'deg', mod(72*t, 360));
d_in= add_timeseries(d_in, 'Q_TFA1', 'm', 0.2 + 0*t);
d_in= add_timeseries(d_in, 'QD_TFA1', 'm/s', 0*t);
cd(d)
sim= run_simulation('T1_est', d_in, param);

%% step by step gives the same as the filter for the whole record, and finds the wind speed
model_indices
cfg= T1_est_ekf_config();
ekf= struct('dir', d, 'name', 'T1_est', 'param', param, 'Q0', diag([1e-8 1e-3 1e-6 1e-8]), 'R0', diag([1e-3 1e-2]), 'q_wind', 1e-3, 'T_adapt', 30);
u= [0*t sim.GenTq.Data(:)*1000 -sim.BlPitchC.Data(:)*pi/180]'; y= [sim.YawBrTAxp.Data(:) sim.GenSpeed.Data(:)*pi/30]';
assert(isequal(input_names(:), {'dvwind'; 'Tgen'; 'theta'}) && isequal(output_names(:), {'tow_fa_acc'; 'gen_speed'}))
x0= zeros(nx, 1); x0(vwind_idx)= 10; x0(phi_rot_d_idx)= 12*pi/30;
p= param; p.ts= 0.01; opts= struct('StepTol', 1e6, 'AbsTol', 1e6, 'RelTol', 1e6, 'hminmin', 1E-8, 'jac_recalc_step', 10, 'max_steps', 2);
% in this record the inputs of a column hold until the next one, for the estimator they are those of the last step
[q, dq, ~, ~]= T1_est_ekf_mex(x0(1:nq), x0(nq+1:end), u, y, p, 0.01, cfg.x_ul, cfg.x_ll, ekf.Q0, ekf.R0, 30, [1 1], 1e-3*(cfg.estimated_states == vwind_idx), [0; 0], opts);

cd(old_dir)   % the estimator must not need the folder of the model
est= ekfEstimator(ekf);
x= zeros(nx, numel(t)); x(:, 1)= x0;
for k= 1:numel(t)
    j= max(k - 1, 1);
    meas= struct('t', t(k), 'vwind', 10, 'phi_rot_d', 12*pi/30, 'Tgen', u(2, j), 'pitch', -u(3, j), 'tow_fa_acc', y(1, k), 'gen_speed', y(2, k));
    if k == 1, s= est.init(meas); end
    [m, s]= est.step(s, meas);
    x(:, k)= cellfun(@(n) m.(n), state_names(:));
end
ref= [q; dq]; scale= max(abs(ref), [], 2) + 1e-6;
assert(max(abs(x - ref)./scale, [], 'all') < 1e-6, 'largest difference %g', max(abs(x - ref)./scale, [], 'all'))
assert(m.rot_speed == m.phi_rot_d && m.t == t(end))
err= x(vwind_idx, t > 10) - sim.RAWS.Data(t > 10)';
assert(rms(err) < 0.2, 'error of the wind speed %g m/s', rms(err))
