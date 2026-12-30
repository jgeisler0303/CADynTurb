function f= kpiWindWeights(v, v_mean, k, dv)
% Probability of the wind-speed bins [v - dv/2, v + dv/2] (lower edge clamped at 0) under a
% Weibull distribution with mean v_mean and shape k (k = 2: Rayleigh, IEC 61400-1 classes with
% v_mean = 0.2*v_ref). dv default 1 m/s. Weights for aggregating per-speed KPIs over a speed grid;
% they do not sum to 1 unless the grid covers all wind: normalise with sum(f) for a mean over the
% grid, use f as is for a long-term mean per unit time including standstill.
if nargin < 4, dv= 1; end
c= v_mean/gamma(1 + 1/k);
F= @(x) 1 - exp(-(max(x, 0)/c).^k);
f= F(v + dv/2) - F(v - dv/2);
end
