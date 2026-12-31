function param= T1_enmpc_aero(param, fst_file, out_dir)
% Adds the power and thrust coefficients of the rotor to the parameters of the T1_enmpc model (param.aero_cp, param.aero_ct, see
% aeroCoeff). They are calculated with AeroDyn including its unsteady airfoil model in the steady state, as the rotor in
% OpenFAST has them on average. This takes about 10 minutes; the result is stored in out_dir/aero.mat and
% calculated again if the grid or the aerodynamic data of the turbine (see loadAeroData) have changed.
file= fullfile(out_dir, 'aero.mat');
new= struct('lambda', 1:0.5:13, 'pitch_deg', 0:0.5:45, 'turbine', rmfield(loadAeroData(fst_file), 'AeroFile'));
if ~is_current(file, new)
    fprintf('T1_enmpc_aero: calculating the aerodynamic coefficients (~10 minutes)\n')
    Q= dynInflowQS(fst_file, new.lambda, new.pitch_deg, true);
    new.cp= (Q.cq.*Q.LAM(:))'; new.ct= Q.ct';
    save(file, '-struct', 'new')
end
T= load(file);
% continued to 1.5 deg below fine pitch, so that the spline is smooth at the lower pitch limit
table= @(c) aeroExtendPitch(struct('type', 'bspline', 'lambda', T.lambda, 'pitch_deg', T.pitch_deg, 'value', c), 3);
param.aero_cp= table(T.cp);
param.aero_ct= table(T.ct);
end

function ok= is_current(file, new)
ok= false;
if ~isfile(file), return, end
old= load(file);
ok= all(isfield(old, [fieldnames(new)' {'cp', 'ct'}])) && all(cellfun(@(n) isequaln(old.(n), new.(n)), fieldnames(new)));
end
