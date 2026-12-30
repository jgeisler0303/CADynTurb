function J= ocpRotorInertia(def, omega_ref)
% Inertia of rotor and generator (kg m^2, rotor side) as effective in a model: change of the rotor acceleration caused by a
% change of the generator torque. The model needs the states phi_rot_d and Tgen and a stiff drivetrain.
%
% def        OCP definition (ocpModelDef) or model (genAcadosModel)
% omega_ref  rotor speed for the calculation, e.g. rated (rad/s); the result does not depend on it
dT= 1e3;   % the torque enters linearly, any value will do
iT= strcmp(def.x_names, 'Tgen'); io= strcmp(def.x_names, 'phi_rot_d');
if ~any(iT) || ~any(io), error('ocpRotorInertia: the model needs the states phi_rot_d and Tgen'), end
x= zeros(numel(def.x_names), 1); x(io)= omega_ref;
x2= x; x2(iT)= dT;
p= def.p_values; p(def.p_idx.vwind)= 12;   % any wind speed: it does not affect the difference
u= zeros(length(def.model.u), 1);
F= ocpExplicitDynamics(def.model);
d= full(F(x2, u, p)) - full(F(x, u, p));
J= -def.param.GBRatio*dT/d(io);
end
