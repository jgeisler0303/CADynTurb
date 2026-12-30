% Unit tests for aeroCoeff, aeroExtendPitch and aeroFitPoly; run with runtests('matlab/tests/test_aeroCoeff.m'). Needs CasADi.
lambda= 1:0.5:13; pitch_deg= 0:0.5:30;
f= @(l, p) 0.4 - 0.01*(l - 8).^2 - 0.004*p.*l + 0.0002*p.^2;   % polynomial of degree 2 in both variables
[L, P]= meshgrid(lambda, pitch_deg);
aero= struct('type', 'bspline', 'lambda', lambda, 'pitch_deg', pitch_deg, 'value', f(L, P));
in= L(:) >= 5 & L(:) <= 10 & P(:) <= 10;   % samples for the polynomial
near= @(a, b, tol) assert(max(abs(a(:) - b(:))) < tol, 'largest difference %g', max(abs(a(:) - b(:))));

%% Interpolation: rows are pitch angles, columns lambda; the size of the inputs is kept
near(aeroCoeff(aero, L, P), aero.value, 1e-12)
near(aeroCoeff(aero, [7.2 8.3], [1.1 4.7]), f([7.2 8.3], [1.1 4.7]), 1e-12)
bil= aero; bil.type= 'bilinear';
near(aeroCoeff(bil, 8.25, 2), (f(8, 2) + f(8.5, 2))/2, 1e-12)
c= aeroCoeff(aero, 8, [1; 2; 3]);
assert(isequal(size(c), [3 1])), near(c, f(8, [1; 2; 3]), 1e-12)

%% Inputs outside the table are limited to its edge
near(aeroCoeff(aero, [0 20 8 8], [2 2 -5 40]), f([1 13 8 8], [2 2 0 30]), 1e-12)

%% CasADi expressions give the same values
x= casadi.SX.sym('x', 2);
poly= aeroFitPoly(aero, L(:), P(:), ones(numel(L), 1), [2 2]);
F= casadi.Function('F', {x}, {aeroCoeff(poly, x(1), x(2))});
near(full(F([7.2; 1.1])), aeroCoeff(poly, 7.2, 1.1), 1e-12)
x= casadi.MX.sym('x', 2);
F= casadi.Function('F', {x}, {aeroCoeff(aero, x(1), x(2))});
near(full(F([7.2; 1.1])), aeroCoeff(aero, 7.2, 1.1), 1e-12)

%% Extension: original table unchanged, continued linearly below the first pitch angle
ext= aeroExtendPitch(aero, 3);
assert(isequal(ext.pitch_deg, [-1.5 -1 -0.5 pitch_deg]) && isequal(ext.value(4:end, :), aero.value))
near(ext.value(1, :), aero.value(1, :) - 3*(aero.value(2, :) - aero.value(1, :)), 1e-12)
% no kink: the slope is the same on both sides of 0 deg; without extension it is zero below
d= 1e-4; slopes= @(a) [aeroCoeff(a, 8, d) - aeroCoeff(a, 8, 0), aeroCoeff(a, 8, 0) - aeroCoeff(a, 8, -d)]/d;
s= slopes(ext); assert(abs(s(1) - s(2)) < 1e-3*abs(s(1)), 'kink: %g and %g', s)
s= slopes(aero); assert(s(2) == 0 && abs(s(1)) > 0.01)

%% Polynomial fit: exact for a polynomial, limited to the range of the samples
poly= aeroFitPoly(aero, L(in), P(in), ones(nnz(in), 1), [3 2]);
near(aeroCoeff(poly, L(in), P(in)), f(L(in), P(in)), 1e-9)
near(aeroCoeff(poly, [3 12], [2 20]), f([5 10], [2 10]), 1e-9)

%% Polynomial fit with upper limit
v_ub= f(L(in), P(in)) - 0.01*(L(in) > 8);
poly= aeroFitPoly(aero, L(in), P(in), ones(nnz(in), 1), [3 2], L(in), P(in), v_ub);
assert(max(aeroCoeff(poly, L(in), P(in)) - v_ub) < 1e-6, 'fit above the limit')

%% Unknown type
bad= aero; bad.type= 'spline'; msg= '';
try, aeroCoeff(bad, 8, 1); catch e, msg= e.message; end
assert(contains(msg, 'unknown type "spline"'))
