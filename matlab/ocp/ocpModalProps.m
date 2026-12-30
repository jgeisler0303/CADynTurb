function [m, f, k]= ocpModalProps(def, state, x_ref, p)
% Generalised mass m, natural frequency f (Hz, undamped) and stiffness k of one degree of freedom, e.g. 'tow_fa', as if all
% others were fixed. Used for the weight of ocpMotionCost and for the scale of the velocity (2*pi*f times the position's).
%
% def    OCP definition (ocpModelDef) or model (genAcadosModel) with the states <state> and <state>_d
% x_ref  state at which the model is linearised (inputs 0), p: parameter vector
iq= find(strcmp(def.x_names, state)); iv= find(strcmp(def.x_names, [state '_d']));
if numel(iq) ~= 1 || numel(iv) ~= 1, error('ocpModalProps: no states "%s" and "%s_d"', state, state), end
M= def.model;
F= casadi.Function('F', {M.x, M.xdot, M.u, M.p}, {jacobian(M.f_impl_expr, M.x), jacobian(M.f_impl_expr, M.xdot)});
[Kx, Mx]= F(x_ref(:), zeros(numel(x_ref), 1), zeros(length(M.u), 1), p(:));
Kx= full(Kx); Mx= full(Mx);
[~, r]= max(abs(Mx(:, iv)));   % equation of motion of this degree of freedom
m= Mx(r, iv);
k= Kx(r, iq);
if m <= 0 || k <= 0, error('ocpModalProps: "%s" has the mass %g and the stiffness %g, both must be positive', state, m, k), end
f= sqrt(k/m)/2/pi;
end
