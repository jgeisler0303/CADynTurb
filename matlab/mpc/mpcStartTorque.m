function [omega, Tgen]= mpcStartTorque(g, s)
% Generator torque (Nm) with which a controller starts at the rotor speed omega (rad/s), as the curve of a usual torque controller:
% 0 at the minimum speed, torque for the best power coefficient from 1.3 times the minimum speed to 95 % of the rated speed,
% rated torque from the rated speed. Needed because OpenFAST reports the torque 0 in the first step.
%
% g, s         model with the table g.param.aero_cp, settings omega_min, omega_rated, P_gen_max, Tgen_max, GBRatio
% omega, Tgen  curve for collectENMPCParams (start_omega, start_Tgen)
p= g.param;
[cp, i]= max(p.aero_cp.value(:));
[i_pitch, i_lambda]= ind2sub([numel(p.aero_cp.pitch_deg) numel(p.aero_cp.lambda)], i); %#ok<ASGLU>
k= p.rho/2*pi*p.Rrot^5*cp/p.aero_cp.lambda(i_lambda)^3/s.get('GBRatio');
om_r= s.get('omega_rated'); T_r= min(s.get('P_gen_max')/(s.get('GBRatio')*om_r), s.get('Tgen_max'));
om= linspace(1.3*s.get('omega_min'), 0.95*om_r, 10);
if ~(om(end) > om(1)), error('mpcStartTorque: the range of speeds is too small'), end
omega= [s.get('omega_min') om om_r]; Tgen= [0 min(k*om.^2, T_r) T_r];
end
