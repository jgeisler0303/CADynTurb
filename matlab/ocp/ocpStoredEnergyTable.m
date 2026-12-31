function T= ocpStoredEnergyTable(model, settings, wind, v_mean, grid, n_proc, work_dir)
% Table of the value of stored energy (lambda_E) over rotor speed, wind speed and mean wind speed, for
% ocpStoredEnergyLookup. Takes a few seconds per mean wind speed.
%
% model     model from genAcadosModel with the power coefficient table param.aero_cp (see aeroCoeff)
% settings  OcpSettings with GBRatio, Tgen_max, P_gen_max, omega_min and omega_rated
% wind      wind statistics after IEC 61400-1 (normal turbulence model) for the wind averaged over the rotor:
%             .Iref   turbulence intensity at 15 m/s, e.g. 0.16 for class A
%             .kappa  standard deviation of the rotor average relative to that at hub height; 0.602 in our simulations of
%                     the 5 MW turbine. It is smaller for larger rotors.
%             .L_u    length scale (m), 340.2 in the standard; correlation time = L_u/v_mean
%           standard deviation: kappa*Iref*(0.75*v_mean + 5.6 m/s)
% v_mean    mean wind speeds (m/s)
% grid      see ocpStoredEnergyValueTurb, additionally .omega_max (rad/s, end of the speed range), .pitch (pitch angles, rad)
%           and optionally .omega_allow (rad/s)
% n_proc    number of MATLAB processes (default 1: no additional one), work_dir: folder for their files (runParallelMatlab)
%
% T         .omega, .pitch, .v_mean, and for each mean wind speed .v{i}, .lamE{i}, .V{i}, .iter, .time (s), .converged;
%           .J, .wind, .grid: data the table was calculated with
if nargin == 2   % one mean wind speed in a process of runParallelMatlab: (cfg, item)
    T= one_wind(model, settings);
    return
end
if nargin < 6, n_proc= 1; end
prm= model.param;
tm= struct('J', ocpRotorInertia(model, settings.get('omega_rated')), 'GB', settings.get('GBRatio'), 'Tgen_max', settings.get('Tgen_max'), ...
    'P_max', settings.get('P_gen_max'), 'omega_min', settings.get('omega_min'), 'omega_max', grid.omega_max, 'pitch', grid.pitch);
if isfield(grid, 'omega_allow'), tm.omega_allow= grid.omega_allow; end
cfg= struct('tm', tm, 'param', struct('rho', prm.rho, 'Arot', prm.Arot, 'Rrot', prm.Rrot, 'aero_cp', prm.aero_cp), 'wind', wind, 'grid', grid);
[v, o]= sort(v_mean(:)', 'descend');   % high wind speeds take longest
if n_proc > 1
    R= runParallelMatlab('ocpStoredEnergyTable', cfg, v, n_proc, work_dir);
else
    R= arrayfun(@(vi) one_wind(cfg, vi), v, 'UniformOutput', false);
end
R(o)= R;
R= [R{:}];
T= struct('omega', R(1).omega, 'pitch', R(1).pitch, 'v_mean', v_mean(:)', 'v', {{R.v}}, 'lamE', {{R.lamE}}, 'V', {{R.V}}, ...
    'iter', [R.iter], 'time', [R.time], 'converged', [R.converged], 'J', tm.J, 'wind', wind, 'grid', grid);
end

function R= one_wind(cfg, v_mean)
tm= cfg.tm; prm= cfg.param; w= cfg.wind;
tm.Paero= @(om, pitch, v) prm.rho/2*prm.Arot*v.^3.*reshape(aeroCoeff(prm.aero_cp, reshape(om*prm.Rrot./v, [], 1), reshape(pitch*180/pi, [], 1)), size(om));
t0= tic;
D= ocpStoredEnergyValueTurb(tm, struct('v_mean', v_mean, 'sigma', w.kappa*w.Iref*(0.75*v_mean + 5.6), 'tau', w.L_u/v_mean), cfg.grid);
R= struct('omega', D.omega, 'pitch', D.pitch, 'v', D.v, 'lamE', D.lamE, 'V', D.V, 'iter', D.iter, 'converged', D.converged, 'time', toc(t0));
end
