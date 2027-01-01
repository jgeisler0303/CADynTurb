function P= collectENMPCParams(build, scaled_ocp, ekf, settings)
% All numbers that the controller DLL from compileENMPC_DISCON reads, in one struct. Write the parameter file with
%   file= writeModelParams(P, folder, fieldnames(P), 'enmpc.txt');
%
% build       result of compileENMPC_DISCON
% scaled_ocp  result of ocpBuild for the same OCP
% ekf         struct for the Kalman filter:
%   .dir, .name   folder of the generated code and name of the estimator model
%   .param        its parameters
%   .Q0, .R0      start values of the covariances, e.g. the results of run_simulation(..., do_est= 2)
%   .q_wind       variance of the change of wind speed per time step
%   .T_adapt      time constant with which the other covariances are adapted (s), default 30
% settings    struct with the entries below. All can also be changed later in the file, without compiling again:
%   nlp_max_iter                 iterations per step
%   lambda_E                     if it is a parameter of the OCP: number, or table from ocpStoredEnergyTable
%   lamE_min, lamE_clamp         lower limit, limit to 0 ... 1 (values from the table)
%   T_mean                       time over which the wind is averaged (s)
%   wind_decay_time              prediction: the wind returns to its mean with this time constant (s). Without: constant wind
%   <name>                       value of a parameter added with ocpAddParameter, e.g. a cost weight. Default: that of the definition
%   act0, ekf_v0                 start values: [torque (Nm), pitch (rad)], wind speed (m/s). Without: the first measurements
%   start_omega, start_Tgen      without act0: start torque (Nm) as a function of the rotor speed (rad/s), linear in between,
%                                instead of the measured torque, which is 0 in the first step of OpenFAST (mpcStartTorque)
%   dt                           time step of the simulation (s)
%   pitch_meas                   true: use the measured pitch angle, false: the commanded one
%   out_lead                     0: commands for the time of the call (OpenFAST), 1: for one time step later
%   cmd_delay                    additional delay of the commands (s), unknown to the MPC, to test its robustness
%   notch_on, notch_zeta_p, notch_zeta_z   notch filter for the MPC's measurements at three times the rotor frequency
%   log_file                     start of the names of the log files (loadENMPCLog). Without: no log
%
% An entry that is missing, unknown or defined twice is an error.
old= cd(ekf.dir); c= onCleanup(@() cd(old));
[ekf_names, vwind_idx]= read_model();
cfg= feval([ekf.name '_ekf_config']);
clear c
need(ekf, {'param', 'Q0', 'R0', 'q_wind'}, 'ekf')
if ~isfield(ekf, 'T_adapt'), ekf.T_adapt= 30; end
n_out= size(ekf.R0, 1);

% defaults
s= struct('dt', 0.01, 'pitch_meas', false, 'out_lead', 0, 'cmd_delay', 0, 'notch_on', false, 'notch_zeta_p', 0.25, 'notch_zeta_z', 0.025, ...
    'T_mean', 300, 'lamE_min', 0, 'lamE_clamp', true);
optional= {'nlp_max_iter', 'lambda_E', 'wind_decay_time', 'act0', 'ekf_v0', 'start_omega', 'start_Tgen', 'log_file'};
added= setdiff(scaled_ocp.p_added(cellfun(@(n) isscalar(scaled_ocp.p_idx.(n)), scaled_ocp.p_added)), {'lambda_E'}, 'stable');
twice= intersect(added, [fieldnames(s)' optional]);
if ~isempty(twice), error('collectENMPCParams:twice', 'collectENMPCParams: defined twice: %s', strjoin(twice, ', ')), end
for n= added, s.(n{1})= scaled_ocp.p_values(scaled_ocp.p_idx.(n{1})); end
unknown= setdiff(fieldnames(settings), [fieldnames(s)' optional]);
if ~isempty(unknown), error('collectENMPCParams:unknown', 'collectENMPCParams: unknown entries: %s', strjoin(unknown, ', ')), end
for f= fieldnames(settings)', s.(f{1})= settings.(f{1}); end
has_lam= isfield(scaled_ocp.p_idx, 'lambda_E');
if has_lam, need(s, {'nlp_max_iter', 'lambda_E'}, 'settings'), else, need(s, {'nlp_max_iter'}, 'settings'), end
if isfield(s, 'start_omega') ~= isfield(s, 'start_Tgen'), error('collectENMPCParams:start', 'collectENMPCParams: start_omega and start_Tgen belong together'), end

P= struct('codegen_tag', build.tag);
if isfield(s, 'lambda_E') && isstruct(s.lambda_E)
    T= s.lambda_E; s= rmfield(s, 'lambda_E');
    P.lamE_v_mean= T.v_mean; P.lamE_omega= T.omega;
    for i= 1:numel(T.v_mean)
        P.(sprintf('lamE_v_%d', i))= T.v{i};
        P.(sprintf('lamE_tab_%d', i))= T.lamE{i};
    end
end
P= add(P, s);
P= add(P, struct('GBRatio_ctrl', ekf.param.GBRatio, 'dt_mpc', scaled_ocp.time_steps(1), 'mpc_N', scaled_ocp.N, 'mpc_nx', numel(scaled_ocp.Sx), ...
    'mpc_x_names', strjoin(scaled_ocp.x_names, ' '), 'mpc_Sx', scaled_ocp.Sx, 'mpc_Su', scaled_ocp.Su, 'mpc_t', scaled_ocp.t, ...
    'mpc_p', scaled_ocp.p_values, 'mpc_i_vwind', scaled_ocp.p_idx.vwind));
if has_lam, P= add(P, struct('mpc_i_lambda_E', scaled_ocp.p_idx.lambda_E)); end
if ~isempty(added), P= add(P, struct('mpc_p_names', strjoin(added, ' '), 'mpc_p_index', cellfun(@(n) scaled_ocp.p_idx.(n), added))); end
fixed_Q= zeros(1, numel(cfg.estimated_states)); fixed_Q(cfg.estimated_states == vwind_idx)= ekf.q_wind;
% integrator settings as the default of run_simulation
P= add(P, struct('ekf_Q0', ekf.Q0, 'ekf_R0', ekf.R0, 'ekf_x_ul', cfg.x_ul, 'ekf_x_ll', cfg.x_ll, 'ekf_adapt_scale', ones(1, n_out), ...
    'ekf_fixed_Rxx', zeros(1, n_out), 'ekf_fixed_Qxx', fixed_Q, 'ekf_T_adapt', ekf.T_adapt, 'ekf_AbsTol', 1e6, 'ekf_RelTol', 1e6, ...
    'ekf_StepTol', 1e6, 'ekf_hminmin', 1e-8, 'ekf_jac_recalc_step', 10, 'ekf_max_steps', 2));
need(ekf.param, ekf_names, 'ekf.param')
for n= ekf_names(:)'
    if isnumeric(ekf.param.(n{1})), P= add(P, struct(n{1}, ekf.param.(n{1}))); end
end
for f= fieldnames(P)'
    v= P.(f{1});
    if isempty(v) || (isnumeric(v) && any(isnan(v(:)))), error('collectENMPCParams:missing', 'collectENMPCParams: no value for %s', f{1}), end
    if isvector(v) && ~ischar(v), P.(f{1})= v(:)'; end   % the DLL reads vectors as rows
end
end

function P= add(P, s)
for f= fieldnames(s)'
    if isfield(P, f{1}), error('collectENMPCParams:twice', 'collectENMPCParams: defined twice: %s', f{1}), end
    P.(f{1})= s.(f{1});
end
end

function need(s, names, what)
miss= names(~isfield(s, names));
if ~isempty(miss), error('collectENMPCParams:missing', 'collectENMPCParams: missing in %s: %s', what, strjoin(miss, ', ')), end
end

function [names, i_vwind]= read_model()
parameter_names= {}; vwind_idx= [];
model_parameters
model_indices
names= parameter_names; i_vwind= vwind_idx;
end
