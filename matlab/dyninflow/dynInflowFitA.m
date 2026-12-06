function A= dynInflowFitA(Q, P, jump_q, jump_t, opts)
% Fitted correction tables of model A (Geisler, "Simplified dynamic inflow for control engineering
% models"), jointly for C_q and C_t with one shared fictitious induction a~(lambda, theta):
%   c_x = c_x_qs + D_x * ((1 - v/V)^2 - (1 - a~)^2)          (squared variant)
% fitted to the value just after steps from steady origins, where v = V0*a~(origin) is frozen.
%
% Q       dynInflowQS result on the table grid (targets of P must lie on its nodes)
% P       step table (lam0, th0, v0, lam1, th1, v1)
% jump_q, jump_t  c(0+) - c_qs(target) per step for C_q and C_t
% opts    .fit_a     true: a~ fitted (paper); false: a~ = a_bar_qs (physical, D only, linear)
%         .w_smooth  weight of second differences (default 1e-2); .w_anchor of a~ - a_bar_qs (1e-4)
%
% A       .LAM, .TH, .a, .Dq, .Dt (tables), .rms_rel_q/.rms_rel_t (fit residual / rms jump)
o= struct('fit_a', true, 'w_smooth', 1e-2, 'w_anchor', 1e-4);
if nargin > 4, for f= fieldnames(opts)', o.(f{1})= opts.(f{1}); end, end
nL= numel(Q.LAM); nT= numel(Q.TH); nG= nL*nT;
n= height(P);

% target node and bilinear interpolation of the origin, as sparse matrices over the flat grid
[~, iL1]= min(abs(P.lam1 - Q.LAM), [], 2); [~, iT1]= min(abs(P.th1 - Q.TH), [], 2);
if any(abs(Q.LAM(iL1)' - P.lam1) > 1e-9 | abs(Q.TH(iT1)' - P.th1) > 1e-9), error('targets must lie on grid nodes'), end
SEL= sparse(1:n, sub2ind([nL nT], iL1, iT1), 1, n, nG);
INT= interpMatrix(Q.LAM, Q.TH, P.lam0, P.th0);
ratio= P.v0./P.v1;

sq= rms(jump_q); st= rms(jump_t);
a= optimvar('a', nL, nT);
Dq= optimvar('Dq', nL, nT); Dt= optimvar('Dt', nL, nT);
if o.fit_a
    av= reshape(a, [], 1);
else
    av= Q.a_bar(:);
end
a0= ratio.*(INT*av); a1= SEL*av;
g= (1 - a0).^2 - (1 - a1).^2;
eq= (SEL*reshape(Dq, [], 1)).*g - jump_q;
et= (SEL*reshape(Dt, [], 1)).*g - jump_t;
% D in units of the rms jump per unit of g (g is O(0.1)), smoothness in those units
dsc_q= sq/0.1; dsc_t= st/0.1;
obj= sum((eq/sq).^2) + sum((et/st).^2) ...
    + o.w_smooth*(sum(d2(Dq/dsc_q).^2) + sum(d2(Dt/dsc_t).^2));
if o.fit_a
    obj= obj + o.w_smooth*sum(d2(a/0.1).^2) + o.w_anchor*sum(((a - Q.a_bar)/0.1).^2, 'all');
end
prob= optimproblem('Objective', obj);
x0.Dq= zeros(nL, nT); x0.Dt= zeros(nL, nT);
if o.fit_a, x0.a= Q.a_bar; end
% with a~ fixed the problem is linear and solve() picks lsqlin
if o.fit_a, so= optimoptions('lsqnonlin', 'Display', 'off', 'MaxIterations', 400); else, so= optimoptions('lsqlin', 'Display', 'off'); end
sol= solve(prob, x0, 'Options', so);
A.LAM= Q.LAM; A.TH= Q.TH;
if o.fit_a, A.a= sol.a; else, A.a= Q.a_bar; end
A.Dq= sol.Dq; A.Dt= sol.Dt; A.fit_a= o.fit_a; A.opts= o;
gs= (1 - ratio.*(INT*A.a(:))).^2 - (1 - SEL*A.a(:)).^2;
A.rms_rel_q= rms((SEL*A.Dq(:)).*gs - jump_q)/sq;
A.rms_rel_t= rms((SEL*A.Dt(:)).*gs - jump_t)/st;
end

function e= d2(x)
% second differences in both table directions, flattened
e= [reshape(x(3:end, :) - 2*x(2:end-1, :) + x(1:end-2, :), [], 1); ...
    reshape(x(:, 3:end) - 2*x(:, 2:end-1) + x(:, 1:end-2), [], 1)];
end

function M= interpMatrix(LAM, TH, lq, tq)
nL= numel(LAM); nT= numel(TH); n= numel(lq);
lq= min(max(lq, LAM(1)), LAM(end)); tq= min(max(tq, TH(1)), TH(end));
i= min(max(discretize(lq, LAM), 1), nL-1); j= min(max(discretize(tq, TH), 1), nT-1);
fl= (lq - LAM(i)')./(LAM(i+1)' - LAM(i)'); ft= (tq - TH(j)')./(TH(j+1)' - TH(j)');
rows= repmat((1:n)', 4, 1);
cols= [sub2ind([nL nT], i, j); sub2ind([nL nT], i+1, j); sub2ind([nL nT], i, j+1); sub2ind([nL nT], i+1, j+1)];
vals= [(1-fl).*(1-ft); fl.*(1-ft); (1-fl).*ft; fl.*ft];
M= sparse(rows, cols, vals, n, nL*nT);
end
