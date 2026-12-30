function R = kpiPairedCompare(A, B, kpis, opts)
% Paired comparison of controller A against baseline B on the same wind cases (multi-seed sets):
% Weibull-pooled gains with a paired bootstrap interval, per-bin gains and differences with intervals,
% and each bin's contribution to the pooled gain.
%
% A, B   tables, one row per case, with variables URef (bin), seed (any key that pairs a case of A with
%        one of B within a bin) and the KPI columns. Every case must be paired and finite.
% kpis   struct array or table: name (KPI column), kind ('mean' or 'del'), m (Wöhler exponent, 'del')
%          mean: bin value = mean over seeds;              pooled = sum_b w_b * bin value
%          del:  bin value = (mean over seeds of x^m)^(1/m); pooled = (sum_b w_b * mean_s x^m)^(1/m)
%        gain = value_A / value_B - 1 (pooled and per bin).
% opts   .Weights  bin weights: [] (Weibull mean 10 m/s, k = 2, kpiWindWeights, 1 m/s bins), a function
%                  handle @(v), or a vector over the sorted bins; normalised to sum 1 over the bins
%        .NBoot    bootstrap resamples (10000); .Level interval level (0.9); .Seed RNG seed (1)
%
% Bootstrap: within each bin, seed indices are drawn with replacement, the same indices for A and B;
% the interval is the nearest-rank percentile interval of the resampled statistic.
% Contribution of bin b to the pooled gain: w_b (S_A,b - S_B,b) / sum_b w_b S_B,b, with S = mean_s x for
% 'mean' and mean_s x^m (damage) for 'del'. The contributions sum to the pooled gain for 'mean' and to
% (1 + gain)^m - 1 for 'del'.
%
% R      .bins, .w (normalised), .n (paired seeds per bin), .w_raw (weights before normalising; their
%        sum is the probability mass the bins cover, for the default Weibull)
%        .pooled  table: name, kind, m, A, B, gain, lo, hi
%        .bin.<name>  table: URef, w, n, A, B, gain, lo, hi, diff (mean A - B), diff_lo, diff_hi,
%                 A_std, B_std, diff_std (over seeds), contrib
arguments
    A table
    B table
    kpis
    opts.Weights = []
    opts.NBoot (1,1) double {mustBePositive, mustBeInteger} = 10000
    opts.Level (1,1) double {mustBeInRange(opts.Level, 0, 1, 'exclusive')} = 0.9
    opts.Seed (1,1) double = 1
end
if istable(kpis), kpis = table2struct(kpis); end
names = string({kpis.name});
for t = {A, B}
    miss = setdiff(["URef" "seed" names], string(t{1}.Properties.VariableNames));
    if ~isempty(miss), error('kpiPairedCompare: missing variables %s', strjoin(miss, ', ')), end
end
[P, n_b, bins] = pairCases(A, B, names);

if isempty(opts.Weights)
    w_raw = kpiWindWeights(bins, 10, 2);
elseif isa(opts.Weights, 'function_handle')
    w_raw = opts.Weights(bins);
else
    w_raw = opts.Weights(:)';
    if numel(w_raw) ~= numel(bins), error('kpiPairedCompare: %d weights for %d bins', numel(w_raw), numel(bins)), end
end
w = w_raw / sum(w_raw);

rs = RandStream('mt19937ar', 'Seed', opts.Seed);
nb = numel(bins);
% one index draw per bin, shared by all KPIs and by A and B (paired)
idx = cell(1, nb);
for b = 1:nb, idx{b} = randi(rs, n_b(b), opts.NBoot, n_b(b)); end
a2 = (1 - opts.Level)/2;
ci = @(x) nearestRank(x, [a2 1 - a2]);

R = struct('bins', bins, 'w', w, 'w_raw', w_raw, 'n', n_b, 'level', opts.Level, 'n_boot', opts.NBoot);
pooled = cell(numel(kpis), 8);
for k = 1:numel(kpis)
    nm = names(k);
    kind = string(kpis(k).kind);
    if kind == "del", m = kpis(k).m; else, m = 1; end
    if ~ismember(kind, ["mean" "del"]), error('kpiPairedCompare: kind %s', kind), end
    % S: per-bin mean of x^m (m = 1 for 'mean'); bin value S^(1/m); pooled (w*S)^(1/m)
    SA = zeros(1, nb); SB = SA; SAb = zeros(opts.NBoot, nb); SBb = SAb; Db = SAb;
    T = table(bins(:), w(:), n_b(:), 'VariableNames', {'URef', 'w', 'n'});
    [T.A, T.B, T.gain, T.lo, T.hi, T.diff, T.diff_lo, T.diff_hi, T.A_std, T.B_std, T.diff_std, T.contrib] = deal(zeros(nb, 1));
    for b = 1:nb
        xa = P{b}.(nm + "_A"); xb = P{b}.(nm + "_B");
        SA(b) = mean(xa.^m); SB(b) = mean(xb.^m);
        XA = xa(idx{b}); XB = xb(idx{b});
        if n_b(b) == 1, XA = XA(:); XB = XB(:); end
        SAb(:, b) = mean(XA.^m, 2); SBb(:, b) = mean(XB.^m, 2); Db(:, b) = mean(XA - XB, 2);
        T.A(b) = SA(b)^(1/m); T.B(b) = SB(b)^(1/m);
        T.gain(b) = T.A(b)/T.B(b) - 1;
        T(b, {'lo', 'hi'}) = num2cell(ci((SAb(:, b)./SBb(:, b)).^(1/m) - 1));
        T.diff(b) = mean(xa - xb);
        T(b, {'diff_lo', 'diff_hi'}) = num2cell(ci(Db(:, b)));
        T.A_std(b) = std(xa); T.B_std(b) = std(xb); T.diff_std(b) = std(xa - xb);
    end
    pB = w*SB';
    T.contrib = (w.*(SA - SB)/pB)';
    pa = (w*SA')^(1/m); pb = pB^(1/m);
    g = ci(((SAb*w')./(SBb*w')).^(1/m) - 1);
    pooled(k, :) = {nm, kind, m, pa, pb, pa/pb - 1, g(1), g(2)};
    R.bin.(nm) = T;
end
R.pooled = cell2table(pooled, 'VariableNames', {'name', 'kind', 'm', 'A', 'B', 'gain', 'lo', 'hi'});
end

function [P, n_b, bins] = pairCases(A, B, names)
bins = unique([A.URef; B.URef])';
P = cell(1, numel(bins)); n_b = zeros(1, numel(bins));
for b = 1:numel(bins)
    a = A(A.URef == bins(b), :); c = B(B.URef == bins(b), :);
    ka = string(a.seed); kb = string(c.seed);
    if numel(unique(ka)) ~= numel(ka) || numel(unique(kb)) ~= numel(kb)
        error('kpiPairedCompare: duplicate seed in bin %g', bins(b))
    end
    if ~isempty(setxor(ka, kb))
        error('kpiPairedCompare: unpaired cases in bin %g: %s', bins(b), strjoin(setxor(ka, kb), ', '))
    end
    [~, ia, ib] = intersect(ka, kb, 'stable');
    p = table();
    for nm = names
        p.(nm + "_A") = a.(nm)(ia); p.(nm + "_B") = c.(nm)(ib);
        if ~all(isfinite([p.(nm + "_A"); p.(nm + "_B")]))
            error('kpiPairedCompare: non-finite %s in bin %g', nm, bins(b))
        end
    end
    P{b} = p; n_b(b) = numel(ia);
end
end

function q = nearestRank(x, p)
s = sort(x(:));
n = numel(s);
q = s(min(max(ceil(p*n), 1), n))';
end
