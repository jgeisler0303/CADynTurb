function E= T1_enmpc_envelope(sim_files)
% Extreme but realistic states of the 5 MW turbine at wind speeds from 4 to 22 m/s, as initial states to test the OCP
% (ocpStateEnvelope). Read from T1_enmpc_envelope.csv.
%
% sim_files  optional: calculate the states again from these OpenFAST simulations (.fst) and store them. The stored ones are
%            from 19 simulations of 10 minutes in turbulent wind (4 to 22 m/s) with the standard controller DISCON.
%
% E          table, one row per state: v (m/s), state (the one that is extreme), side ('low' or 'high'), and the states of
%            the OCP: tow_fa (m), tow_fa_d (m/s), phi_rot_d (rad/s), Tgen (Nm), theta (rad, negative towards feather)
file= fullfile(fileparts(mfilename('fullpath')), 'T1_enmpc_envelope.csv');
if nargin > 0
    names= {'tow_fa', 'tow_fa_d', 'phi_rot_d', 'Tgen', 'theta'};
    x= []; v= [];
    for i= 1:numel(sim_files)
        [~, d]= evalc('loadData(sim_files{i})');
        k= d.Time >= 30;   % without the start of the simulation
        xi= [d.Q_TFA1.Data(:) d.QD_TFA1.Data(:) d.LSSTipVxa.Data(:)*pi/30 d.GenTq.Data(:)*1000 -d.BlPitchC.Data(:)*pi/180]';
        x= [x xi(:, k)]; v= [v d.RAWS.Data(k)']; %#ok<AGROW>
    end
    S= ocpStateEnvelope(x, names, v, names, 4:22);
    writetable([table([S.v]', {S.state}', {S.side}', 'VariableNames', {'v', 'state', 'side'}) array2table([S.x]', 'VariableNames', names)], file)
end
E= readtable(file, 'TextType', 'char');
end
