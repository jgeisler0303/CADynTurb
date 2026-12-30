% Unit tests for kpiWindWeights; run with runtests('matlab/tests/test_kpiWindWeights.m').

%% Rayleigh: closed form (c = 2*v_mean/sqrt(pi))
v= 4:22;
c= 2*10/sqrt(pi);
f_ref= exp(-(max(v - 0.5, 0)/c).^2) - exp(-((v + 0.5)/c).^2);
assert(max(abs(kpiWindWeights(v, 10, 2) - f_ref)) < 1e-14)

%% Bins covering all wind sum to 1 and reproduce the mean
v= 0:0.25:100;
f= kpiWindWeights(v, 8.5, 2.3, 0.25);
assert(abs(sum(f) - 1) < 1e-12, 'sum %g', sum(f))
assert(abs(sum(f.*v) - 8.5) < 1e-3, 'mean %g', sum(f.*v))
