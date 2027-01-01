function k = computeKPIs(d, opts)
% Scalar KPIs of one simulation loaded with loadData (tscollection).
%
% d              simulation as returned by loadData, constant time step
% opts.TStart    start of the evaluation (s)
% opts.Channels  table of the KPIs to calculate, see kpiDefaults
%
% k has one field <name>_<operation> per KPI, the evaluated duration T_eval (s) and the energy E_kWh. KPIs whose signals
% are not in d are left out with a warning (identifier computeKPIs:missingSignal). Signals may have several columns
% (e.g. blades). DELs use 1 Hz equivalent cycles over the evaluated duration and load ranges, not amplitudes.
% Load cycles are counted with rainflow of the Signal Processing Toolbox, without the toolbox by the same method here.
arguments
    d tscollection
    opts.TStart (1,1) double = 30
    opts.Channels table = kpiDefaults()
end

t = d.Time;
idx = t >= opts.TStart;
T = t(find(idx, 1, 'last')) - t(find(idx, 1));
dt = t(2) - t(1);
k = struct();
k.T_eval = T;

names = d.gettimeseriesnames;
missing = strings(0);
for i = 1:height(opts.Channels)
    c = opts.Channels(i, :);
    % '#' expands to blades 1..3: KPIs per blade, then averaged (max for extremes).
    % Averages over the blades cancel 1P loads, so blade loads must not be
    % calculated from them.
    sig = cellstr(strrep(char(c.signal), '#', ["1" "2" "3"]));
    if ~contains(c.signal, '#'), sig = sig(1); end
    if ~all(ismember(sig, names))
        missing(end+1) = c.name + " (" + c.signal + ")"; %#ok<AGROW>
        continue
    end
    x = cell2mat(cellfun(@(s) d.get(s).Data(idx, :), sig, 'UniformOutput', false));
    key = char(c.name);
    for op = split(char(c.ops), ',')'
        switch op{1}
            case 'mean', v = mean(mean(x));
            case 'std', v = mean(std(x));
            case 'max', v = max(x, [], 'all');
            case 'min', v = min(x, [], 'all');
            case 'absmax', v = max(abs(x), [], 'all');
            case 'travel', v = mean(sum(abs(diff(x))));
            case 'msrate', v = mean(mean((diff(x)/dt).^2));
            case 'ms', v = mean(mean(x.^2));
            case 'ti', v = std(x(:, 1)) / mean(x(:, 1));
            case 'del', v = mean(arrayfun(@(j) del(x(:, j), c.m, T), 1:size(x, 2)));
            otherwise, error('unknown KPI operation "%s"', op{1})
        end
        k.([key '_' op{1}]) = v;
    end
end

if ~isempty(missing)
    warning('computeKPIs:missingSignal', 'no KPIs for missing signals: %s', strjoin(missing, ', '))
end
if isfield(k, 'P_mean'), k.E_kWh = k.P_mean * T / 3600; end
end


function v = del(x, m, T)
% Rainflow DEL with Neq = 1 Hz * T (ranges, not amplitudes).
if exist('rainflow', 'file'), c = rainflow(x); else, c = countCycles(x); end
v = (sum(c(:, 1) .* c(:, 2).^m) / T)^(1/m);
end

function c = countCycles(x)
% Rainflow counting of ASTM E1049-85, 5.4.4. Rows of c: number of cycles (0.5 or 1), range
x = x([true; diff(x) ~= 0]);
if numel(x) < 2, c = zeros(0, 2); return, end
x = x([true; diff(sign(diff(x))) ~= 0; true]);   % reversals
c = zeros(numel(x), 2); nc = 0;
s = zeros(numel(x), 1); n = 0;   % reversals not yet counted
for i = 1:numel(x)
    n = n + 1; s(n) = x(i);
    while n >= 3 && abs(s(n) - s(n-1)) >= abs(s(n-1) - s(n-2))
        nc = nc + 1; c(nc, 2) = abs(s(n-1) - s(n-2));
        if n == 3   % contains the start: half a cycle
            c(nc, 1) = 0.5; s(1:2) = s(2:3); n = 2;
        else
            c(nc, 1) = 1; s(n-2) = s(n); n = n - 2;
        end
    end
end
c = [c(1:nc, :); 0.5*ones(n-1, 1) abs(diff(s(1:n)))];
end
