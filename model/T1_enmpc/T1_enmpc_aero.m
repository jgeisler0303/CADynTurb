function param= T1_enmpc_aero(param, fst_file, out_dir)
% Adds the power and thrust coefficients of the rotor to the parameters of the T1_enmpc model (param.aero_cp, param.aero_ct, see
% aeroCoeff). They are calculated with AeroDyn including its unsteady airfoil model in the steady state, as the rotor in
% OpenFAST has them on average. This takes about 10 minutes once; the result is stored in out_dir/aero.mat.
file= fullfile(out_dir, 'aero.mat');
if ~isfile(file)
    fprintf('T1_enmpc_aero: calculating the aerodynamic coefficients (~10 minutes)\n')
    Q= dynInflowQS(fst_file, 1:0.5:13, 0:0.5:45, true);
    lambda= Q.LAM; pitch_deg= Q.TH; cp= (Q.cq.*Q.LAM(:))'; ct= Q.ct'; %#ok<NASGU>
    save(file, 'lambda', 'pitch_deg', 'cp', 'ct')
end
T= load(file);
% continued to 1.5 deg below fine pitch, so that the spline is smooth at the lower pitch limit
table= @(c) aeroExtendPitch(struct('type', 'bspline', 'lambda', T.lambda, 'pitch_deg', T.pitch_deg, 'value', c), 3);
param.aero_cp= table(T.cp);
param.aero_ct= table(T.ct);
end
