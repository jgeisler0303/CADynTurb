% Unit test for the tower base moment in convertFAST_CADyn with hand-written model indices; GenSpeed and GenPwr are tested
% in test_simulateController. Run with runtests('matlab/tests/test_convertFAST_CADyn.m').
d= tempname; mkdir(d)
writelines(["nq= 1; nx= 2; nu= 1; ny= 1;" "phi_rot_idx= 1; phi_rot_d_idx= 2; in_Tgen_idx= 1; out_tow_bot_fa_mom_idx= 1;" "dof_names= {'phi_rot'};"], fullfile(d, 'indices_tow_bot.m'))
addpath(d)
cleaner= onCleanup(@() cellfun(@feval, {@() rmpath(d), @() rmdir(d, 's')}));

%% Tower base moment in both directions (model Nm, OpenFAST kNm)
t= (0:0.1:1)'; M= 5e7 + 1e6*t';
out= convertFAST_CADyn(t, 0*t', 1 + 0*t', 0*t', 4e4 + 0*t', M, struct('GBRatio', 97), 'indices_tow_bot');
assert(max(abs(out.TwrBsMyt.Data - M'/1000)) < 1e-9 && strcmp(out.TwrBsMyt.DataInfo.Units, 'kNm'), 'TwrBsMyt')
[~, ~, y]= convertFAST_CADyn(out, struct('GBRatio', 97), 0, 'indices_tow_bot');
assert(max(abs(y - M)) < 1e-6, 'tow_bot_fa_mom')
