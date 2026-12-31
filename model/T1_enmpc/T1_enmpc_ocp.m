function [solver, scaled_ocp, def, g, s]= T1_enmpc_ocp(s, fst_file, out_dir)
% Optimal control problem of the T1_enmpc controller: maximum energy with little motion of tower, pitch and torque. It only
% calls general functions and is meant as a recipe to copy and change.
%
% s         settings from T1_enmpc_settings. Optional entries: weights of the soft limits w_omega_max and w_P_gen_max,
%           calculated if missing (needs a second solver, a few minutes)
% fst_file  OpenFAST model of the turbine
% out_dir   folder for model, parameters and solver, default generated_mpc in this folder
%
% solver, scaled_ocp   for ocpSolve, mpcController and compileENMPC_DISCON
% def, g, s            definition of the OCP, model, settings with all calculated numbers
%
% Parameters that can be set for each solution: vwind, lambda_E (value of stored energy, see ocpEnergyCost), the weights
% w_power_rate, w_tower, w_torque_rate, w_pitch_rate, and gate_revolution (0 below rated, 1 above: factor of the cost per
% revolution).
model_dir= fileparts(mfilename('fullpath'));
if nargin < 3, out_dir= fullfile(model_dir, 'generated_mpc'); end
% genAcadosModel reads the parameters from the OpenFAST model and calls add_aero with them
add_aero= @(param) T1_enmpc_aero(param, fst_file, out_dir);
g= genAcadosModel(fullfile(model_dir, 'T1_enmpc.mac'), out_dir, fst_file, add_aero, {[1 -2]}, 1);

% generalised mass and frequency of the tower give its motion cost and the scale of its velocity
x= zeros(numel(g.x_names), 1); x(g.idx.phi_rot_d)= s.get('omega_rated');
p= g.p_values; p(g.p_idx.vwind)= 12;
[m, f]= ocpModalProps(g, 'tow_fa', x, p);
s= s.add('m_tower', m, 'kg', 'derived', 'generalised mass of the tower motion with rotor and nacelle (ocpModalProps)');
s= s.add('f_tower', f, 'Hz', 'derived', 'natural frequency of the tower (ocpModalProps)');
s= s.add('scale_tow_fa_d', 2*pi*f*s.get('scale_tow_fa'), 'm/s', 'derived', '2*pi*f_tower*scale_tow_fa');

if ~s.has('w_omega_max') || ~s.has('w_P_gen_max')
    w= soft_limit_weights(g, s, fullfile(out_dir, 'steady'));
    s= s.add('w_omega_max', w(1), '-', 'derived', 'ocpSoftLimitWeights, steady-state optima at 4 to 22 m/s');
    s= s.add('w_P_gen_max', w(2), '-', 'derived', 'ocpSoftLimitWeights, steady-state optima at 4 to 22 m/s');
end

% limits
def= actuator_limits(ocpModelDef(g, s, 'T1_enmpc_mpc', fullfile(out_dir, 'mpc')), s);
P_max= s.get('P_gen_max');
def= ocpLimit(def, 'phi_rot_d', [s.get('omega_min') s.get('omega_max')], s.get('w_omega_max'));
def= ocpLimit(def, 'P_gen', [-P_max P_max], s.get('w_P_gen_max'));
def= ocpInputsToStates(def, [s.get('dTgen_max') s.get('dpitch_max')]/(s.get('rate_steps')*s.get('dt')));

% cost
[def, w_P]= ocpAddParameter(ocpEnergyCost(def, 'parameter'), 'w_power_rate', s.get('w_power_rate'));
[def, w_tow]= ocpAddParameter(def, 'w_tower', s.get('w_tower'));
[def, w_Tgen]= ocpAddParameter(def, 'w_torque_rate', s.get('w_torque_rate'));
[def, w_pitch]= ocpAddParameter(def, 'w_pitch_rate', s.get('w_pitch_rate'));
[def, gate_rev]= ocpAddParameter(def, 'gate_revolution', 1);
v= (def.model.p(def.p_idx.vwind) - s.get('v_switch'))/s.get('dv_switch');
def= ocpRateCost(def, 'dTgen', s.get('w_smooth'), s.get('dTgen_max'), 1, true);
def= ocpRateCost(def, 'dtheta', s.get('w_smooth'), s.get('dpitch_max'), 1, true);
def= ocpPowerRateCost(def, w_P, s.get('omega_rated'), s.get('Tgen_rated'), P_max);
def= ocpMotionCost(def, 'tow_fa', s.get('m_tower'), w_tow);
def= ocpRateCost(def, 'dTgen', w_Tgen, s.get('dTgen_max'), 1/(1 + exp(v)));
def= ocpRateCost(def, 'dtheta', w_pitch, s.get('dpitch_max'), 1/(1 + exp(-v)));
omega_opt= s.get('omega_opt');
def= ocpRevolutionCost(def, s.get('w_revolution'), s.get('m_revolution'), omega_opt, P_max/(s.get('GBRatio')*omega_opt), gate_rev);

[solver, scaled_ocp]= ocpBuild(def);
end

function def= actuator_limits(def, s)
def= ocpLimit(def, 'Tgen', [0 s.get('Tgen_max')]);
def= ocpLimit(def, 'theta', -[s.get('pitch_max_ocp') s.get('pitch_min')]);   % theta is negative towards feather
def= ocpLimit(def, 'dTgen', [-1 1]*s.get('dTgen_max'));
def= ocpLimit(def, 'dtheta', [-1 1]*s.get('dpitch_max'));
end

function w= soft_limit_weights(g, s, code_dir)
% steady-state optima with hard limits, only energy sold counts. The soft limit of the torque makes them unique above rated
s= s.add('nlp_max_iter', 200, '-', 'numerical', 'iterations for the steady-state optimum');
P_max= s.get('P_gen_max');
def= actuator_limits(ocpModelDef(g, s, 'T1_enmpc_steady', code_dir), s);
def= ocpLimit(def, 'phi_rot_d', [s.get('omega_min') s.get('omega_rated')]);
def= ocpLimit(def, 'P_gen', [-P_max P_max]);
def= ocpLimit(def, 'Tgen', [0 s.get('Tgen_rated')], 1);
[~, sc]= ocpBuild(ocpEnergyCost(def, 0));
v= 4:22;
P= repmat(sc.p_values, 1, numel(v)); P(sc.p_idx.vwind, :)= v;
w= ocpSoftLimitWeights(sc, {'phi_rot_d', 'P_gen'}, P, s.get('soft_margin'));
end
