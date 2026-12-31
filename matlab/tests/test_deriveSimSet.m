% Unit test for makeRefSimSet, getRefSimSet and deriveSimSet without simulations: only the input files are written.
% Run with runtests('matlab/tests/test_deriveSimSet.m'). Needs AMPoWS. Linux only.
cdt = getenv('CADYNTURB_DIR');
root = tempname; mkdir(root)
c_dir = onCleanup(@() rmdir(root, 's'));
v = {'CADYNTURB_RESULTS_DIR', 'OPENFAST', 'TURBSIM'}; old = cellfun(@getenv, v, 'UniformOutput', false);
c_env = onCleanup(@() cellfun(@setenv, v, old));
setenv('CADYNTURB_RESULTS_DIR', root), setenv('OPENFAST', 'true'), setenv('TURBSIM', 'true')   % not called for simulations

% configuration with two wind seeds at 8, 10 and 12 m/s and a start value per wind speed
C = readcell(fullfile(cdt, 'ref_sim', 'openFAST_config_no_inflow.xlsx'), 'Sheet', 'config');
C(cellfun(@(x) all(ismissing(x)), C)) = {''};
C(2:8, 2) = strrep(C(2:8, 2), '../', './'); C{10, 2} = './sim'; C{11, 2} = './wind';
H = {'DLC Group', 'Wind-Type', 'Wind-Speed', 'Wind-Class', 'Turb-Class', 'Wind-Slope', 'Shear-Exp', 'Duration', 'Transient-Event-Time', 'Seed', 'Seperator', 'DT', 'RotSpeed'};
row = @(k) {sprintf('1p2k%d', k), sprintf('NTM:k%d', k), '<!URef>8:2:12', '1', 'A', '', '', '20', '', sprintf('<URef>[%d %d %d]', 100*k + (1:3)), '', '0.01', '<URef>[9 11 12]'};
xlsx = fullfile(root, 'config.xlsx');
writecell(C, xlsx, 'Sheet', 'config'), writecell([H; row(0); row(1)], xlsx, 'Sheet', 'DLC_List')
deck = fullfile(root, '5MW_Baseline'); copyfile(fullfile(cdt, '5MW_Baseline'), deck)
writelines("dummy", fullfile(deck, 'DISCON.dll'))
[~, set_dir] = evalc('makeRefSimSet(xlsx, ''src'', ''TurbineDir'', deck, ''Run'', false)');
for f = dir(fullfile(set_dir, 'wind', '*.inp'))'   % stand-ins for the TurbSim results
    writelines("dummy", fullfile(f.folder, strrep(f.name, '.inp', '.bts')))
end
ctrl = fullfile(root, 'my_ctrl'); mkdir(ctrl)
writelines("dummy", fullfile(ctrl, 'my.dll')), for w = [8 12], writelines(string(w), fullfile(ctrl, sprintf('in_v%d.txt', w))), end
o = struct('v', [8 12], 'group', {{'1p2k0', '1p2k1'}}, 'dll', fullfile(ctrl, 'my.dll'), ...
    'infile', @(v) fullfile(ctrl, sprintf('in_v%d.txt', v)), 'servodyn', struct('DLL_DT', 0.02), 'run', false);
[~, S] = evalc('deriveSimSet(''src'', fullfile(root, ''derived''), o)');
strip = @(x) strrep(char(string(x)), '"', '');
par = @(fst, file, key) strip(GetFASTPar(FAST2Matlab(fullfile(fileparts(fst), strip(GetFASTPar(FAST2Matlab(fst), file)))), key));

%% The reference set is complete, found by its name and not overwritten
r = getRefSimSet('src', '*_maininput.fst');
assert(strcmp(r.set_dir, fullfile(root, 'ref_sim', 'src')) && isequal(sort(r.vv)', [8 8 10 10 12 12]))
assert(isfile(fullfile(set_dir, 'provenance.txt')) && isfile(fullfile(set_dir, 'openFAST_config.xlsx')))
msg = ''; try, makeRefSimSet(xlsx, 'src', 'TurbineDir', deck, 'Run', false); catch e, msg = e.message; end
assert(contains(msg, 'already exists'), 'existing set accepted: %s', msg)
msg = ''; try, getRefSimSet('no_such_set'); catch e, msg = e.message; end
assert(contains(msg, 'not found'), '%s', msg)

%% One case per seed and wind speed, in the order of the documentation
assert(isequal(S.case_v, [8 12 8 12]) && isequal(S.case_group, {'1p2k0', '1p2k0', '1p2k1', '1p2k1'}))
[~, n] = cellfun(@fileparts, S.cases, 'UniformOutput', false);
assert(isequal(n, {'1p2k0-v8_maininput', '1p2k0-v12_maininput', '1p2k1-v8_maininput', '1p2k1-v12_maininput'}))

%% Controller, its input file and further ServoDyn values are replaced
for i = 1:4
    f = S.cases{i};
    assert(endsWith(par(f, 'ServoFile', 'DLL_FileName'), fullfile('ctrl', 'my.dll')))
    assert(endsWith(par(f, 'ServoFile', 'DLL_InFile'), sprintf('in_v%d.txt', S.case_v(i))))
    assert(str2double(par(f, 'ServoFile', 'DLL_DT')) == 0.02)
end

%% Wind of the source set, same seed and speed; start value of this wind speed
rot = [9 12 9 12];
for i = 1:4
    f = S.cases{i};
    ifw = fullfile(S.sim_dir, strip(GetFASTPar(FAST2Matlab(f), 'InflowFile')));
    t = regexp(fileread(ifw), '"([^"]*\.bts)"', 'tokens', 'once');
    w = java.io.File(fullfile(S.sim_dir, t{1})); w = char(w.getCanonicalPath());
    assert(isfile(w) && startsWith(w, char(java.io.File(set_dir).getCanonicalPath())), 'wind file %s', w)
    assert(contains(w, sprintf('_%s_URef-%d_', S.case_group{i}(4:5), S.case_v(i))), 'wind file %s', w)
    assert(str2double(par(f, 'EDFile', 'RotSpeed')) == rot(i))
end

%% Wrong requests are rejected
msg = ''; q = o; q.v = 9; try, evalc('deriveSimSet(''src'', fullfile(root, ''d2''), q)'); catch e, msg = e.message; end
assert(contains(msg, 'has no 9 m/s'), '%s', msg)
msg = ''; q = o; q.group = 'other'; try, evalc('deriveSimSet(''src'', fullfile(root, ''d3''), q)'); catch e, msg = e.message; end
assert(contains(msg, 'group other not found'), '%s', msg)
other = fullfile(root, 'other'); mkdir(other), writelines("different", fullfile(other, 'in_v8.txt'))
id = ''; q = o; q.v = 8; q.infile = fullfile(other, 'in_v8.txt'); try, evalc('deriveSimSet(''src'', fullfile(root, ''d4''), q)'); catch e, id = e.identifier; end
assert(strcmp(id, 'deriveSimSet:sameName'), '%s', id)

%% makeRefSimSet: nothing is left under the name of the set after an error
empty = fullfile(root, 'no_dll'); mkdir(empty)
try makeRefSimSet(xlsx, 'bad', 'TurbineDir', empty), id = ''; catch e, id = e.identifier; end
assert(strcmp(id, 'makeRefSimSet:noDISCON') && ~isfolder(refSimSetDir('bad')), 'missing DLL')
for k = 1:2   % the second time there is already a failed set
    try evalc('makeRefSimSet(fullfile(root, ''missing.xlsx''), ''bad'', ''TurbineDir'', deck)'); ok = true; catch, ok = false; end
    assert(~ok && ~isfolder(refSimSetDir('bad')) && isfolder([refSimSetDir('bad') '_failed']), 'unfinished set')
end
assert(isfolder(refSimSetDir('src')) && ~isfile(fullfile(refSimSetDir('src'), '.finished')), 'finished set')
