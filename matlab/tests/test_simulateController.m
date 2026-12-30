% Unit test for simulateController (run_simulation with a controller) and the channels GenSpeed and GenPwr, with the model
% T1 generated in a temporary folder. Run with runtests('matlab/tests/test_simulateController.m'). Needs Maxima and a C++ compiler.
repo= fileparts(fileparts(fileparts(mfilename('fullpath'))));
d= tempname; mkdir(d)
old_dir= pwd;
cleaner= onCleanup(@() cellfun(@feval, {@() cd(old_dir), @() clear('T1_mex', 'T1_RK1_mex'), @() rmdir(d, 's')}));
[param, ~, tw_sid, bd_sid]= FAST2CADynTurb(fullfile(repo, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst'), {[1 -2]}, 1);
param.GenEff= 0.944;
genCode(fullfile(repo, 'model', 'T1', 'T1.mac'), d, {'_direct.hpp', '_ode1.hpp', '_param.hpp', 'model_indices.m', 'model_indices_ode1.m', 'model_parameters.m'}, param, tw_sid, bd_sid, [0 1])
cd(d)
src= fullfile(repo, '..', 'CADyn', 'src');
makeCADynMex('T1', '.', fullfile(src, 'CADyn_mex.cpp'), 'T1_mex', fullfile(repo, 'simulator'))
makeCADynMex('T1', '.', fullfile(src, 'CADyn_RK1condensed_mex.cpp'), 'T1_RK1_mex', fullfile(repo, 'simulator'))

% ten seconds with changing wind, torque and pitch
t= (0:0.01:10)';
d_in= tscollection(t);
d_in= add_timeseries(d_in, 'RAWS', 'm/s', 13 + sin(t));
d_in= add_timeseries(d_in, 'GenTq', 'kNm', 40 + sin(2*t));
d_in= add_timeseries(d_in, 'BlPitchC', 'deg', 6 + cos(t));
d_in= add_timeseries(d_in, 'LSSTipVxa', 'rpm', 12 + 0*t);
d_in= add_timeseries(d_in, 'LSSTipPxa', 'deg', mod(72*t, 360));
d_in= add_timeseries(d_in, 'Q_TFA1', 'm', 0.2 + 0*t);
d_in= add_timeseries(d_in, 'QD_TFA1', 'm/s', 0*t);

next= @(k) struct('Tgen', d_in.GenTq.Data(k+1)*1000, 'pitch', d_in.BlPitchC.Data(k+1)/180*pi);
replay= struct('dt', 0.01, 'init', @(meas) 1, 'step', @(k, meas) deal(next(k), k+1, struct('meas', meas, 'k', k)));

%% A controller that repeats the recorded inputs gives exactly the replay without controller
for m= {'T1', 'T1_RK1'}
    ref= run_simulation(m{1}, d_in, param);
    [out, lg]= simulateController(m{1}, replay, d_in, param);
    names= gettimeseriesnames(ref);
    assert(isequal(sort(names), sort(gettimeseriesnames(out))) && std(ref.LSSTipVxa.Data) > 0, '%s: channels', m{1})
    for n= names, assert(isequaln(ref.(n{1}).Data, out.(n{1}).Data), '%s: %s differs', m{1}, n{1}), end

    % the controller gets the state at the start of the step and the inputs of the step before
    assert(isequal(lg.k, 1:numel(t)-1) && isequal(lg.t, t(1:end-1)'), '%s: log', m{1})
    meas= [lg.meas{:}];
    near= @(a, b, tol, what) assert(max(abs(a(:) - b(:))) < tol*max(1, max(abs(b))), '%s: meas.%s', m{1}, what);
    near([meas.vwind], d_in.RAWS.Data(1:end-1), 1e-9, 'vwind')
    near([meas(1:2).tow_fa_acc], [1 1]*meas(1).tow_fa_acc, 0.2, 'tow_fa_acc')
    near([meas.gen_speed]*30/pi, out.GenSpeed.Data(1:end-1), 1e-9, 'gen_speed')
    near([meas.rot_speed]*30/pi, out.LSSTipVxa.Data(1:end-1), 1e-9, 'rot_speed')
    near([meas.tow_fa], out.Q_TFA1.Data(1:end-1), 1e-9, 'tow_fa')
    near([meas.pitch]*180/pi, out.BlPitchC.Data(1:end-1), 1e-9, 'pitch')
    near([meas.Tgen]/1000, out.GenTq.Data(1:end-1), 1e-9, 'Tgen')
end

%% GenSpeed and GenPwr
out= run_simulation('T1', d_in, param);
assert(max(abs(out.GenSpeed.Data - param.GBRatio*out.LSSTipVxa.Data)) < 1e-9, 'GenSpeed')
P= out.GenTq.Data.*out.GenSpeed.Data*pi/30*0.944;
assert(max(abs(out.GenPwr.Data - P)) < 1e-9 && mean(P) > 4000 && mean(P) < 6000, 'GenPwr: %g kW', mean(P))
out= run_simulation('T1', d_in, rmfield(param, 'GenEff'));
assert(~ismember('GenPwr', gettimeseriesnames(out)), 'GenPwr without efficiency')

%% The commands act on the model; log entries only in some steps, numbers as vectors, the rest as cells
c= struct('dt', 0.01, 'init', @(meas) 0, 'step', @every_tenth);
[out, lg]= simulateController('T1', c, d_in, param);
assert(all(abs(out.BlPitchC.Data(2:end) - 10) < 1e-9) && all(abs(out.GenTq.Data(2:end) - 35) < 1e-9), 'commands not applied')
assert(max(abs(lg.t - (0:0.1:9.9))) < 1e-9 && isequal(size(lg.iter), [1 100]) && isnan(lg.extra(1)) && lg.extra(2) == 1, 'log entries')
assert(iscell(lg.traj) && isequal(size(lg.traj{5}), [2 3]), 'trajectories')

%% The 5 MW baseline controller keeps the rotor at rated speed in constant wind
tw= (0:0.01:60)'; d_w= tscollection(tw);
for c= {{'RAWS', 'm/s', 15}, {'GenTq', 'kNm', 40}, {'BlPitchC', 'deg', 9}, {'LSSTipVxa', 'rpm', 12}, {'LSSTipPxa', 'deg', 0}, {'Q_TFA1', 'm', 0.2}, {'QD_TFA1', 'm/s', 0}}
    d_w= add_timeseries(d_w, c{1}{1}, c{1}{2}, c{1}{3} + 0*tw);
end
out= simulateController('T1', disconController(fullfile(repo, '5MW_Baseline', 'DISCON.dll'), 0.01), d_w, param);
assert(abs(out.LSSTipVxa.Data(end) - 12.1) < 0.05 && abs(out.GenPwr.Data(end) - 5000) < 50 && out.BlPitchC.Data(end) > 8, 'end: %g rpm, %g kW, %g deg', ...
    out.LSSTipVxa.Data(end), out.GenPwr.Data(end), out.BlPitchC.Data(end))

%% Wrong time step, unsuitable option and close after an error
c= replay; c.dt= 0.1;
assert(strcmp(err_id(@() simulateController('T1', c, d_in, param)), 'run_simulation:controllerStep'), 'wrong time step accepted')
closed= java.util.concurrent.atomic.AtomicInteger(0);
c= replay; c.step= @broken; c.close= @() closed.incrementAndGet();
assert(strcmp(err_id(@() simulateController('T1', c, d_in, param)), 'test:broken') && closed.get() == 1, 'close not called after an error')
c.step= replay.step;
simulateController('T1', c, d_in, param);
assert(closed.get() == 2, 'close not called at the end')

function [cmd, k, info]= every_tenth(k, ~)
cmd= struct('Tgen', 35e3, 'pitch', 10/180*pi);
info= [];
if mod(k, 10) == 0
    info= struct('iter', k, 'traj', zeros(2, 3));
    if k > 0, info.extra= 1; end
end
k= k + 1;
end

function [cmd, k, info]= broken(k, ~) %#ok<STOUT>
error('test:broken', 'broken')
end

function id= err_id(f)
id= '';
try, f(); catch e, id= e.identifier; end
end
