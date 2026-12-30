% Unit tests for ocpSteadyOptimum, ocpStoredEnergyValue and ocpSoftLimitWeights,
% run with runtests('matlab/tests/test_ocpSteadyOptimum.m')
[g, s, code_dir]= ocpTestTurbine();
clean= onCleanup(@() rmdir(code_dir, 's'));
def= ocpModelDef(g, s, 'steady', code_dir);
def= ocpEnergyCost(def, 'parameter', 'relative_wind');
def= ocpLimit(def, 'Tgen', [0 47400]);
def= ocpLimit(def, 'theta', [-0.7 0]);
def= ocpLimit(def, 'phi_rot_d', [0.72 1.267]);
def= ocpLimit(def, 'P_gen', [-inf 5.3e6]);
[~, sc]= ocpBuild(def);
p= @(v) [v; g.p_values(2:end); 0];   % lambda_E = 0

%% steady-state optimum below rated: best tip speed ratio, pitch 0
so= ocpSteadyOptimum(sc, p(8));
assert(so.n_success > 0 && abs(so.x(5)*63/8 - 7.5) < 1e-2 && abs(so.x(3)) < 1e-6)
assert(abs(so.x(4)) < 1e-8 && abs(so.cost + 1.225/2*pi*63^2*8^3*0.48/5.3e6) < 1e-3)

%% above rated: rated power, blades pitched towards feather (theta negative)
so= ocpSteadyOptimum(sc, p(16));
assert(abs(so.cost + 1) < 1e-5 && so.x(3) < -0.05)

%% value of stored energy
val= ocpStoredEnergyValue(sc, p(8), ocpSteadyOptimum(sc, p(8)));
assert(val.success && abs(val.mult - 1) < 1e-3 && abs(val.store - 1) < 1e-2 && abs(val.release - 1) < 1e-2)
val= ocpStoredEnergyValue(sc, p(16), ocpSteadyOptimum(sc, p(16)));
assert(val.success && abs(val.mult) < 1e-3 && abs(val.store) < 1e-2)
failed= false; try, ocpStoredEnergyValue(sc, [16; g.p_values(2:end); 1], struct('x', zeros(5, 1), 'u', [0; 0])); catch, failed= true; end
assert(failed)

%% soft limit weights
P= [p(8) p(16)];
[w, gain]= ocpSoftLimitWeights(sc, {'phi_rot_d', 'P_gen'}, P, 10);
assert(isequal(size(gain), [2 2]) && all(gain(:, 1) < 1e-4))
assert(abs(sum(gain(:, 2)) - 1) < 1e-3 || gain(2, 2) <= 1 + 1e-3)
assert(all(abs(w - 10*max(gain, [], 2)) < 1e-12))
failed= false; try, ocpSoftLimitWeights(sc, {'nothing'}, P, 10); catch, failed= true; end
assert(failed)

%% model with SX symbols
[g2, s2, dir2]= ocpTestTurbine(true);
clean2= onCleanup(@() rmdir(dir2, 's'));
d2= ocpEnergyCost(ocpModelDef(g2, s2, 'steadysx', dir2), 0);
d2= ocpLimit(ocpLimit(ocpLimit(d2, 'Tgen', [0 47400]), 'theta', [-0.7 0]), 'phi_rot_d', [0.72 1.267]);
[~, sc2]= ocpBuild(d2);
so= ocpSteadyOptimum(sc2, g2.p_values);
val= ocpStoredEnergyValue(sc2, g2.p_values, so);
assert(so.n_success > 0 && val.success && abs(so.cost) > 0.1)
