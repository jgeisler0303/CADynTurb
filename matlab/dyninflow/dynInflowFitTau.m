function Tt= dynInflowFitTau(LAM, TH, lam, th, vals, w_smooth)
% Smooth table over (LAM, TH) from scattered per-target values (e.g. median T*V of the step fits):
% least squares on the nodes of the targets plus second-difference smoothing, which also fills
% nodes without data.
%
% lam, th, vals  target coordinates (on grid nodes) and values; NaN values are ignored
% w_smooth       weight of the smoothing term (default 1)
if nargin < 6, w_smooth= 1; end
nL= numel(LAM); nT= numel(TH); nG= nL*nT;
ok= ~isnan(vals);
[~, iL]= min(abs(lam(ok) - LAM(:)'), [], 2); [~, iT]= min(abs(th(ok) - TH(:)'), [], 2);
F= sparse(1:nnz(ok), sub2ind([nL nT], iL, iT), 1, nnz(ok), nG);
DL= kron(speye(nT), diff(speye(nL), 2));
DT= kron(diff(speye(nT), 2), speye(nL));
M= [F; sqrt(w_smooth)*DL; sqrt(w_smooth)*DT];
b= [vals(ok); zeros(size(DL, 1) + size(DT, 1), 1)];
% clamp to the data range: the smoothing extrapolates second differences and can leave it (even
% below zero) far from the targets
Tt= min(max(reshape(M\b, nL, nT), min(vals(ok))), max(vals(ok)));
