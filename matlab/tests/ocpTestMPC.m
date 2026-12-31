function [def, s, g]= ocpTestMPC(name, code_dir)
% Definition of a small MPC with the test turbine (ocpTestTurbine) for the tests of controller and DLL
[g, s, tmp]= ocpTestTurbine(); rmdir(tmp)
s= s.add('T_horizon', 4, 's', 'numerical', 'test').add('nlp_max_iter', 50, '-', 'numerical', 'test');
def= ocpModelDef(g, s, name, code_dir);
def= ocpLimit(def, 'Tgen', [0 47400]);
def= ocpLimit(def, 'theta', [-0.7 0]);
def= ocpLimit(def, 'dTgen', [-15000 15000]);
def= ocpLimit(def, 'dtheta', [-0.14 0.14]);
def= ocpLimit(def, 'phi_rot_d', [0.72 1.267], 100);
def= ocpLimit(def, 'P_gen', [-inf 5.3e6], 20);
def= ocpInputsToStates(def, [30000 0.3]);
def= ocpEnergyCost(def, 'parameter');
[def, w]= ocpAddParameter(def, 'w_pitch_rate', 1);
def= ocpRateCost(def, 'dtheta', w, 0.14, 1, true);
def= ocpRateCost(def, 'dTgen', 0.1, 15000, 1, true);
def= ocpRevolutionCost(def, 0.1, 6, 1.25, 5.3e6/97/1.25);   % otherwise the split into speed and torque is open above rated
end
