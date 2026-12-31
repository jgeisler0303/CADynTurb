function k= computeControlKPIs(d, opts)
% KPIs of the control behaviour of one simulation (tscollection with OpenFAST channel names, e.g. from loadData):
% energy and power, power ramps, generator speed, pitch and torque activity. Loads: see computeKPIs.
%
% opts.TStart       start of the evaluation (s)
% opts.GB           gearbox ratio: GenSpeed = GB*LSSTipVxa if the run has no GenSpeed channel
% opts.omega_allow  generator-speed allowance (rpm) for the time above it, NaN to skip
% opts.dTgen_max    torque rate limit (Nm/s)
% opts.dpitch_max_deg  pitch rate limit (deg/s)
% opts.rate_tol     relative tolerance for "at the rate limit"
%
% Energy and power are electrical (GenPwr). Speed statistics are of the generator speed.
% Travels are sum |increment| of the samples; ramps are |P(t+tau) - P(t)| over all t (99 % quantile).
% Pitch_reversals counts direction changes above 0.05 deg. Pitch_LRD is the pitch travel weighted by the blade root
% flap moment, a proxy for the wear of the pitch bearing; NaN without the channels BlPitch1 and RootMyb1.
% Needs the Statistics and Machine Learning Toolbox (prctile).
arguments
    d tscollection
    opts.TStart (1,1) double = 30
    opts.GB (1,1) double
    opts.omega_allow (1,1) double = NaN
    opts.dTgen_max (1,1) double
    opts.dpitch_max_deg (1,1) double
    opts.rate_tol (1,1) double = 1e-2
end

t= d.Time;
idx= t >= opts.TStart;
dt= t(2) - t(1);
T= t(find(idx, 1, 'last')) - t(find(idx, 1));
names= d.gettimeseriesnames;
get= @(n) d.get(n).Data(idx, 1);

P= get('GenPwr');
if ismember('GenSpeed', names)
    om= get('GenSpeed');
else
    om= opts.GB*get('LSSTipVxa');
end
if ismember('BlPitch', names), th= get('BlPitch'); else, th= get('BlPitchC'); end   % the simple models have no measured angle
Tg= get('GenTq');

k.T_eval= T;
k.E_kWh= mean(P)*T/3600;
k.P_mean= mean(P);
k.P_std= std(P);
dP= diff(P)/dt;
k.dPdt_std= std(dP);
for tau= [1 10]
    n= round(tau/dt);
    k.(sprintf('ramp%d_p99', tau))= prctile(abs(P(1+n:end) - P(1:end-n)), 99);
end
k.GenSpd_mean= mean(om);
k.GenSpd_std= std(om);
k.GenSpd_max= max(om);
k.GenSpd_p99= prctile(om, 99);
k.GenSpd_p999= prctile(om, 99.9);
if ~isnan(opts.omega_allow)
    k.t_above_allow= sum(om > opts.omega_allow)*dt;
end
k.Pitch_mean= mean(th);
k.Pitch_std= std(th);
k.Pitch_travel= sum(abs(diff(th)));
k.Pitch_reversals= reversals(th, 0.05);
if all(ismember({'BlPitch1', 'RootMyb1'}, names))
    th1= get('BlPitch1'); M= get('RootMyb1');
    k.Pitch_LRD= sum(abs(diff(th1)).*abs(M(2:end)));
else
    k.Pitch_LRD= NaN;
end
k.GenTq_mean= mean(Tg);
k.GenTq_std= std(Tg);
k.GenTq_travel= sum(abs(diff(Tg)));
k.Pitch_ratelim_share= mean(abs(diff(th))/dt >= (1 - opts.rate_tol)*opts.dpitch_max_deg);
k.GenTq_ratelim_share= mean(abs(diff(Tg))*1e3/dt >= (1 - opts.rate_tol)*opts.dTgen_max);
v= get('RAWS');
k.RAWS_mean= mean(v);
k.RAWS_ti= std(v)/mean(v);
end

function n= reversals(x, db)
% direction changes of x by more than the dead band db (turning points of a hysteresis filter)
n= 0; dir= 0; lo= x(1); hi= x(1); ext= x(1);
for i= 2:numel(x)
    v= x(i);
    if dir == 0
        lo= min(lo, v); hi= max(hi, v);
        if v - lo > db, dir= 1; ext= v; elseif hi - v > db, dir= -1; ext= v; end
    elseif dir == 1
        if v > ext, ext= v; elseif ext - v > db, n= n + 1; dir= -1; ext= v; end
    else
        if v < ext, ext= v; elseif v - ext > db, n= n + 1; dir= 1; ext= v; end
    end
end
end
