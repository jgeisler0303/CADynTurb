% Unit tests for computeMPCKPIs and loadENMPCLog, run with runtests('matlab/tests/test_computeMPCKPIs.m')
t= 0:0.1:59.9; n= numel(t);
d= add_timeseries(tscollection((0:0.01:60)'), 'RAWS', 'm/s', 10 + 0*(0:0.01:60)');
L= struct('t', t, 'status', zeros(1, n), 'max_iter_reached', false(1, n), 'time', 1e-3*ones(1, n), 'vwind', 10.5*ones(1, n));

%% solver: failures and iteration limit are counted separately
L.status([5 6 7])= [2 4 2]; L.max_iter_reached([5 7])= true; L.time(8)= 9e-3;
k= computeMPCKPIs(L, d);
assert(k.n_failed == 1 && abs(k.max_iter_share - 2/n) < 1e-12 && abs(k.time_median_ms - 1) < 1e-9 && abs(k.time_max_ms - 9) < 1e-9)

%% error of the wind estimate, averaged; the start does not count
k= computeMPCKPIs(L, d);
assert(abs(k.wind_err_rms - 0.5) < 1e-9 && abs(k.wind_err_max - 0.5) < 1e-9 && ~k.wind_lost)
L1= L; L1.vwind(t < 20)= 30; L1.vwind(t >= 20)= 10 + 3*(-1).^(1:nnz(t >= 20));   % fast changes average out
k= computeMPCKPIs(L1, d);
assert(k.wind_err_max < 0.5 && ~k.wind_lost)

%% wind lost
L1= L; L1.vwind(t > 40)= 16; k= computeMPCKPIs(L1, d); assert(k.wind_lost)
L1= L; L1.vwind(2)= NaN; k= computeMPCKPIs(L1, d); assert(k.wind_lost)

%% log of the DLL: values and matrices
f= [tempname '_x']; clean= onCleanup(@() delete([f '*']));
writelines(["t,status,time,x0_0,x0_1,cmd_0" "0,0,1e-3,1,2,3" "0.1,2,2e-3,4,5,6"], [f '.mpc.csv'])
writelines(["k,t" "0,0" "1,0.01" "2,0.02"], [f '.calls.csv'])
[g, calls]= loadENMPCLog(f);
assert(isequal(g.t, [0 0.1]) && isequal(g.status, [0 2]) && isequal(g.x0, [1 4; 2 5]) && isequal(g.cmd, [3 6]) && isequal(calls.t, [0 0.01 0.02]))

%% incomplete, empty and missing log
f= [tempname '_x']; clean= onCleanup(@() delete([f '*']));
fid= fopen([f '.mpc.csv'], 'w'); fprintf(fid, 't,status\n0,0\n0.1,0\n0.2'); fclose(fid);
lastwarn(''); g= loadENMPCLog(f); [~, id]= lastwarn;
assert(isequal(g.t, [0 0.1]) && strcmp(id, 'loadENMPCLog:incomplete'))
fid= fopen([f '.mpc.csv'], 'w'); fprintf(fid, 't,status\n'); fclose(fid);
ids= {};
for h= {@() loadENMPCLog(f), @() loadENMPCLog('nothing')}, try, h{1}(); catch e, ids{end+1}= e.identifier; end, end %#ok<SAGROW>
assert(isequal(ids, {'loadENMPCLog:empty', 'loadENMPCLog:noFile'}))
