% Unit tests for kpiPairedCompare; run with runtests('matlab/tests/test_kpiPairedCompare.m').
% Hand example: bins 8 and 12 m/s, two seeds each, weights 0.25/0.75; B is constant within a bin, so
% the bootstrap distribution of A's bin means is {lo, mid, hi} with probabilities 1/4, 1/2, 1/4.
%   E:   A 8: [10 12], 12: [20 22]; B 8: [10 10], 12: [20 20]
%        pooled A = .25*11 + .75*21 = 18.5, B = 17.5, gain = 1/17.5
%        resampled pooled A ranges 17.5 (P = 1/16) .. 19.5 (P = 1/16) -> 90 % interval [0, 2/17.5]
%   DEL (m = 2): A 8: [3 4], 12: [1 1]; B 8: [4 4], 12: [2 2]
%        pooled A = sqrt(.25*12.5 + .75*1) = sqrt(3.875), B = sqrt(.25*16 + .75*4) = sqrt(7)
%        contributions (damage): .25*(12.5 - 16)/7 = -0.125, .75*(1 - 4)/7 = -9/28

A = table([8; 8; 12; 12], ["s1"; "s2"; "s1"; "s2"], [10; 12; 20; 22], [3; 4; 1; 1], 'VariableNames', {'URef', 'seed', 'E', 'DEL'});
B = table([12; 12; 8; 8], ["s2"; "s1"; "s2"; "s1"], [20; 20; 10; 10], [2; 2; 4; 4], 'VariableNames', {'URef', 'seed', 'E', 'DEL'});
kpis = struct('name', {'E', 'DEL'}, 'kind', {'mean', 'del'}, 'm', {NaN, 2});
R = kpiPairedCompare(A, B, kpis, 'Weights', [1 3]);
p = R.pooled;
tol = 1e-12;

%% Pooled values and gains
assert(abs(p.A(1) - 18.5) < tol && abs(p.B(1) - 17.5) < tol)
assert(abs(p.gain(1) - 1/17.5) < tol)
assert(abs(p.A(2) - sqrt(3.875)) < tol && abs(p.B(2) - sqrt(7)) < tol)
assert(abs(p.gain(2) - (sqrt(3.875/7) - 1)) < tol)
assert(isequal(R.w, [0.25 0.75]) && isequal(R.n, [2 2]))

%% Bootstrap interval of the pooled energy gain is the exact discrete one
assert(abs(p.lo(1)) < tol && abs(p.hi(1) - 2/17.5) < tol, 'interval [%g %g]', p.lo(1), p.hi(1))

%% Per-bin values, intervals and contributions
T = R.bin.E;
assert(isequal(T.URef', [8 12]))
assert(max(abs(T.gain' - [0.1 0.05])) < tol)
assert(max(abs(T.diff' - [1 1])) < tol)
assert(abs(T.lo(1)) < tol && abs(T.hi(1) - 0.2) < tol)
assert(abs(sum(T.contrib) - p.gain(1)) < tol)
D = R.bin.DEL;
assert(max(abs(D.A' - [sqrt(12.5) 1])) < tol)
assert(max(abs(D.contrib' - [-0.125 -9/28])) < tol)
assert(abs(sum(D.contrib) - ((1 + p.gain(2))^2 - 1)) < tol)

%% Reproducible with the same RNG seed; default weights are Weibull(10, 2) renormalised
R2 = kpiPairedCompare(A, B, kpis, 'Weights', [1 3]);
assert(isequal(R2.pooled, R.pooled))
R3 = kpiPairedCompare(A, B, kpis);
w = kpiWindWeights([8 12], 10, 2);
assert(max(abs(R3.w - w/sum(w))) < tol && max(abs(R3.w_raw - w)) < tol)

%% Unpaired or non-finite cases are rejected
Bm = B(1:3, :);
try, kpiPairedCompare(A, Bm, kpis); error('no error'), catch e, assert(contains(e.message, 'unpaired'), e.message), end
An = A; An.E(2) = NaN;
try, kpiPairedCompare(An, B, kpis); error('no error'), catch e, assert(contains(e.message, 'non-finite'), e.message), end
