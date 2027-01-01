function [solver, scaled_ocp]= ocpBuild(def)
% Builds the acados solver for an OCP definition and prints a list of its limits and cost terms.
%
% The definition is in physical units (start it with ocpModelDef). ocpBuild divides states and inputs by their scales and
% the model equations by a typical size, so that all numbers in the solver are of order one.
%
% def.name, def.code_dir      name of the solver, folder for the generated code
% def.model                   AcadosModel in physical units: x, u, xdot, p, f_impl_expr
% def.x_names, def.u_names, def.p_idx, def.p_values   names of states and inputs, positions and defaults of the parameters
% def.p_added                 names of the parameters added to those of the model (ocpAddParameter)
% def.cost.l, .l_e, .terms    stage cost per second, cost at the end of the horizon, names of the terms (ocpAddCost)
% def.limits                  see ocpLimit
% def.outputs                 calculated quantities, for limits, KPIs and plots
% def.scale.x, .u             scale of each state and input; .x_nom optional: state at which the model equations are scaled
% def.grid.time_steps         length of the time steps (s)
% def.solver                  solver options of acados; def.solver_creation: optional struct for AcadosOcpSolver
%
% Windows: building a solver again under the same name deletes the previous one, also if it is still in a variable.
%
% scaled_ocp                  the scaled problem as solved: names, scales (Sx, Su), expressions, limits and functions, for
%                             ocpSolve, ocpSteadyOptimum and ocpStoredEnergyValue
% scaled_ocp.limits           where each limit is in the acados solver: .name, .lb, .ub (physical units), .soft, .type ('x', 'u' or
%                             'h'), .index (from 1, in lbx/ubx, lbu/ubu or lh/uh), .index_e (the same at the end of the
%                             horizon, [] if the limit does not hold there), .scale (physical value = scale*solver value)

import casadi.*

m= def.model;
nx= length(m.x);
nu= length(m.u);
if isa(m.x, 'casadi.MX')
    symf= @MX.sym;
else
    symf= @SX.sym;
end
xs= symf('xs', nx);
us= symf('us', nu);
xds= symf('xds', nx);
Sx= def.scale.x(:);
Su= def.scale.u(:);
names= [def.x_names(:)' def.u_names(:)'];
bad= ~([Sx; Su] > 0);   % also NaN; with a zero scale the variable would vanish from the problem
if numel(bad) ~= numel(names) || any(bad)
    error('ocpBuild:scale', 'ocpBuild: scale missing or not positive for: %s', strjoin(names(bad(1:min(end, numel(names)))), ', '))
end
def= sort_limits(def);
% cell form: substituting stacked MX vectors keeps the whole stack (incl. xdot)
% in every expression graph, which acados then rejects as free variables
sub= @(e) subst1(substitute({e}, {m.x, m.u, m.xdot}, {Sx.*xs, Su.*us, Sx.*xds}));

% row-scale residuals so that each row has unit derivative wrt its scaled state rate
if isfield(def.scale, 'x_nom')
    x_nom= def.scale.x_nom(:);
else
    x_nom= Sx;
end
fJ= Function('fJ', {m.x, m.u, m.p}, {jacobian(m.f_impl_expr, m.xdot)});
Jn= full(fJ(x_nom, zeros(nu, 1), def.p_values));
rf= max(abs(Jn) .* Sx', [], 2);
if any(rf==0)
    error('ocpBuild: model residual rows %s do not depend on xdot', mat2str(find(rf==0)))
end
f_s= sub(m.f_impl_expr) ./ rf;

l_s= sub(def.cost.l + 0*m.x(1));
l_e_s= sub(def.cost.l_e + 0*m.x(1));

% bounds
[idxbx, lbx, ubx]= named_bounds(def.bounds, 'x', def.x_names, Sx);
idxsbx= []; z_sbx= []; Z_sbx= [];   % quadratic weights times 2: acados charges Z/2*e^2
if isfield(def, 'soft') && isfield(def.soft, 'x')
    fs= fieldnames(def.soft.x);
    for i= 1:numel(fs)
        j= find(idxbx==find(strcmp(def.x_names, fs{i})), 1);
        if isempty(j)
            error('ocpBuild: soft limit of "%s" without bound', fs{i})
        end
        idxsbx(end+1)= j; %#ok<AGROW>
        z_sbx(end+1, 1)= def.soft.x.(fs{i})(1); %#ok<AGROW>
        Z_sbx(end+1, 1)= 2*def.soft.x.(fs{i})(2); %#ok<AGROW>
    end
    [idxsbx, o]= sort(idxsbx);
    z_sbx= z_sbx(o);
    Z_sbx= Z_sbx(o);
end
[idxbu, lbu, ubu]= named_bounds(def.bounds, 'u', def.u_names, Su);

% nonlinear constraints
h_s= []; lh= []; uh= [];
h_e_s= []; lh_e= []; uh_e= [];
h_names= {};
h_scale= [];
idxsh= []; z_sh= []; Z_sh= [];
idxsh_e= []; z_sh_e= []; Z_sh_e= [];
if isfield(def, 'h')
    for i= 1:numel(def.h)
        hi= def.h(i);
        e= sub(hi.expr)/hi.scale;
        h_s= [h_s; e]; %#ok<AGROW>
        lh= [lh; hi.lb/hi.scale]; %#ok<AGROW>
        uh= [uh; hi.ub/hi.scale]; %#ok<AGROW>
        h_names{end+1}= hi.name; %#ok<AGROW>
        h_scale(end+1, 1)= hi.scale; %#ok<AGROW>
        is_soft= isfield(hi, 'soft') && ~isempty(hi.soft);
        if is_soft
            idxsh(end+1)= numel(h_names); %#ok<AGROW>
            z_sh(end+1, 1)= hi.soft(1); %#ok<AGROW>
            Z_sh(end+1, 1)= 2*hi.soft(2); %#ok<AGROW>
        end
        if isfield(hi, 'terminal') && hi.terminal
            h_e_s= [h_e_s; e]; %#ok<AGROW>
            lh_e= [lh_e; hi.lb/hi.scale]; %#ok<AGROW>
            uh_e= [uh_e; hi.ub/hi.scale]; %#ok<AGROW>
            if is_soft
                idxsh_e(end+1)= numel(lh_e); %#ok<AGROW>
                z_sh_e(end+1, 1)= hi.soft(1); %#ok<AGROW>
                Z_sh_e(end+1, 1)= 2*hi.soft(2); %#ok<AGROW>
            end
        end
    end
end

% acados OCP
ms= AcadosModel();
ms.name= def.name;
ms.x= xs;
ms.u= us;
ms.xdot= xds;
ms.p= m.p;
ms.f_impl_expr= f_s;
ms.cost_expr_ext_cost_0= l_s;
ms.cost_expr_ext_cost= l_s;
ms.cost_expr_ext_cost_e= l_e_s;
if ~isempty(h_s)
    ms.con_h_expr= h_s;
end
if ~isempty(h_e_s)
    ms.con_h_expr_e= h_e_s;
end
% acados treats the first node separately. Its state is given, so only constraints that depend on an input matter there
i0= find(~[def.h.terminal]);
if ~isempty(i0), ms.con_h_expr_0= h_s(i0); end

ocp= AcadosOcp();
ocp.model= ms;
ocp.name= def.name;
ocp.cost.cost_type_0= 'EXTERNAL';
ocp.cost.cost_type= 'EXTERNAL';
ocp.cost.cost_type_e= 'EXTERNAL';
ocp.parameter_values= def.p_values(:);

ocp.constraints.x0= x_nom./Sx;
if ~isempty(idxbx)
    ocp.constraints.idxbx= idxbx-1;
    ocp.constraints.lbx= lbx;
    ocp.constraints.ubx= ubx;
    ocp.constraints.idxbx_e= idxbx-1;
    ocp.constraints.lbx_e= lbx;
    ocp.constraints.ubx_e= ubx;
end
if ~isempty(idxbu)
    ocp.constraints.idxbu= idxbu-1;
    ocp.constraints.lbu= lbu;
    ocp.constraints.ubu= ubu;
end
if ~isempty(h_s)
    ocp.constraints.lh= lh;
    ocp.constraints.uh= uh;
end
if ~isempty(h_e_s)
    ocp.constraints.lh_e= lh_e;
    ocp.constraints.uh_e= uh_e;
end
if ~isempty(i0)
    ocp.constraints.lh_0= lh(i0);
    ocp.constraints.uh_0= uh(i0);
    [is0, is_s]= ismember(i0, idxsh);
    if any(is0)
        ocp.constraints.idxsh_0= find(is0) - 1;
        z= z_sh(is_s(is0)); Z= Z_sh(is_s(is0));
        ocp.cost.zl_0= z; ocp.cost.zu_0= z;
        ocp.cost.Zl_0= Z; ocp.cost.Zu_0= Z;
    end
end
% slacks: acados orders them [bx, h] per node; lower and upper sides share the weights
if ~isempty(idxsbx) || ~isempty(idxsh)
    ocp.constraints.idxsbx= idxsbx-1;
    ocp.constraints.idxsh= idxsh-1;
    z= [z_sbx; z_sh];
    Z= [Z_sbx; Z_sh];
    ocp.cost.zl= z; ocp.cost.zu= z;
    ocp.cost.Zl= Z; ocp.cost.Zu= Z;
end
if ~isempty(idxsbx) || ~isempty(idxsh_e)
    ocp.constraints.idxsbx_e= idxsbx-1;
    ocp.constraints.idxsh_e= idxsh_e-1;
    z= [z_sbx; z_sh_e];
    Z= [Z_sbx; Z_sh_e];
    ocp.cost.zl_e= z; ocp.cost.zu_e= z;
    ocp.cost.Zl_e= Z; ocp.cost.Zu_e= Z;
end

ts= def.grid.time_steps(:)';
ocp.solver_options.N_horizon= numel(ts);
ocp.solver_options.tf= sum(ts);
ocp.solver_options.time_steps= ts;
fn= fieldnames(def.solver);
for i= 1:numel(fn)
    ocp.solver_options.(fn{i})= def.solver.(fn{i});
end

if ~exist(def.code_dir, 'dir')
    mkdir(def.code_dir);
end
ocp.code_gen_options.code_export_directory= fullfile(def.code_dir, 'c_generated_code');
ocp.code_gen_options.json_file= [def.name '.json'];
creation= struct('output_dir', fullfile(def.code_dir, 'build'));
if isfield(def, 'solver_creation')
    fc= fieldnames(def.solver_creation);
    for i= 1:numel(fc)
        creation.(fc{i})= def.solver_creation.(fc{i});
    end
end
solver= newAcadosSolver(ocp, creation);

scaled_ocp.name= def.name;
scaled_ocp.x_names= def.x_names;
scaled_ocp.u_names= def.u_names;
scaled_ocp.P_scale= def.cost.P_scale;
scaled_ocp.Sx= Sx;
scaled_ocp.x_nom= x_nom;
scaled_ocp.Su= Su;
scaled_ocp.rf= rf;
scaled_ocp.time_steps= ts;
scaled_ocp.t= [0 cumsum(ts)];
scaled_ocp.N= numel(ts);
scaled_ocp.p_idx= def.p_idx;
scaled_ocp.p_values= def.p_values(:);
scaled_ocp.p_added= def.p_added;
scaled_ocp.sym= struct('xs', xs, 'us', us, 'xds', xds, 'p', m.p);
scaled_ocp.expr= struct('f', f_s, 'l', l_s, 'l_e', l_e_s, 'h', h_s, 'h_e', h_e_s);
scaled_ocp.h_names= h_names;
scaled_ocp.h_scale= h_scale;
scaled_ocp.soft= struct('idxsbx', idxsbx, 'idxsh', idxsh);
if isfield(def, 'aug')
    scaled_ocp.aug= def.aug;
end
scaled_ocp.bounds_s= struct('idxbx', idxbx, 'lbx', lbx, 'ubx', ubx, ...
    'idxbu', idxbu, 'lbu', lbu, 'ubu', ubu, 'lh', lh, 'uh', uh);
scaled_ocp.limits= limit_positions(def, idxbx, idxbu);
scaled_ocp.fun.f= Function('f', {xds, xs, us, m.p}, {f_s});
scaled_ocp.fun.l= Function('l', {xs, us, m.p}, {l_s});
scaled_ocp.fun.l_e= Function('l_e', {xs, m.p}, {l_e_s});
y_names= {};
y_expr= [];
if isfield(def, 'outputs')
    y_names= fieldnames(def.outputs)';
    for i= 1:numel(y_names)
        y_expr= [y_expr; sub(def.outputs.(y_names{i}))]; %#ok<AGROW>
    end
end
scaled_ocp.y_names= y_names;
if ~isempty(y_expr)
    scaled_ocp.fun.y= Function('y', {xs, us, m.p}, {y_expr});
end
if ~isempty(h_s)
    scaled_ocp.fun.h= Function('h', {xs, us, m.p}, {h_s});
end
end


function def= sort_limits(def)
% converts the limits to bounds of states and inputs (hard, or soft for a state without hard limit) and constraints h
def.bounds= struct('x', struct(), 'u', struct());
def.soft= struct('x', struct());
def.h= struct('name', {}, 'expr', {}, 'lb', {}, 'ub', {}, 'scale', {}, 'terminal', {}, 'soft', {});
fprintf('%s: %d states, %d inputs, %d steps, %g s\n', def.name, numel(def.x_names), numel(def.u_names), numel(def.grid.time_steps), sum(def.grid.time_steps))
for i= 1:numel(def.limits)
    li= def.limits(i);
    ix= find(strcmp(def.x_names, li.name), 1); iu= find(strcmp(def.u_names, li.name), 1);
    lim= [max(li.lb, -1e10) min(li.ub, 1e10)];   % acados ignores a side at its infinity, 1e10
    both= sum(strcmp({def.limits.name}, li.name)) == 2;
    if isempty(li.w)
        kind= 'hard';
    else
        kind= sprintf('soft, weights %g (linear), %g (quadratic)', li.w);
    end
    fprintf('  limit  %-12s %g ... %g, %s\n', li.name, li.lb, li.ub, kind)
    if ~isempty(ix) && (isempty(li.w) || ~both)
        def.bounds.x.(li.name)= scaled_inf(lim, def.scale.x(ix));
        if ~isempty(li.w), def.soft.x.(li.name)= li.w; end
        continue
    elseif ~isempty(iu) && isempty(li.w)
        def.bounds.u.(li.name)= scaled_inf(lim, def.scale.u(iu));
        continue
    end
    if ~isempty(ix), e= def.model.x(ix); sc= def.scale.x(ix);
    elseif ~isempty(iu), e= def.model.u(iu); sc= def.scale.u(iu);
    else
        e= def.outputs.(li.name);
        sc= max(abs(lim(abs(lim) < 1e10)));
        if isempty(sc) || sc == 0, error('ocpBuild:scale', 'ocpBuild: the limit of %s has no finite value other than 0', li.name), end
    end
    n= li.name; if both && ~isempty(li.w), n= [n '_soft']; end
    lim= scaled_inf(lim, sc);
    def.h(end+1)= struct('name', n, 'expr', e, 'lb', lim(1), 'ub', lim(2), 'scale', sc, 'terminal', ~depends_on(e, def.model.u), 'soft', li.w);
end
fprintf('  cost   %s\n', def.cost.terms{:})
end


function lim= scaled_inf(lim, sc)
% infinite sides must be at least 1e10 after the division by the scale
lim(abs(lim) >= 1e10)= sign(lim(abs(lim) >= 1e10))*1e10*max(sc, 1);
end


function L= limit_positions(def, idxbx, idxbu)
L= struct('name', {}, 'lb', {}, 'ub', {}, 'soft', {}, 'type', {}, 'index', {}, 'index_e', {}, 'scale', {});
for li= def.limits
    ih= find(strcmp({def.h.name}, li.name) | strcmp({def.h.name}, [li.name '_soft']));
    ih= ih(arrayfun(@(h) isempty(h.soft) == isempty(li.w), def.h(ih)));
    ix= find(strcmp(def.x_names, li.name)); iu= find(strcmp(def.u_names, li.name));
    if ~isempty(ih)
        type= 'h'; i= ih; i_e= []; if def.h(ih).terminal, i_e= nnz([def.h(1:ih).terminal]); end
        sc= def.h(ih).scale;
    elseif ~isempty(ix)
        type= 'x'; i= find(idxbx == ix); i_e= i; sc= def.scale.x(ix);
    else
        type= 'u'; i= find(idxbu == iu); i_e= []; sc= def.scale.u(iu);
    end
    L(end+1)= struct('name', li.name, 'lb', li.lb, 'ub', li.ub, 'soft', ~isempty(li.w), 'type', type, 'index', i, 'index_e', i_e, 'scale', sc); %#ok<AGROW>
end
end


function [idx, lb, ub]= named_bounds(bounds, kind, names, S)
idx= []; lb= []; ub= [];
if ~isfield(bounds, kind)
    return
end
b= bounds.(kind);
fn= fieldnames(b);
for i= 1:numel(fn)
    j= find(strcmp(names, fn{i}), 1);
    if isempty(j)
        error('ocpBuild: bound on unknown %s "%s"', kind, fn{i})
    end
    idx(end+1)= j; %#ok<AGROW>
    lb(end+1, 1)= b.(fn{i})(1)/S(j); %#ok<AGROW>
    ub(end+1, 1)= b.(fn{i})(2)/S(j); %#ok<AGROW>
end
[idx, o]= sort(idx);
lb= lb(o);
ub= ub(o);
end


function e= subst1(c)
e= c{1};
end


function tf= depends_on(e, v)
tf= nnz(jacobian(e, v)) > 0;
end
