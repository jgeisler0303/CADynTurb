function [g, s, code_dir]= ocpTestTurbine(use_sx)
% Small wind turbine model for the tests of the OCP functions, in the form of genAcadosModel and written by hand: tower
% (one mode), rotor, torque and pitch as states and their rates as inputs. theta is negative towards
% feather. The numbers are similar to the 5 MW turbine.
import casadi.*
if nargin < 1, use_sx= false; end
if use_sx, sym= @SX.sym; else, sym= @MX.sym; end
prm= struct('vwind', 12, 'rho', 1.225, 'Arot', pi*63^2, 'Rrot', 63, 'GBRatio', 97, 'J', 4.4e7, 'm', 4.4e5, 'f', 0.33);
lambda= 1:0.5:14; pitch= -3:1:45;
[P, L]= ndgrid(pitch, lambda);
prm.aero_cp= struct('type', 'bspline', 'lambda', lambda, 'pitch_deg', pitch, 'value', 0.48*(1 - ((L - 7.5)/7).^2).*exp(-(P/9).^2));
if use_sx
    prm.aero_cp= struct('type', 'poly', 'lambda', [1 14], 'pitch_deg', [-3 45], 'coeff', 0.4, 'exp', [0 0]);
end

g.x_names= {'tow_fa', 'Tgen', 'theta', 'tow_fa_d', 'phi_rot_d'};
g.u_names= {'dTgen', 'dtheta'};
x= sym('x', 5); xd= sym('xdot', 5); u= sym('u', 2); p= sym('p', 4);
g.parameter_names= {'vwind'; 'rho'; 'Arot'; 'Rrot'};
v= p(1) - x(4);
lam= x(5)*p(4)/v; pitch_deg= -x(3)*180/pi;
cp= aeroCoeff(prm.aero_cp, lam, pitch_deg);
Trot= p(2)/2*p(3)*v^3*cp/x(5);
Fthrust= p(2)/2*p(3)*v^2*0.8*exp(-pitch_deg/20);
g.model= AcadosModel();
g.model.name= 'ocp_test'; g.model.x= x; g.model.xdot= xd; g.model.u= u; g.model.p= p;
g.model.f_impl_expr= [xd(1) - x(4); xd(2) - u(1); xd(3) - u(2)
    prm.m*(xd(4) + (2*pi*prm.f)^2*x(1)) - Fthrust; prm.J*xd(5) - Trot + prm.GBRatio*x(2)];
g.info= struct('lam', lam, 'pitch_deg', pitch_deg, 'cp', cp, 'Trot', Trot, 'tow_acc', xd(4));
for i= 1:numel(g.x_names), g.idx.(g.x_names{i})= i; end
for i= 1:4, g.p_idx.(g.parameter_names{i})= i; end
g.p_values= [prm.vwind; prm.rho; prm.Arot; prm.Rrot];
g.param= prm;

s= OcpSettings();
v= {'GBRatio', 97; 'omega_min', 0.72; 'omega_rated', 1.267; 'P_gen_max', 5.3e6; 'Tgen_max', 47400; 'P_scale', 5.3e6
    'T_horizon', 2; 'dt', 0.1; 'nlp_max_iter', 200; 'nlp_tol', 1e-6; 'qp_tol', 1e-10; 'reg_epsilon', 1e-4
    'scale_tow_fa', 0.4; 'scale_tow_fa_d', 0.8; 'scale_Tgen', 47400; 'scale_theta', 0.7; 'scale_phi_rot_d', 1.267
    'scale_dTgen', 15000; 'scale_dtheta', 0.14};
for i= 1:size(v, 1), s= s.add(v{i, 1}, v{i, 2}, '-', 'numerical', 'test'); end
code_dir= tempname; mkdir(code_dir)
end
