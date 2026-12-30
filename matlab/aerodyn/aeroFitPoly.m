function aero= aeroFitPoly(aero_ref, lambda, pitch_deg, w, deg, lambda_ub, pitch_deg_ub, value_ub)
% Fits a polynomial in tip speed ratio and pitch angle to an aerodynamic coefficient (least squares). Needs CasADi.
%
% aero_ref           coefficient to be fitted, see aeroCoeff
% lambda, pitch_deg  sample points, e.g. operating points from simulations
% w                  weight of each sample, e.g. v^3 for the error of the aerodynamic power
% deg                [n m]: terms lambda^i*pitch_deg^j with j = 0..m and i = 0..n-j
% lambda_ub, pitch_deg_ub, value_ub   optional: points where the polynomial must not exceed value_ub. Useful for cp:
%                    an optimizer takes advantage of every point where the fit is too high.
% aero               polynomial for aeroCoeff, which limits its inputs to the range of the samples
lambda= lambda(:); pitch_deg= pitch_deg(:); w= w(:);
ex= zeros(0, 2);
for j= 0:deg(2)
    i= (0:deg(1)-j)';
    ex= [ex; i repmat(j, numel(i), 1)]; %#ok<AGROW>
end
value_ref= aeroCoeff(aero_ref, lambda, pitch_deg);
% scale the regressors to O(1) for conditioning
ls= max(abs(lambda)); ts= max(max(abs(pitch_deg)), 1);
X= (lambda/ls).^(ex(:, 1)') .* (pitch_deg/ts).^(ex(:, 2)');
Xw= w.*X; yw= w.*value_ref;
if nargin < 6 || isempty(lambda_ub)
    c= Xw \ yw;
else
    Xu= (lambda_ub(:)/ls).^(ex(:, 1)') .* (pitch_deg_ub(:)/ts).^(ex(:, 2)');
    cu= value_ub(:);
    % normal equations scaled to O(1); the unconstrained solution as start
    H= Xw'*Xw; f= -Xw'*yw; sc= norm(H, 'fro');
    cs= casadi.SX.sym('c', size(X, 2));
    qp= struct('x', cs, 'f', 0.5*cs'*(H/sc)*cs + (f/sc)'*cs, 'g', Xu*cs - cu);
    S= casadi.nlpsol('fit', 'ipopt', qp, struct('print_time', false, 'ipopt', struct('print_level', 0, 'tol', 1e-12)));
    r= S('x0', Xw \ yw, 'lbg', -inf, 'ubg', 0);
    if ~S.stats().success
        error('aeroFitPoly: constrained fit failed (%s)', S.stats().return_status)
    end
    c= full(r.x);
end
aero= struct('type', 'poly', 'coeff', c(:)./(ls.^ex(:, 1).*ts.^ex(:, 2)), 'exp', ex, ...
    'lambda', [min(lambda) max(lambda)], 'pitch_deg', [min(pitch_deg) max(pitch_deg)]);
end

