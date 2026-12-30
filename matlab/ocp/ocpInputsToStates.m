function def= ocpInputsToStates(def, du_max)
% Turns all inputs of an OCP definition into states. Their time derivatives become the new inputs 'd_<name>', limited to
% +-du_max (physical units per second, one value per input). The former inputs are then continuous, without steps.
%
% Limits, cost terms and outputs of the former inputs stay valid: everything refers to them by name. The new states come
% after all existing ones, so their initial values (e.g. 0) are appended to x0. def.aug lists them.
if numel(du_max) ~= length(def.model.u), error('ocpInputsToStates: one du_max per input expected'), end

import casadi.*
m= def.model;
nu= length(m.u);
if isa(m.x, 'casadi.MX')
    symf= @MX.sym;
else
    symf= @SX.sym;
end
u_old= m.u;
names_old= def.u_names;
u_state= symf('u_state', nu);
u_state_dot= symf('u_state_dot', nu);
du= symf('du', nu);
sub= @(e) subst1(casadi.substitute({e}, {u_old}, {u_state}));

mn= AcadosModel();
mn.name= m.name;
mn.x= [m.x; u_state];
mn.xdot= [m.xdot; u_state_dot];
mn.u= du;
mn.p= m.p;
mn.f_impl_expr= [sub(m.f_impl_expr); u_state_dot - du];
def.model= mn;

def.x_names= [def.x_names(:)' names_old(:)'];
def.u_names= strcat('d_', names_old(:)');
def.cost.l= sub(def.cost.l + 0*m.x(1));   % the cost may still be a number
for f= fieldnames(def.outputs)'
    def.outputs.(f{1})= sub(def.outputs.(f{1}));
end

def.scale.x= [def.scale.x(:); def.scale.u(:)];
if isfield(def.scale, 'x_nom')
    def.scale.x_nom= [def.scale.x_nom(:); zeros(nu, 1)];
else
    def.scale.x_nom= [def.scale.x(1:end-nu); zeros(nu, 1)];
end
def.scale.u= du_max(:);
def.aug= struct('names', {names_old}, 'nx_orig', length(m.x), 'du_max', du_max(:));
for i= 1:nu, def= ocpLimit(def, def.u_names{i}, [-1 1]*du_max(i)); end
end


function e= subst1(c)
e= c{1};
end
