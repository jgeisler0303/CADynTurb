function traj= ocpSolve(solver, scaled_ocp, x0, p, init)
% Solves an OCP built by ocpBuild. All quantities are in physical units.
%
% x0    initial state in the order of scaled_ocp.x_names: states of the model first, then the filter states and the former
%       inputs in the order in which ocpAddFilterState and ocpInputsToStates added them
% p     parameter vector, or matrix with one column for each of the N+1 nodes, e.g. for a wind prediction
% init  optional struct: .x (nx x N+1), .u (nu x N) start of the iteration (default: x0 constant, inputs 0);
%       .x_e (nx x 1) prescribed final values of states that have a limit (NaN: free), only for this call
%
% traj  .t, .x, .u, .y (outputs at the nodes) with .x_names, .u_names, .y_names; .status (0: converged), .cost,
%       .sqp_iter, .time_tot, .time_wall (s), .res (residuals)

N= scaled_ocp.N;
nx= numel(scaled_ocp.Sx);
nu= numel(scaled_ocp.Su);
x0= x0(:);
if nargin<5 || isempty(init)
    init= struct();
end
if ~isfield(init, 'x')
    init.x= repmat(x0, 1, N+1);
end
if ~isfield(init, 'u')
    init.u= zeros(nu, N);
end

solver.reset();
solver.set('constr_x0', x0./scaled_ocp.Sx);
if isvector(p), P= repmat(p(:), 1, N+1); else, P= p; end
if size(P, 2) ~= N+1, error('p must be a vector or have N+1 = %d columns', N+1); end
for k= 0:N
    solver.set('p', P(:, k+1), k);
end
solver.set('init_x', init.x./scaled_ocp.Sx);
solver.set('init_u', init.u./scaled_ocp.Su);
solver.set('init_pi', zeros(nx, N));
b= scaled_ocp.bounds_s;
if ~isempty(b.idxbx)
    lbe= b.lbx; ube= b.ubx;
    if isfield(init, 'x_e')
        xe= init.x_e(b.idxbx)./scaled_ocp.Sx(b.idxbx);
        k= ~isnan(xe);
        lbe(k)= xe(k); ube(k)= xe(k);
    end
    solver.set('constr_lbx', lbe, N);
    solver.set('constr_ubx', ube, N);
end

t_start= tic;
solver.solve();
traj.time_wall= toc(t_start);

traj.status= solver.get('status');
traj.sqp_iter= solver.get('sqp_iter');
traj.time_tot= solver.get('time_tot');
traj.cost= solver.get('cost_value');
traj.res= solver.get('residuals');
traj.t= scaled_ocp.t;
traj.x= solver.get('x') .* scaled_ocp.Sx;
traj.u= solver.get('u') .* scaled_ocp.Su;
traj.x_names= scaled_ocp.x_names;
traj.u_names= scaled_ocp.u_names;
traj.y_names= scaled_ocp.y_names;
traj.p= p(:);
if ~isvector(p), traj.p= P; end
if isfield(scaled_ocp.fun, 'y')
    u_nodes= [traj.u traj.u(:, end)];
    ym= scaled_ocp.fun.y.map(N+1);
    traj.y= full(ym(traj.x./scaled_ocp.Sx, u_nodes./scaled_ocp.Su, P));
else
    traj.y= zeros(0, N+1);
end
end
