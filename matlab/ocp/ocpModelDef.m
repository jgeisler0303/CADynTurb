function def= ocpModelDef(g, settings, name, code_dir)
% Starts the definition of an optimal control problem (OCP): model, scaling, time grid and solver options, but no cost and
% no limits. Add these with ocpLimit, ocpInputsToStates and the cost functions in matlab/ocp/cost, then call ocpBuild.
%
% g         model from genAcadosModel
% settings  OcpSettings with
%             T_horizon, dt                         horizon and time step (s)
%             P_scale (W)                           power that corresponds to a stage cost of 1, usually rated power
%             scale_<name>                          typical size of each state and input
%             nlp_max_iter, nlp_tol, qp_tol, reg_epsilon   solver settings
% name      name of the solver (letters, digits, underscore)
% code_dir  folder for the generated code
%
% def.outputs holds all quantities calculated by the model that do not depend on accelerations, and additionally
%   P_gen   mechanical generator power (W), if the model has the states phi_rot_d and Tgen
%   P_aero  power of the rotor torque (W), if the external calculates Trot
% In all expressions of def the units are physical. ocpBuild does the scaling.
m= AcadosModel();   % a handle: copied, so that g stays unchanged
for f= {'x', 'xdot', 'u', 'p', 'f_impl_expr'}, m.(f{1})= g.model.(f{1}); end
m.name= name;
def= struct('name', name, 'code_dir', code_dir, 'model', m, 'x_names', {g.x_names}, 'u_names', {g.u_names}, ...
    'p_idx', g.p_idx, 'p_values', g.p_values(:), 'param', g.param);
def.p_added= {};
def.cost= struct('l', 0, 'l_e', 0, 'terms', {{}}, 'P_scale', settings.get('P_scale'));
def.limits= struct('name', {}, 'lb', {}, 'ub', {}, 'w', {});

def.outputs= struct();
for f= fieldnames(g.info)'
    v= g.info.(f{1});
    if isa(v, 'casadi.MX') || isa(v, 'casadi.SX')
        if isscalar_expr(v), def= add_output(def, f{1}, v); end
    end
end
if isfield(g.info, 'y_names')
    for i= 1:numel(g.info.y_names), def= add_output(def, g.info.y_names{i}, g.info.y(i)); end
end
x= @(n) m.x(find(strcmp(def.x_names, n)));
if all(ismember({'phi_rot_d', 'Tgen'}, def.x_names)), def.outputs.P_gen= g.param.GBRatio*x('Tgen')*x('phi_rot_d'); end
if isfield(def.outputs, 'Trot') && ismember('phi_rot_d', def.x_names), def.outputs.P_aero= def.outputs.Trot*x('phi_rot_d'); end

def.scale.x= scales(settings, def.x_names);
def.scale.u= scales(settings, def.u_names);
def.grid.time_steps= repmat(settings.get('dt'), 1, round(settings.get('T_horizon')/settings.get('dt')));
nt= settings.get('nlp_tol'); qt= settings.get('qp_tol');
def.solver= struct('nlp_solver_type', 'SQP', 'qp_solver', 'PARTIAL_CONDENSING_HPIPM', 'hessian_approx', 'EXACT', ...
    'regularize_method', 'PROJECT', 'reg_epsilon', settings.get('reg_epsilon'), 'globalization', 'MERIT_BACKTRACKING', ...
    'integrator_type', 'IRK', 'nlp_solver_max_iter', settings.get('nlp_max_iter'), ...
    'nlp_solver_tol_stat', nt, 'nlp_solver_tol_eq', nt, 'nlp_solver_tol_ineq', nt, 'nlp_solver_tol_comp', nt, ...
    'qp_solver_tol_stat', qt, 'qp_solver_tol_eq', qt, 'qp_solver_tol_ineq', qt, 'qp_solver_tol_comp', qt, 'print_level', 0);
end

function tf= isscalar_expr(v)
tf= size(v, 1) == 1 && size(v, 2) == 1;
end

function def= add_output(def, name, e)
if depends_on(e, def.model.xdot), return, end
% an element of a vector still contains the symbols of the whole vector
c= casadi.substitute({e}, {def.model.xdot}, {0*def.model.x});
def.outputs.(name)= c{1};
end

function s= scales(settings, names)
s= nan(numel(names), 1);   % missing scales are reported by ocpBuild
for i= 1:numel(names)
    if settings.has(['scale_' names{i}]), s(i)= settings.get(['scale_' names{i}]); end
end
end
