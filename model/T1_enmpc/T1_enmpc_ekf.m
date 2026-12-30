function ekf= T1_enmpc_ekf(g, s, out_dir, sim_files)
% Kalman filter of the T1_enmpc controller: estimates wind speed, rotor speed and tower motion from generator speed, tower-top
% acceleration, torque and pitch. Generates and compiles the model T1_enmpc_est and calculates the settings per wind speed.
%
% g, s       model and settings from T1_enmpc_ocp
% out_dir    the same folder as for T1_enmpc_ocp; the filter is generated in its subfolder ekf
% sim_files  OpenFAST simulations (.fst) in turbulent wind longer than 5 minutes, one per mean wind speed, with any controller
%
% ekf        struct array, one entry per simulation, for collectENMPCParams:
%   .dir, .name, .param   generated model and its parameters
%   .Q0, .R0              start values of the covariances: result of the filter for this simulation
%   .q_wind               variance of the change of wind speed per time step
%   .v_mean               mean wind speed at hub height (m/s)
%   .wind_decay_time      time constant with which the wind returns to its mean (s): wind_length/v_mean
name= 'T1_enmpc_est'; model_dir= fileparts(mfilename('fullpath')); gen_dir= fullfile(out_dir, 'ekf');
if ~isfolder(gen_dir), mkdir(gen_dir), end
[~, a]= fileattrib(gen_dir); gen_dir= a.Name;
if ischar(sim_files), sim_files= {sim_files}; end

% tables of the coefficients of the MPC, on a grid fine enough for linear interpolation
param= g.param;
lambda= 1:0.2:13; theta= -1.5:0.5:45;
[L, T]= ndgrid(lambda, theta);
param.cm_lut= aeroCoeff(param.aero, L, T)./L; param.ct_lut= aeroCoeff(param.aero_ct, L, T);
param.lambdaMin= lambda(1); param.lambdaMax= lambda(end); param.lambdaStep= 0.2;
param.thetaMin= theta(1); param.thetaMax= theta(end); param.thetaStep= 0.5;

mac= fullfile(model_dir, [name '.mac']); files= {'_direct.hpp', '_param.hpp', 'model_indices.m', 'model_parameters.m'};
targets= fullfile(gen_dir, {[name '_direct.hpp'], [name '_param.hpp'], 'model_indices.m', 'model_parameters.m'});
if any(cellfun(@(f) recompile(f, {mac, fullfile(out_dir, 'params.mat')}), targets))
    for f= targets, if isfile(f{1}), delete(f{1}), end, end   % genCode keeps existing files
    P= load(fullfile(out_dir, 'params.mat'), 'tw_sid', 'bd_sid');
    genCode(mac, gen_dir, files, param, P.tw_sid, P.bd_sid, [0 1]);
end
copyfile(fullfile(model_dir, [name '_Externals.hpp']), gen_dir), copyfile(fullfile(model_dir, [name '_ekf_config.m']), gen_dir)
compileModel(name, model_dir, gen_dir, files)

old= cd(gen_dir); c= onCleanup(@() cd(old));   % model_indices and the mex function of this model
rehash
model_indices
cfg= T1_enmpc_est_ekf_config();
ekf= struct([]);
for i= 1:numel(sim_files)
    [~, d]= evalc('loadData(sim_files{i})');
    wind= d.Wind1VelX.Data; dt= d.Time(2) - d.Time(1); n= round(300/dt);
    if numel(wind) < 1.5*n, error('T1_enmpc_ekf: %s is shorter than 7.5 minutes', sim_files{i}), end
    e= struct('dir', gen_dir, 'name', name, 'param', param, 'T_adapt', 30, 'v_mean', mean(wind));
    e.wind_decay_time= s.get('wind_length')/e.v_mean;
    % variation of the wind at hub height, as an anemometer measures it, around its mean over 5 minutes. A random process with
    % this standard deviation and decay time changes by 2*std^2*dt/decay time per time step
    dev= wind - movmean(wind, [n-1 0]);
    e.q_wind= s.get('wind_noise_factor')*2*std(dev(n+1:end))^2*dt/e.wind_decay_time;
    p= param; p.Tadapt= e.T_adapt; p.fixedQxx= e.q_wind*double(cfg.estimated_states == vwind_idx);
    [~, ~, ~, ~, ~, ~, ~, e.Q0, e.R0]= evalc('run_simulation(name, d, p, [], 0, 2, [], [])');
    ekf= [ekf e]; %#ok<AGROW>
end
end
