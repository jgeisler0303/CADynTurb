% Unit tests for the cost terms in matlab/ocp/cost, ocpModalProps, ocpRotorInertia and ocpExplicitDynamics,
% run with runtests('matlab/tests/test_ocpCost.m')
[g, s, code_dir]= ocpTestTurbine();
clean= onCleanup(@() rmdir(code_dir, 's'));
def0= ocpModelDef(g, s, 'cost', code_dir);
x0= [0.3; 40000; -0.05; 0.2; 1.2]; u0= [3000; 0.02]; p0= g.p_values;
cp= @(lam) aeroCoeff(g.param.aero_cp, lam, 0.05*180/pi);
Pw= @(v) 1.225/2*pi*63^2*v^3*cp(1.2*63/v);   % aerodynamic power at the wind speed v

%% energy: number, parameter, free and relative wind
P_gen= 97*40000*1.2;
def= ocpEnergyCost(def0, 0); assert(near(value(def, x0, u0, p0), -P_gen/5.3e6))
def= ocpEnergyCost(def0, 1); assert(near(value(def, x0, u0, p0), -Pw(12)/5.3e6))
def= ocpEnergyCost(def0, 1, 'relative_wind'); assert(near(value(def, x0, u0, p0), -Pw(11.8)/5.3e6))
def= ocpEnergyCost(def0, 0.3); assert(near(value(def, x0, u0, p0), -(0.7*P_gen + 0.3*Pw(12))/5.3e6))
def= ocpEnergyCost(def0, 'parameter'); assert(near(value(def, x0, u0, [p0; 0.3]), -(0.7*P_gen + 0.3*Pw(12))/5.3e6))
assert(def.p_idx.lambda_E == 5 && isequal(def.cost.terms, {'energy'}) && numel(def0.p_values) == 4)

%% rate: state and input, gate, last time step
def= ocpRateCost(def0, 'dtheta', 2, 0.1, 0.5);
assert(near(value(def, x0, u0, p0), 2*0.5*0.04) && isnumeric(def.cost.l_e))
def= ocpRateCost(def0, 'phi_rot_d', 2, 0.5, [], true);
F= casadi.Function('e', {def.model.x}, {def.cost.l_e});
assert(near(value(def, x0, u0, p0), 2*2.4^2) && near(full(F(x0)), 0.1*2*2.4^2))
failed= false; try, ocpRateCost(def0, 'dtheta', 2, 0.1, 1, true); catch, failed= true; end
assert(failed)

%% motion
def= ocpMotionCost(def0, 'tow_fa', 4.4e5, 2.5);
assert(near(value(def, x0, u0, p0), 2.5*4.4e5/2*0.04/5.3e6))

%% revolutions: value at the reference point, minimum there at constant power
def= ocpRevolutionCost(def0, 0.1, 6, 1.2, 40000);
assert(near(value(def, x0, u0, p0), 0.1))
c= @(om) value(def, [0; 40000*1.2/om; 0; 0; om], u0, p0);
assert(c(1.19) > c(1.2) && c(1.21) > c(1.2) && abs(c(1.2001) - c(1.1999))/2e-4 < 1e-3)

%% power rate against the model
def= ocpInputsToStates(def0, [30000 0.3]);
def= ocpPowerRateCost(def, 0.5, 1.267, 43000, 5.3e6);
F= ocpExplicitDynamics(g.model);
xd= full(F(x0, u0, p0));
dP= 97*(3000*1.2 + 40000*xd(5));
assert(near(value(def, [x0; u0], [0; 0], p0), 0.5*(dP/5.3e6)^2))

%% power rate: error if the rotor acceleration depends on other things, or without torque rate
g2= g; g2.model= AcadosModel();
for f= {'x', 'xdot', 'u', 'p'}, g2.model.(f{1})= g.model.(f{1}); end
g2.model.f_impl_expr= g.model.f_impl_expr + [0; 0; 0; 0; 1e5*g.model.x(5)];   % friction
def= ocpInputsToStates(ocpModelDef(g2, s, 'cost2', code_dir), [30000 0.3]);
try, ocpPowerRateCost(def, 0.5, 1.267, 43000, 5.3e6); id= ''; catch e, id= e.identifier; end
assert(strcmp(id, 'ocpPowerRateCost:dynamics'))
failed= false; try, ocpPowerRateCost(def0, 0.5, 1.267, 43000, 5.3e6); catch, failed= true; end
assert(failed)

%% modal properties and inertia, from model and definition
[m, f, k]= ocpModalProps(g, 'tow_fa', [0; 0; 0; 0; 1.267], p0);
assert(near(m, 4.4e5) && near(f, 0.33) && near(k, 4.4e5*(2*pi*0.33)^2))
assert(near(ocpRotorInertia(g, 1.267), 4.4e7) && near(ocpRotorInertia(def0, 0.9), 4.4e7))

%% help functions
function l= value(def, x, u, p)
F= casadi.Function('l', {def.model.x, def.model.u, def.model.p}, {def.cost.l});
l= full(F(x, u, p));
end

function tf= near(a, b)
tf= abs(a - b) <= 1e-9*max(abs(b), 1e-3);
end
