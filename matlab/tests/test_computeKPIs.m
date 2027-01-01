% Unit tests for computeKPIs; run with runtests('matlab/tests/test_computeKPIs.m').

A = 3; f = 0.5; m = 4; dt = 0.01;
t = (0:dt:630)';
w = warning('off', 'computeKPIs:missingSignal'); c_w = onCleanup(@() warning(w));   % most cases have one signal only

%% DEL of a pure sine equals 2*A*f^(1/m)
d = tscollection(t);
ts = timeseries(A*sin(2*pi*f*t), t, 'Name', 'TwrBsMyt');
d = d.addts(ts);
k = computeKPIs(d, 'TStart', 30);
expected = 2*A*f^(1/m);
assert(abs(k.TwrBsFA_del/expected - 1) < 1e-3, 'sine DEL %g, expected %g', k.TwrBsFA_del, expected)
assert(abs(k.TwrBsFA_absmax - A) < 1e-3)

%% DEL of the example in ASTM E1049-85 (ranges 3, 4, 6, 8, 9 with 0.5, 1.5, 0.5, 1, 0.5 cycles)
d = tscollection((0:8)');
d = d.addts(timeseries([-2 1 -3 5 -1 3 -4 4 -2]', (0:8)', 'Name', 'TwrBsMyt'));
c = kpiDefaults(); c = c(c.name == "TwrBsFA", :);
for m = [1 3]
    c.m = m; k = computeKPIs(d, 'TStart', 0, 'Channels', c);
    assert(abs(k.TwrBsFA_del - (sum([0.5 1.5 0.5 1 0.5].*[3 4 6 8 9].^m)/8)^(1/m)) < 1e-9)
end

%% Multi-blade channels are averaged over blades
d = tscollection(t);
for b = 1:3
    d = d.addts(timeseries(b*A*sin(2*pi*f*t), t, 'Name', sprintf('RootMyb%d', b)));
end
k = computeKPIs(d, 'TStart', 30);
expected = mean([1 2 3])*2*A*f^(1/10);
assert(abs(k.Flap_del/expected - 1) < 1e-3)
assert(abs(k.Flap_absmax - 3*A) < 1e-3)

%% Transient before TStart is ignored
d = tscollection(t);
ts = timeseries(sin(2*pi*f*t) + 100*(t < 30), t, 'Name', 'GenPwr');
d = d.addts(ts);
k = computeKPIs(d, 'TStart', 30);
assert(abs(k.P_mean) < 1e-2)
assert(abs(k.E_kWh - k.P_mean*600/3600) < 1e-9)

%% Missing signals: the KPI is left out and named in a warning
d = tscollection(t);
d = d.addts(timeseries(1 + 0*t, t, 'Name', 'GenPwr'));
c = kpiDefaults(); c = c(ismember(c.name, ["P" "Flap"]), :);
lastwarn('')
k = computeKPIs(d, 'Channels', c);
[msg, id] = lastwarn;
assert(strcmp(id, 'computeKPIs:missingSignal') && contains(msg, 'Flap (RootMyb#)') && ~contains(msg, 'GenPwr'), '%s', msg)
assert(isfield(k, 'P_mean') && ~isfield(k, 'Flap_del'))
