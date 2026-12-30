function k= computeMPCKPIs(ctrl_log, d, varargin)
% KPIs of the MPC in a simulation: solver and wind estimate.
%
% ctrl_log  log of simulateController with mpcController, or of the controller DLL (loadENMPCLog)
% d         tscollection of the simulation with the rotor average of the wind (RAWS)
% options   'TStart'  start of the evaluation of the wind estimate (s), default 30
%           'TMean'   the error of the wind estimate is averaged over this time (s), default 10: gusts within the rotor area
%                     do not count
%
% k.n_failed           solutions that failed, without those that only reached the iteration limit
% k.max_iter_share     share of solutions at the iteration limit; 1 is normal with one iteration per step
% k.time_median_ms, k.time_max_ms   time to solve
% k.wind_err_rms, k.wind_err_max    error of the estimated wind speed (m/s)
% k.wind_lost          true if the error exceeds 5 m/s or the estimate is not a number
o= inputParser; o.addParameter('TStart', 30); o.addParameter('TMean', 10); o.parse(varargin{:}); o= o.Results;
k.n_failed= sum(ctrl_log.status ~= 0 & ~ctrl_log.max_iter_reached);
k.max_iter_share= mean(ctrl_log.max_iter_reached);
k.time_median_ms= 1e3*median(ctrl_log.time);
k.time_max_ms= 1e3*max(ctrl_log.time);
t= ctrl_log.t(:);
if numel(t) < 2 || t(end) < o.TStart, error('computeMPCKPIs: the log ends before TStart = %g s', o.TStart), end
n= round(o.TMean/(t(2) - t(1)));
e= movmean(ctrl_log.vwind(:) - interp1(d.Time, d.RAWS.Data, t), n);
e= e(t >= o.TStart);
k.wind_err_rms= sqrt(mean(e.^2));
k.wind_err_max= max(abs(e));
k.wind_lost= ~all(isfinite(ctrl_log.vwind)) || k.wind_err_max > 5;
end
