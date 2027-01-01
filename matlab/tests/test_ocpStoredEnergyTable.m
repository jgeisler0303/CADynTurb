% Unit tests for ocpStoredEnergyValueTurb, ocpStoredEnergyTable and ocpStoredEnergyLookup,
% run with runtests('matlab/tests/test_ocpStoredEnergyTable.m')
[g, s, code_dir]= ocpTestTurbine();
clean= onCleanup(@() rmdir(code_dir, 's'));
wind= struct('kappa', 0.6, 'Iref', 0.16, 'L_u', 340.2);
grid= struct('n_omega', 31, 'n_v', 11, 'n_sd', 3, 'n_T', 15, 'dt', 1, 'T_disc', 300, 'tol', 1000, 'max_iter', 3000, 'n_eval', 50, ...
    'pitch', [0 2 5 10 15 20 25]*pi/180, 'omega_max', 1.4);

%% two processes give the same table as one, in the order of the mean wind speeds
n_threads= maxNumCompThreads(1);   % as in the other processes, the number of threads changes the rounding
T1= ocpStoredEnergyTable(g, s, wind, [6 18], grid);
maxNumCompThreads(n_threads);
T2= ocpStoredEnergyTable(g, s, wind, [6 18], grid, 2, code_dir);
assert(isequal(T1.lamE, T2.lamE) && isequal(T2.v_mean, [6 18]) && mean(T2.v{1}) < 7 && mean(T2.v{2}) > 17)
assert(all(T1.converged) && abs(T1.J/4.4e7 - 1) < 1e-9)

% stored energy is valuable in low and nearly worthless in high wind
[~, i]= min(abs(T1.omega - 0.95));
assert(T1.lamE{1}(i, 6) > 0.7 && T1.lamE{2}(end-3, 6) < 0.3)

% lookup: value at a grid point, between two mean wind speeds, outside, limited to 0 ... 1
assert(abs(ocpStoredEnergyLookup(T1, T1.omega(5), T1.v{1}(4), 6, false) - T1.lamE{1}(5, 4)) < 1e-10)
a= ocpStoredEnergyLookup(T1, 1, 9, 6, false); b= ocpStoredEnergyLookup(T1, 1, 9, 18, false);
assert(abs(ocpStoredEnergyLookup(T1, 1, 9, 12, false) - (a + b)/2) < 1e-10)
assert(ocpStoredEnergyLookup(T1, 1, 9, 3, false) == a)
l= ocpStoredEnergyLookup(T1, linspace(0.5, 1.6, 20), 6, 6);
assert(numel(l) == 20 && all(l >= 0 & l <= 1))

%% table with one mean wind speed
T= ocpStoredEnergyTable(g, s, wind, 8, grid);
assert(ocpStoredEnergyLookup(T, T.omega(5), 8, 20, false) == ocpStoredEnergyLookup(T, T.omega(5), 8, 8, false))

%% a cost for overspeed makes stored energy negative near the limit
gr= grid; gr.omega_allow= 1.27; gr.mu= 1; gr.os_ref= 0.01;
T= ocpStoredEnergyTable(g, s, wind, 18, gr);
assert(T.lamE{1}(end-1, 6) < 0)

%% warning if not converged
gr= grid; gr.max_iter= 2; gr.n_eval= 0;
lastwarn('')
T= ocpStoredEnergyTable(g, s, wind, 8, gr);
[~, id]= lastwarn;
assert(~T.converged && strcmp(id, 'ocpStoredEnergyValueTurb:notConverged'))
