function s= turbineLimits5MW(fst_file)
% Limits of the NREL 5 MW turbine as used by its OpenFAST controller (DISCON.F90 of OpenFAST v5.0.1), as OcpSettings.
% Gearbox ratio and generator efficiency are read from the ElastoDyn and ServoDyn files of fst_file.
%
% omega: rotor speed (rad/s); Tgen, P_gen: torque and mechanical power of the generator; pitch: positive to feather (rad)
fst= FAST2Matlab(fst_file);
fst_dir= fileparts(fst_file);
read= @(key) FAST2Matlab(fullfile(fst_dir, strrep(GetFASTPar(fst, key), '"', '')));
ed= read('EDFile');
GB= GetFASTPar(ed, 'GBRatio');
if GetFASTPar(ed, 'GBoxEff') ~= 100
    warning('turbineLimits5MW: the gearbox has losses, the power limits are those of the generator')
end
P_gen_max= 5296610;       % VS_RtPwr (W): 5 MW electrical / 0.944
omega_gen_rated= 122.9096; % PC_RefSpd (rad/s)

s= OcpSettings();
s= s.add('GBRatio', GB, '-', 'spec', 'ElastoDyn: GBRatio');
s= s.add('GenEff', GetFASTPar(read('ServoFile'), 'GenEff')/100, '-', 'spec', 'ServoDyn: GenEff');
s= s.add('omega_rated', omega_gen_rated/GB, 'rad/s', 'spec', 'DISCON.F90: PC_RefSpd/GBRatio');
s= s.add('omega_min', 70.16224/GB, 'rad/s', 'spec', 'DISCON.F90: VS_CtInSp/GBRatio');
s= s.add('P_gen_max', P_gen_max, 'W', 'spec', 'DISCON.F90: VS_RtPwr');
s= s.add('Tgen_max', 47402.91, 'Nm', 'spec', 'DISCON.F90: VS_MaxTq');
s= s.add('dTgen_max', 15000, 'Nm/s', 'spec', 'DISCON.F90: VS_MaxRat');
s= s.add('pitch_min', 0, 'rad', 'spec', 'DISCON.F90: PC_MinPit');
s= s.add('pitch_max', 1.570796, 'rad', 'spec', 'DISCON.F90: PC_MaxPit');
s= s.add('dpitch_max', 0.1396263, 'rad/s', 'spec', 'DISCON.F90: PC_MaxRat');
s= s.add('Tgen_rated', P_gen_max/omega_gen_rated, 'Nm', 'derived', 'P_gen_max/(GBRatio*omega_rated)');
end
