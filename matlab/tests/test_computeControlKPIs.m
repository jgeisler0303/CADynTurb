% Unit tests for computeControlKPIs; run with runtests('matlab/tests/test_computeControlKPIs.m').
% Pitch 0 -> 1 -> 0 -> 1 deg in 1 s ramps (dt 0.01 s), a 0.02 deg dither below the dead band on top of
% the first plateau, root moment 2 kNm constant: travel 3 deg + dither, 2 reversals, LRD = 2 x travel.
dt = 0.01;
seg = @(a, b) linspace(a, b, 101);
th = [seg(0, 1) 1 + 0.02*mod(0:20, 2) seg(1, 0) seg(0, 1)];
th = th(:);
t = (0:numel(th)-1)'*dt;
n = numel(t);
d = tscollection(t);
d = d.addts(timeseries(th, t, 'Name', 'BlPitch'));
d = d.addts(timeseries(th, t, 'Name', 'BlPitch1'));
d = d.addts(timeseries(2*ones(n, 1), t, 'Name', 'RootMyb1'));
d = d.addts(timeseries(1000*ones(n, 1), t, 'Name', 'GenPwr'));
d = d.addts(timeseries(1000*ones(n, 1), t, 'Name', 'GenSpeed'));
d = d.addts(timeseries(40*ones(n, 1), t, 'Name', 'GenTq'));
d = d.addts(timeseries(11*ones(n, 1), t, 'Name', 'RAWS'));
k = computeControlKPIs(d, 'TStart', 0, 'GB', 97, 'dTgen_max', 15000, 'dpitch_max_deg', 1);
travel = sum(abs(diff(th)));

%% Reversals ignore the dither below the dead band
assert(k.Pitch_reversals == 2, 'reversals %d', k.Pitch_reversals)

%% LRD proxy is the root-moment weighted travel
assert(abs(k.Pitch_LRD - 2*travel) < 1e-12, 'LRD %g', k.Pitch_LRD)
assert(abs(k.Pitch_travel - travel) < 1e-12)

%% Share of time at the pitch rate limit: the three ramps of 100 steps run at the limit, the faster dither counts too
assert(abs(k.Pitch_ratelim_share - sum(abs(diff(th))/dt >= 0.99)/(n - 1)) < 1e-12)
assert(k.Pitch_ratelim_share*(n - 1) >= 300 && k.GenTq_ratelim_share == 0)

%% Without measured pitch angle the commanded one is used
c = d.removets('BlPitch').addts(timeseries(2*th, t, 'Name', 'BlPitchC'));
k2 = computeControlKPIs(c, 'TStart', 0, 'GB', 97, 'dTgen_max', 15000, 'dpitch_max_deg', 1);
assert(abs(k2.Pitch_travel - 2*travel) < 1e-12)

%% Energy, power ramp and generator speed from the rotor speed
P = 1000 + 50*t;                                           % kW, 50 kW/s
e = tscollection(t);
for s = {{'GenPwr', P}, {'LSSTipVxa', 12 + 0*t}, {'GenTq', 40 + 10*t}, {'BlPitch', 0*t}, {'RAWS', 11 + 0*t}}
    e = e.addts(timeseries(s{1}{2}, t, 'Name', s{1}{1}));
end
q = computeControlKPIs(e, 'TStart', 1, 'GB', 97, 'omega_allow', 1000, 'dTgen_max', 10000, 'dpitch_max_deg', 8);
i = t >= 1; T = t(end) - t(find(i, 1));
assert(abs(q.E_kWh - mean(P(i))*T/3600) < 1e-9 && abs(q.T_eval - T) < 1e-9)
assert(abs(q.ramp1_p99 - 50) < 1e-6, 'ramp %g', q.ramp1_p99)
assert(abs(q.GenSpd_mean - 97*12) < 1e-9 && abs(q.t_above_allow - sum(i)*dt) < 1e-9)
assert(q.GenTq_ratelim_share == 1 && isnan(q.Pitch_LRD))
