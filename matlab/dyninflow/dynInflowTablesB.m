function B= dynInflowTablesB(Q, S_grid)
% Frozen-induction blade-element tables (the tabulated form of beyond_cp): rotor coefficients when
% the rotor-averaged axial induction is s times its quasi-steady value, with the quasi-steady
% radial shape and quasi-steady tangential induction.
%
% Q       dynInflowQS result (grid, radial induction, aero data)
% S_grid  vector of s = a_bar/a_bar_qs, must contain 1
%
% B       .LAM, .TH, .S, .cq, .ct (nLAM x nTH x nS), anchored so that s = 1 reproduces Q.cq/Q.ct
%         exactly (.anchor_cq/.anchor_ct: raw blade-element value / AeroDyn value at s = 1)
d= Q.data;
r= d.R(:)'; c= d.chord(:)'; beta= d.twist(:)'; R= Q.R;
nL= numel(Q.LAM); nT= numel(Q.TH); nS= numel(S_grid);
[LL, TT]= ndgrid(Q.LAM, Q.TH*pi/180);
cq= zeros(nL, nT, nS); ct= zeros(nL, nT, nS);
for k= 1:nS
    ax= S_grid(k)*Q.ax; tn= Q.tn;
    vn= 1 - ax;                                   % axial velocity / V
    vt= LL.*reshape(r/R, 1, 1, []).*(1 + tn);     % tangential velocity / V
    W2= vn.^2 + vt.^2;
    phi= atan2(vn, vt);
    alpha= phi - TT - reshape(beta, 1, 1, []);
    [cl, cd]= polarLookup(d, alpha);
    cx= cl.*cos(phi) + cd.*sin(phi);
    cy= cl.*sin(phi) - cd.*cos(phi);
    % per V^2 and rho/2: thrust and torque of B blades, normalised by the rotor disk
    fx= reshape(c, 1, 1, []).*cx.*W2;
    fy= reshape(c, 1, 1, []).*cy.*W2;
    T= d.B*trapz(r, fx, 3);
    M= d.B*trapz(r, fy.*reshape(r, 1, 1, []), 3);
    ct(:, :, k)= T/(pi*R^2);
    cq(:, :, k)= M/(pi*R^3);
end
k1= find(abs(S_grid - 1) < 1e-12, 1);
if isempty(k1), error('S_grid must contain 1'), end
B.anchor_cq= cq(:, :, k1)./Q.cq; B.anchor_ct= ct(:, :, k1)./Q.ct;
% additive anchoring: multiplicative would blow up where the quasi-steady value crosses zero
B.cq= cq - cq(:, :, k1) + Q.cq; B.ct= ct - ct(:, :, k1) + Q.ct;
B.LAM= Q.LAM; B.TH= Q.TH; B.S= S_grid(:)';
end

function [cl, cd]= polarLookup(d, alpha)
% linear in alpha per node's airfoil (AeroDyn InterpOrd default); alpha wrapped to [-pi, pi)
alpha= mod(alpha + pi, 2*pi) - pi;
cl= zeros(size(alpha)); cd= zeros(size(alpha));
for i= 1:numel(d.airfoil_idx)
    af= d.AirFoil(d.airfoil_idx(i));
    a= alpha(:, :, i);
    cl(:, :, i)= interp1(af.alpha, af.cl, a, 'linear', 'extrap');
    cd(:, :, i)= interp1(af.alpha, af.cd, a, 'linear', 'extrap');
end
end
