function T= T1_enmpc_energy_table(g, s, n_proc)
% Value of the energy stored in the rotor (lambda_E) for the T1_enmpc controller, for ocpStoredEnergyLookup, mpcController and
% collectENMPCParams. Read from T1_enmpc_energy_table.mat; an error if it was made for another turbine or other limits.
%
% g, s     model and settings from T1_enmpc_ocp
% n_proc   optional: calculate the table again with this number of MATLAB processes and store it (1 process: about 1 minute)
file= fullfile(fileparts(mfilename('fullpath')), 'T1_enmpc_energy_table.mat');
prm= g.param;
made_for= struct('J', ocpRotorInertia(g, s.get('omega_rated')), 'rho', prm.rho, 'Rrot', prm.Rrot, 'cp', prm.aero_cp.value, ...
    'lambda', prm.aero_cp.lambda, 'pitch_deg', prm.aero_cp.pitch_deg);
for n= {'GBRatio', 'Tgen_max', 'P_gen_max', 'omega_min', 'omega_rated'}, made_for.(n{1})= s.get(n{1}); end

if nargin > 2
    wind= struct('Iref', 0.16, 'kappa', 0.602, 'L_u', 340.2);   % turbulence class A, see ocpStoredEnergyTable
    grid= struct('n_omega', 101, 'n_v', 41, 'n_sd', 4, 'n_T', 41, 'dt', 0.5, 'T_disc', 600, 'tol', 100, 'max_iter', 8000, 'n_eval', 200, ...
        'pitch', [0:0.5:4 5:1:12 14:2:30]*pi/180, 'omega_max', 1.2*s.get('omega_rated'));
    % speeds above 1247 rpm at the generator, the highest ones with the standard controller, have a cost
    grid.omega_allow= 1247*pi/30/s.get('GBRatio'); grid.os_ref= 0.01; grid.mu= 1;
    T= ocpStoredEnergyTable(g, s, wind, 5:22, grid, n_proc, tempname);
    if ~all(T.converged), error('T1_enmpc_energy_table: not converged'), end
    T= rmfield(T, {'V', 'time'});
    T.lamE= cellfun(@single, T.lamE, 'UniformOutput', false);   % smaller file
    T.made_for= made_for;
    save(file, '-struct', 'T')
end

T= load(file);
for f= fieldnames(made_for)'
    a= T.made_for.(f{1}); b= made_for.(f{1});
    if ~isequal(size(a), size(b)) || max(abs(a(:) - b(:))) > 1e-4*max(abs(a(:)))
        error('T1_enmpc_energy_table: the table was made for another %s. Calculate it again with T1_enmpc_energy_table(g, s, 1)', f{1})
    end
end
T.lamE= cellfun(@double, T.lamE, 'UniformOutput', false);
end
