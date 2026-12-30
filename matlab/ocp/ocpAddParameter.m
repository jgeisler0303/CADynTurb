function [def, p]= ocpAddParameter(def, name, value)
% Adds a parameter to an OCP definition. It can be changed for every solution (parameter vector of ocpSolve) without
% generating the solver again, e.g. a cost weight:
%   [def, w]= ocpAddParameter(def, 'w_tower', 2.5);
%   def= ocpMotionCost(def, 'tow_fa', m, w);
%
% value  default value (number or vector); p: symbol for use in expressions; def.p_idx.(name): position in the vector
if isfield(def.p_idx, name), error('ocpAddParameter: parameter "%s" exists', name), end
n= numel(value);
if isa(def.model.p, 'casadi.MX'), p= casadi.MX.sym(name, n); else, p= casadi.SX.sym(name, n); end
m= AcadosModel();   % a handle: copied, so that the definition passed in stays unchanged
for f= {'name', 'x', 'xdot', 'u', 'f_impl_expr'}, m.(f{1})= def.model.(f{1}); end
m.p= [def.model.p; p];
def.model= m;
def.p_idx.(name)= numel(def.p_values) + (1:n);
def.p_values= [def.p_values(:); value(:)];
def.p_added{end+1}= name;
end
