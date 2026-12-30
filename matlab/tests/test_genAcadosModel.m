% Unit tests for genAcadosModel, run with runtests('matlab/tests/test_genAcadosModel.m'). Generates the model T1 several times.
root= fileparts(fileparts(fileparts(which('genAcadosModel'))));
mac= fullfile(root, 'model', 'T1', 'T1.mac');
fst= fullfile(root, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst');
model_dir= tempname;
clean= onCleanup(@() rmdir(model_dir, 's'));
stamp= @(f) dir(fullfile(model_dir, f)).datenum;

%% generate, reuse, and generate again after changes
g= genAcadosModel(mac, model_dir, fst, @(p) setfield(p, 'rho', 1.1), {[1 -2]}, 1);
assert(all(ismember({'tow_fa', 'tow_fa_d', 'phi_rot_d'}, g.x_names)))
assert(g.p_values(g.p_idx.rho) == 1.1 && numel(g.p_values) == length(g.model.p))
assert(g.p_values(g.p_idx.Rrot) == g.param.Rrot && numel(g.p_idx.cm_lut) == numel(g.param.cm_lut))
prm= g.param; prm.rho= 1.2; p= g.p_of(prm);
assert(p(g.p_idx.rho) == 1.2 && nnz(p(:) ~= g.p_values(:)) == 1)
t= [stamp('T1_acados.m') stamp('params.mat')];

pause(1.1)
genAcadosModel(mac, model_dir, fst, [], {[1 -2]}, 1);
assert(isequal(t, [stamp('T1_acados.m') stamp('params.mat')]))

% other tower mode: parameters and code are generated again
old= load(fullfile(model_dir, 'params.mat'));
genAcadosModel(mac, model_dir, fst, [], {1}, 1);
new= load(fullfile(model_dir, 'params.mat'));
assert(isequal(old.tower_modes, {[1 -2]}) && isequal(new.tower_modes, {1}))
assert(stamp('T1_acados.m') > t(1) && stamp('params.mat') > t(2))
