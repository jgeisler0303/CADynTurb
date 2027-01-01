function D= T1_enmpc_dll(s, fst_file, out_dir, sim_files, opts)
% Builds the complete T1_enmpc controller as DLL for OpenFAST: MPC, Kalman filter, compilation. Linux only.
%
% s, fst_file, out_dir   see T1_enmpc_ocp
% sim_files              simulations for the settings of the Kalman filter, one per mean wind speed, see T1_enmpc_ekf
% opts                   optional, see compileENMPC_DISCON
%
% D.build, D.scaled_ocp, D.ekf   for the parameter file, one per wind speed i:
%     P= collectENMPCParams(D.build, D.scaled_ocp, D.ekf(i), settings); writeModelParams(P, folder, fieldnames(P), 'enmpc.txt')
% D.start_omega, D.start_Tgen    start torque as a function of the rotor speed, for the settings (mpcStartTorque)
% D.g, D.s                       model, settings with all calculated numbers
if nargin < 5, opts= struct(); end
[~, D.scaled_ocp, def, D.g, D.s]= T1_enmpc_ocp(s, fst_file, out_dir);
D.ekf= T1_enmpc_ekf(D.g, D.s, out_dir, sim_files);
[D.start_omega, D.start_Tgen]= mpcStartTorque(D.g, D.s);
D.build= compileENMPC_DISCON(fullfile(out_dir, 'dll'), def.code_dir, def.name, D.ekf(1).dir, D.ekf(1).name, opts);
end
