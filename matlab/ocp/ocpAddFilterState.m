function def= ocpAddFilterState(def, name, expr, tau, scale)
% Adds the state z of a first-order filter to an OCP definition: tau*dz/dt = expr - z, e.g. to limit the average of the
% torque (with ocpLimit) while its momentary value may be higher.
%
% expr   expression of def.model.x, .u and .p; tau: time constant (s); scale: typical size of the state
% The state comes after all existing ones, so its initial value (e.g. the value of expr) is appended to x0.
if any(strcmp(def.x_names, name)), error('ocpAddFilterState: state "%s" exists', name), end
import casadi.*
m= def.model;
if isa(m.x, 'casadi.MX')
    symf= @MX.sym;
else
    symf= @SX.sym;
end
z= symf(name);
zd= symf([name '_dot']);
mn= AcadosModel();
mn.name= m.name;
mn.x= [m.x; z];
mn.xdot= [m.xdot; zd];
mn.u= m.u;
mn.p= m.p;
mn.f_impl_expr= [m.f_impl_expr; tau*zd - (expr - z)];
def.model= mn;
def.x_names= [def.x_names(:)' {name}];
def.scale.x= [def.scale.x(:); scale];
if isfield(def.scale, 'x_nom')
    def.scale.x_nom= [def.scale.x_nom(:); scale];
end
end
