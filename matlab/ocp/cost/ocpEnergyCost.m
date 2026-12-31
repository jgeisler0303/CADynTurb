function def= ocpEnergyCost(def, lambda_E, P_aero)
% Adds the economic term to the stage cost of an OCP definition:
%   -[(1 - lambda_E)*P_gen + lambda_E*P_aero]/P_scale
% P_gen is the energy sold. lambda_E is the value of energy stored in the rotor, relative to energy sold: usually 1 below
% rated wind speed (it can be sold later) and 0 above (see ocpStoredEnergyValue, ocpStoredEnergyValueTurb).
%
% lambda_E  number, or 'parameter': parameter 'lambda_E' that can be set for every solution (default value 1)
% P_aero    'free_wind' (default): power coefficient table param.aero_cp (see aeroCoeff) at the wind speed vwind, without the
%           movement of the tower. Needs the model output pitch_deg and the state phi_rot_d.
%           'relative_wind': def.outputs.P_aero, the power of the model's rotor torque. With a moving tower the optimizer
%           can then increase the apparent wind by moving the tower.
% The aerodynamic power used is available as def.outputs.P_aero_cost.
if nargin < 3, P_aero= 'free_wind'; end
if ischar(lambda_E) || isstring(lambda_E)
    if ~strcmp(lambda_E, 'parameter'), error('ocpEnergyCost: lambda_E must be a number or ''parameter'''), end
    [def, lambda_E]= ocpAddParameter(def, 'lambda_E', 1);
end
switch P_aero
    case 'free_wind'
        p= @(n) def.model.p(def.p_idx.(n));
        v= p('vwind');
        lambda= def.model.x(find(strcmp(def.x_names, 'phi_rot_d')))*p('Rrot')/v;
        P= p('rho')/2*p('Arot')*v^3*aeroCoeff(def.param.aero_cp, lambda, def.outputs.pitch_deg);
    case 'relative_wind'
        P= def.outputs.P_aero;
    otherwise
        error('ocpEnergyCost: unknown P_aero "%s"', P_aero)
end
if isnumeric(lambda_E) && lambda_E == 1
    l= -P;
elseif isnumeric(lambda_E) && lambda_E == 0
    l= -def.outputs.P_gen;
else
    l= -((1 - lambda_E)*def.outputs.P_gen + lambda_E*P);
end
def.outputs.P_aero_cost= P;
def= ocpAddCost(def, 'energy', l/def.cost.P_scale);
end
