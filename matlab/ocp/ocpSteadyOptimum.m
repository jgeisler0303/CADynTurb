function so= ocpSteadyOptimum(scaled_ocp, p, starts, n_levels)
% Best steady operating point of an OCP built by ocpBuild: minimum of the stage cost with all derivatives zero and all
% limits kept, calculated with IPOPT from several starts. Soft limits are treated as hard.
%
% p         parameter vector
% starts    states to start from (nx x n, physical units). [] or missing: a grid of n_levels values (default 5) over the
%           range of each state that has limits
%
% so        best solution: .x, .u, .y (physical units), .cost, and the multipliers of the scaled problem: .lam_f (model
%           equations), .lam_x (limits of the states), .lam_h (other limits, names in scaled_ocp.h_names)
%           .starts: result of every start, .n_success: how many of them converged. An error is raised if none did.
if nargin < 3, starts= []; end
if nargin < 4, n_levels= 5; end

import casadi.*
xs= scaled_ocp.sym.xs;
us= scaled_ocp.sym.us;
nx= numel(scaled_ocp.Sx);
nu= numel(scaled_ocp.Su);
z= [xs; us];
g= substitute(scaled_ocp.expr.f, scaled_ocp.sym.xds, 0*scaled_ocp.sym.xds);
lbg= zeros(nx, 1);
ubg= zeros(nx, 1);
if ~isempty(scaled_ocp.expr.h)
    g= [g; scaled_ocp.expr.h];
    lbg= [lbg; scaled_ocp.bounds_s.lh];
    ubg= [ubg; scaled_ocp.bounds_s.uh];
end

lbz= -inf(nx+nu, 1);
ubz= inf(nx+nu, 1);
b= scaled_ocp.bounds_s;
lbz(b.idxbx)= b.lbx;
ubz(b.idxbx)= b.ubx;
lbz(nx+b.idxbu)= b.lbu;
ubz(nx+b.idxbu)= b.ubu;

nlp= struct('x', z, 'f', scaled_ocp.expr.l, 'g', g, 'p', scaled_ocp.sym.p);
% no relaxation of the limits: IPOPT could otherwise leave the coefficient table at its edge (pitch 0 deg), where the
% coefficient has a kink, and not converge
opts= struct('print_time', false, 'ipopt', struct('print_level', 0, 'tol', 1e-10, 'acceptable_tol', 1e-8, ...
    'bound_relax_factor', 0));
S= nlpsol('steady_opt', 'ipopt', nlp, opts);

if isempty(starts)
    starts= box_grid(scaled_ocp, n_levels);
end
ns= size(starts, 2);
all= struct('x', cell(1, ns), 'u', [], 'cost', [], 'success', [], 'lam_f', [], 'lam_x', [], 'lam_h', []);
best= 0;
for i= 1:ns
    z0= [starts(:, i)./scaled_ocp.Sx; zeros(nu, 1)];
    r= S('x0', z0, 'p', p(:), 'lbx', lbz, 'ubx', ubz, 'lbg', lbg, 'ubg', ubg);
    st= S.stats();
    zs= full(r.x);
    all(i).x= zs(1:nx).*scaled_ocp.Sx;
    all(i).u= zs(nx+1:end).*scaled_ocp.Su;
    all(i).cost= full(r.f);
    all(i).success= st.success;
    lg= full(r.lam_g);
    all(i).lam_f= lg(1:nx);
    all(i).lam_h= lg(nx+1:end);
    lx= full(r.lam_x);
    all(i).lam_x= lx(1:nx);
    if st.success && (best==0 || all(i).cost < all(best).cost)
        best= i;
    end
end
if best==0
    error('ocpSteadyOptimum: no start converged')
end
so= all(best);
so.starts= all;
so.n_success= sum([all.success]);
if isfield(scaled_ocp.fun, 'y')
    so.y= full(scaled_ocp.fun.y(so.x./scaled_ocp.Sx, so.u./scaled_ocp.Su, p(:)));
end
end


function s= box_grid(scaled_ocp, n_levels)
b= scaled_ocp.bounds_s;
nx= numel(scaled_ocp.Sx);
levels= cell(1, nx);
for i= 1:nx
    j= find(b.idxbx==i, 1);
    if isempty(j)
        levels{i}= scaled_ocp.x_nom(i);
    else
        levels{i}= linspace(b.lbx(j), b.ubx(j), n_levels)*scaled_ocp.Sx(i);
    end
end
g= cell(1, nx);
[g{:}]= ndgrid(levels{:});
s= cell2mat(cellfun(@(c) c(:)', g', 'UniformOutput', false));
end
