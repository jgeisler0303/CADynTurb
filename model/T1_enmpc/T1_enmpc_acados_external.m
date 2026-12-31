% Aerodynamics of the MPC model T1_enmpc, executed inside the generated T1_enmpc_acados(param): rotor torque and thrust in the
% wind relative to the moving tower top. param.aero_cp, param.aero_ct: power and thrust coefficient, see aeroCoeff.
% theta is negative towards feather, pitch_deg positive.

pitch_deg= -theta*180/pi;
vwind_eff= vwind - tow_fa_d;
lam= phi_rot_d*Rrot/vwind_eff;

cp= aeroCoeff(param.aero_cp, lam, pitch_deg);
ct= aeroCoeff(param.aero_ct, lam, pitch_deg);

Trot= rho/2*Arot*vwind_eff^3*cp/phi_rot_d;
Fthrust= rho/2*Arot*vwind_eff^2*ct;
