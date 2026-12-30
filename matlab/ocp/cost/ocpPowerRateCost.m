function def= ocpPowerRateCost(def, w, omega_ref, Tgen_ref, P_ref)
% Adds w*(dP_gen/dt/P_ref)^2 to the stage cost of an OCP definition, against fast changes of the power.
%
% w          weight, number or parameter (ocpAddParameter)
% omega_ref, Tgen_ref   operating point for the check below, usually rated (rad/s, Nm)
% P_ref      power (W) whose change within one second costs w
%
% Call it after ocpInputsToStates: the torque rate 'dTgen' must be a state. The rotor acceleration is calculated from the
% power balance (P_aero - P_gen) with the inertia of ocpRotorInertia, so the model must have a stiff drivetrain without
% losses and rigid blades. An error is raised if this does not agree with the model at the operating point.
% dP_gen/dt is available as def.outputs.dPdt.
x= @(n) def.model.x(find(strcmp(def.x_names, n)));
if ~ismember('dTgen', def.x_names), error('ocpPowerRateCost: needs the state dTgen, call ocpInputsToStates first'), end
if isnumeric(w) && w < 0, error('ocpPowerRateCost: negative weight'), end
GB= def.param.GBRatio;
J= ocpRotorInertia(def, omega_ref);
domega= (def.outputs.P_aero/x('phi_rot_d') - GB*x('Tgen'))/J;

x0= zeros(numel(def.x_names), 1);
x0(strcmp(def.x_names, 'phi_rot_d'))= omega_ref; x0(strcmp(def.x_names, 'Tgen'))= Tgen_ref;
p= def.p_values; p(def.p_idx.vwind)= 12;
F= ocpExplicitDynamics(def.model);
f= full(F(x0, zeros(length(def.model.u), 1), p));
f= f(strcmp(def.x_names, 'phi_rot_d'));
F= casadi.Function('domega', {def.model.x, def.model.p}, {domega});
d= full(F(x0, p));
if ~(abs(d - f) <= 1e-6*max(1, abs(f)))
    error('ocpPowerRateCost:dynamics', 'ocpPowerRateCost: rotor acceleration %g rad/s^2 from the power balance, %g from the model', d, f)
end
dP= GB*(x('dTgen')*x('phi_rot_d') + x('Tgen')*domega);
def.outputs.dPdt= dP;
def= ocpAddCost(def, 'power rate', w*(dP/P_ref)^2);
end
