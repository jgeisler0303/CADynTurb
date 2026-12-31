% Unit tests for setExistingFASTPar and checkSimSetConfig: keywords that the input files do not have must not be ignored. Run with
% runtests('matlab/tests/test_openfastKeywords.m'). Needs AMPoWS and matlab-toolbox.
repo= getenv('CADYNTURB_DIR');
d= tempname; mkdir(d); clean= onCleanup(@() rmdir(d, 's'));

%% only existing parameters are set
AD= FAST2Matlab(fullfile(repo, '5MW_Baseline', 'NRELOffshrBsline5MW_Onshore_AeroDyn.dat'));
AD= setExistingFASTPar(AD, 'DBEMT_Mod', 2);
assert(GetFASTPar(AD, 'DBEMT_Mod') == 2)
assert_error(@() setExistingFASTPar(AD, 'WakeMod', 2), 'setExistingFASTPar:unknown')

%% all configurations of this repository are valid
for f= dir(fullfile(repo, 'ref_sim', 'openFAST_config_*.xlsx'))'
    checkSimSetConfig(copy_config(repo, d, f.name))
end

%% a column with an old keyword is an error
f= copy_config(repo, d, 'openFAST_config_examples.xlsx');
H= readcell(f, 'Sheet', 'DLC_List', 'Range', '1:1');
H(cellfun(@(x) all(ismissing(x)), H))= {''};
H{strcmp(H, 'DBEMT_Mod')}= 'WakeMod';
writecell(H, f, 'Sheet', 'DLC_List')
e= assert_error(@() checkSimSetConfig(f), 'checkSimSetConfig:unknown');
assert(contains(e.message, 'columns WakeMod of'))

%% unsteady airfoils and the angle of attack at 3/4 chord belong together, the sensors can be read
AD= FAST2Matlab(fullfile(repo, '5MW_Baseline', 'NRELOffshrBsline5MW_Onshore_AeroDyn.dat'));
assert((GetFASTPar(AD, 'UA_Mod') > 0) == strcmpi(GetFASTPar(AD, 'AoA34'), 'True'))
C= readcell(fullfile(repo, 'ref_sim', 'OutListParameters.xlsx'), 'Sheet', 'InflowWind');
i= cellfun(@(x) isequal(x, 'x'), C(:, 1));
assert(isequal(C(i, 2)', {'Wind1VelX', 'Wind1VelY', 'Wind1VelZ', 'WindDiskVelX'}))

%% AeroDyn's air density "default" is the one of the main file
t= fullfile(d, 'rho', '5MW_Baseline'); mkdir(t), copyfile(fullfile(repo, '5MW_Baseline'), t)
AD= FAST2Matlab(fullfile(t, 'NRELOffshrBsline5MW_Onshore_AeroDyn.dat'));
AD= setExistingFASTPar(AD, 'AirDens', '"default"');
evalc('Matlab2FAST(AD, fullfile(repo, ''5MW_Baseline'', ''NRELOffshrBsline5MW_Onshore_AeroDyn.dat''), fullfile(t, ''NRELOffshrBsline5MW_Onshore_AeroDyn.dat''))');
main= FAST2Matlab(fullfile(t, '5MW_Land_DLL_WTurb.fst'));
data= loadAeroData(fullfile(t, '5MW_Land_DLL_WTurb.fst'));
assert(data.rho == GetFASTPar(main, 'AirDens') && data.rho > 1.1)

function f= copy_config(repo, d, name)
s= fullfile(d, erase(name, '.xlsx')); mkdir(fullfile(s, 'ref_sim')), copyfile(fullfile(repo, '5MW_Baseline'), fullfile(s, '5MW_Baseline'))
copyfile(fullfile(repo, '5MW_Baseline'), fullfile(s, 'ref_sim', '5MW_Baseline'))
f= fullfile(s, 'ref_sim', name); copyfile(fullfile(repo, 'ref_sim', name), f)
end

function e= assert_error(fun, id)
e= [];
try fun(); catch e, end
assert(~isempty(e) && strcmp(e.identifier, id), 'expected the error %s', id)
end
