function ctrl= disconController(dll, dt, infile, params)
% Controller DLL with the Bladed interface (DISCON) as controller for simulateController. It runs in a process of its own
% (DISCON_sandbox_mex); only one at a time in each MATLAB.
%
% dll     controller library, e.g. 5MW_Baseline/DISCON.dll
% dt      time step (s) of simulation and controller; it must suit the controller (0.01 s for our simulations)
% infile  parameter file of the controller (DLL_InFile in ServoDyn), '' or missing: none
% params  optional struct with values that ServoDyn passes to the DLL, as for DISCON_sandbox_mex, to replace the defaults below
%
% Sent to the DLL: time, wind speed, torque and pitch of the last step, rotor and generator speed, and the fore-aft
% acceleration of the tower top if the model has the output tow_fa_acc (else 0). The mean of several blade angles is sent.
p= struct('comm_interval', dt, 'Ptch_Min', 0, 'Ptch_Max', 90, 'PtchRate_Min', -15, 'PtchRate_Max', 15, 'pitch_actuator', 0, ...
    'Gain_OM', 1, 'GenSpd_MinOM', 800, 'GenSpd_MaxOM', 1200, 'GenSpd_Dem', 1200, 'GenTrq_Dem', 40000, 'GenPwr_Dem', 0, ...
    'Ptch_SetPnt', 0, 'yaw_ctrl_mode', 0, 'num_blades', 3, 'Ptch_Cntrl', 0, 'gen_contractor', 1, 'controller_state', 0, ...
    'time_to_output', 0, 'version', 0);
if nargin > 3, for f= fieldnames(params)', p.(f{1})= params.(f{1}); end, end
sim_dir= fullfile(getenv('CADYNTURB_DIR'), 'simulator');
if ~exist('DISCON_sandbox_mex', 'file'), addpath(sim_dir), end
p.sandbox_worker_path= fullfile(sim_dir, 'DISCON_sandbox_worker');
if ispc, p.sandbox_worker_path= [p.sandbox_worker_path '.exe']; end
if nargin < 3, infile= ''; end
if ~isfile(dll), error('disconController: controller library "%s" not found', dll), end
if ~isempty(infile) && ~isfile(infile), error('disconController: parameter file "%s" not found', infile), end
args= {char(dll), p};
if ~isempty(infile), args{3}= char(infile); end

ctrl.dt= dt;
ctrl.init= @(meas) start(args);
ctrl.step= @step;
ctrl.close= @stop;
end

function state= start(args)
DISCON_sandbox_mex(args{:})   % ends an old process
state= [];
end

function [cmd, state, info]= step(state, meas)
tow_acc= 0; if isfield(meas, 'tow_fa_acc'), tow_acc= meas.tow_fa_acc; end
[pitch, Tgen, status]= DISCON_sandbox_mex(meas.t, meas.vwind, meas.Tgen, meas.rot_speed, meas.gen_speed, mean(meas.pitch), tow_acc, 0, 0);
if status == -1, error('disconController:stop', 'disconController: the controller stopped the simulation at t = %g s', meas.t), end
cmd= struct('Tgen', Tgen, 'pitch', pitch);
info= struct('status', status);
end

function stop()
w= warning('off', 'DISCON_sandbox:InvalidOperation'); c= onCleanup(@() warning(w));   % already ended after an error
DISCON_sandbox_mex()
end
