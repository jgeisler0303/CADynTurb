function def= ocpRevolutionCost(def, w, m, omega_opt, Tgen_opt, gate)
% Adds a cost for the wear per revolution to the stage cost of an OCP definition: the gravity loads of the blades count
% revolutions, the loads of the drivetrain count revolutions times the torque to the power of the Woehler exponent m:
%   w*gate*[(m-1)/m*omega/omega_opt + 1/m*|Tgen/Tgen_opt|^m*omega/omega_opt]
% At constant power omega_opt*Tgen_opt it is smallest at omega_opt. Above rated wind speed this fixes how the power is split
% into speed and torque; the energy alone would leave it open.
%
% w     weight, number or parameter (ocpAddParameter): value of the term at (omega_opt, Tgen_opt) in units of the stage cost
% gate  optional factor to restrict the term to an operating range, see ocpRateCost. Default 1
if nargin < 6, gate= 1; end
if isnumeric(w) && w < 0 || m <= 1 || omega_opt <= 0 || Tgen_opt <= 0
    error('ocpRevolutionCost: need w >= 0, m > 1, omega_opt > 0 and Tgen_opt > 0')
end
x= def.model.x(find(strcmp(def.x_names, 'phi_rot_d')))/omega_opt;
y= def.model.x(find(strcmp(def.x_names, 'Tgen')))/Tgen_opt;
if mod(m, 2) == 0, ym= (y^2)^(m/2); else, ym= sqrt(y^2 + 1e-12)^m; end
def= ocpAddCost(def, 'revolutions', w*gate*((m - 1)/m*x + ym*x/m));
end
