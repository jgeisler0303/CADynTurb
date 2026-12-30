% Unit test for the drivetrain inertia of the generated models with rigid blades (T0_est, T1, T1_est, T1_opt): the mass
% matrix entry of the rotor angle must be ElastoDyn's rotor inertia (data/5MW_Land.ED.sum) plus the generator inertia.
% Run with runtests('matlab/tests/test_modelInertia.m'). Needs Maxima and a C++ compiler.
repo= fileparts(fileparts(fileparts(mfilename('fullpath'))));
[tw_sid, bd_sid, ed]= FASTStructureSID(fullfile(repo, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst'), {[1 -2]}, 1);
param= struct('GBRatio', GetFASTPar(ed.main, 'GBRatio'), 'GenIner', GetFASTPar(ed.main, 'GenIner'), 'HubIner', GetFASTPar(ed.main, 'HubIner'));
tname= [tempname '.m'];
write_sid_maxima(bd_sid, tname, 'blade', 'all', 1e-5, 2);
param= load2struct(tname, param);
delete(tname)
s= readEDSummary(fullfile(repo, 'matlab', 'tests', 'data', '5MW_Land.ED.sum'));
J_ref= s.rotor_inertia + param.GBRatio^2*param.GenIner;
% the models have no cone angle, ElastoDyn's rotor has 2.5 deg: 0.2 % of the rotor inertia, within the tolerance
check= @(J, name) assert(abs(J/J_ref - 1) < 5e-3, '%s: %g vs ElastoDyn %g kg m^2', name, J, J_ref);

%% T0_est
check(rotorInertia(repo, 'T0_est', param, tw_sid, bd_sid), 'T0_est')

%% T1
check(rotorInertia(repo, 'T1', param, tw_sid, bd_sid), 'T1')

%% T1_est
check(rotorInertia(repo, 'T1_est', param, tw_sid, bd_sid), 'T1_est')

%% T1_opt
check(rotorInertia(repo, 'T1_opt', param, tw_sid, bd_sid), 'T1_opt')


function J= rotorInertia(repo, name, param, tw_sid, bd_sid)
% generates the model in a temporary folder and returns the diagonal mass matrix entry of phi_rot
d= tempname; mkdir(d)
c= onCleanup(@() rmdir(d, 's'));
genCode(fullfile(repo, 'model', name, [name '.mac']), d, {'_direct.hpp', '_param.hpp', 'model_parameters.m', '_descriptor_form.hpp'}, param, tw_sid, bd_sid, [0 1])
run(fullfile(d, 'model_parameters.m'))
writeModelParams(param, d, intersect(parameter_names, fieldnames(param)));   % the others do not enter this matrix entry
% no aerodynamics: they do not enter the mass matrix, and T1_opt has them only for acados
writelines("void " + name + ["::calculateExternal() {}" "::calculateExternalWithDeriv() {}"], fullfile(d, [name '_Externals.hpp']))
src= fullfile(d, 'mass_matrix.cpp');
writelines(["#include """ + name + "_descriptor_form.hpp"""
    "int main(int, char **argv) {"
    "    " + name + " m;"
    "    m.param.setFromFile(argv[1]);"
    "    m.q.setZero(); m.qd.setOnes(); m.u.setZero();"
    "    m.precalcConsts(); m.calcMf();"
    "    for(int i= 0; i<m.nbrdof; i++) if(m.state_name[i]==""phi_rot"") printf(""M %.12e\n"", m.M(i, i));"
    "}"], src)
exe= fullfile(d, 'mass_matrix');
[st, out]= system(sprintf('"%s" -std=c++17 -I"%s" -I"%s" -I"%s" -I"%s" "%s" -o "%s" 2>&1', getenv('CPP'), d, fullfile(repo, 'simulator'), fullfile(repo, '..', 'CADyn', 'src'), getenv('EIGEN3'), src, exe));
assert(st == 0, 'compilation failed: %s', out)
[st, out]= system(sprintf('"%s" "%s"', exe, fullfile(d, 'params.txt')));
J= sscanf(regexp(out, 'M \S+', 'match', 'once'), 'M %g');
assert(st == 0 && isscalar(J), 'no mass matrix entry: %s', out)
end
