function val= ocpStoredEnergyValue(scaled_ocp, p, so, step)
% Value of the energy stored in the rotor relative to energy sold, at constant wind: usually 1 below rated and 0 above.
% It is lambda_E of ocpEnergyCost.
%
% Method: at the steady-state optimum a small constant power is stored in the rotor (P_aero > P_gen, the speed is held).
% The value is the resulting change of the optimal stage cost per unit of stored power. The OCP must have the energy cost with
% lambda_E = 0, i.e. only energy sold counts: ocpEnergyCost(def, 0) or a parameter vector p with lambda_E = 0.
%
% so     steady-state optimum from ocpSteadyOptimum
% step   stored power for the finite differences, in units of P_scale (default 1e-3)
% val    .mult (value at zero stored power), .store and .release (finite differences for storing and releasing; they differ
%        where a limit becomes active), .success
import casadi.*
if nargin < 4, step= 1e-3; end
if isfield(scaled_ocp.p_idx, 'lambda_E') && p(scaled_ocp.p_idx.lambda_E) ~= 0, error('ocpStoredEnergyValue: set lambda_E in p to 0'), end
xs= scaled_ocp.sym.xs; us= scaled_ocp.sym.us;
nx= numel(scaled_ocp.Sx); nu= numel(scaled_ocp.Su);
if isa(xs, 'casadi.MX'), symf= @MX.sym; else, symf= @SX.sym; end
wd= symf('wd');
e= double(strcmp(scaled_ocp.x_names(:), 'phi_rot_d'));
f= substitute(scaled_ocp.expr.f, scaled_ocp.sym.xds, e*wd);
y= scaled_ocp.fun.y(xs, us, scaled_ocp.sym.p);
d= symf('d');
g= [f; (y(find(strcmp(scaled_ocp.y_names, 'P_aero'))) - y(find(strcmp(scaled_ocp.y_names, 'P_gen'))))/scaled_ocp.P_scale - d]; %#ok<FNDSB>
lbg= [zeros(nx, 1); 0]; ubg= lbg;
if ~isempty(scaled_ocp.expr.h)
    g= [g; scaled_ocp.expr.h];
    lbg= [lbg; scaled_ocp.bounds_s.lh]; ubg= [ubg; scaled_ocp.bounds_s.uh];
end
b= scaled_ocp.bounds_s;
lbz= -inf(nx+nu+1, 1); ubz= inf(nx+nu+1, 1);
lbz(b.idxbx)= b.lbx; ubz(b.idxbx)= b.ubx;
lbz(nx+b.idxbu)= b.lbu; ubz(nx+b.idxbu)= b.ubu;
nlp= struct('x', [xs; us; wd], 'f', scaled_ocp.expr.l, 'g', g, 'p', [scaled_ocp.sym.p; d]);
% no relaxation of the limits, see ocpSteadyOptimum
opts= struct('print_time', false, 'ipopt', struct('print_level', 0, 'tol', 1e-10, 'acceptable_tol', 1e-8, ...
    'bound_relax_factor', 0));
F= nlpsol('stored', 'ipopt', nlp, opts);
z0= [so.x./scaled_ocp.Sx; so.u./scaled_ocp.Su; 0];
sol= @(dv) F('x0', z0, 'p', [p(:); dv], 'lbx', lbz, 'ubx', ubz, 'lbg', lbg, 'ubg', ubg);

r0= sol(0);
ok= F.stats().success;
lg= full(r0.lam_g);
l0= full(r0.f);
rs= sol(step);
ok= ok && F.stats().success;
rr= sol(-step);
ok= ok && F.stats().success;
val.mult= -lg(nx+1);
val.store= (full(rs.f) - l0)/step;
val.release= (l0 - full(rr.f))/step;
val.success= ok;
if ~ok, warning('ocpStoredEnergyValue:notConverged', 'ocpStoredEnergyValue: not all solutions converged'), end
end
