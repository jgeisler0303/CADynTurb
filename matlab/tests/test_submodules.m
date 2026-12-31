% Unit tests for submoduleStatus, check_installRepositories, newestFile and the renewal of generated code after a change of
% CADyn. Run with runtests('matlab/tests/test_submodules.m'). Needs git and Maxima.
repo= fileparts(fileparts(fileparts(mfilename('fullpath'))));
d= tempname; mkdir(d); clean= onCleanup(@() rmdir(d, 's'));

%% the submodules of this CADynTurb
s= submoduleStatus(repo);
assert(isequal(sort({s.path}), strcat('external/', sort({'AMPoWS', 'CADyn', 'CADynM', 'FEMBeam', 'MAMaS', 'acados', 'matlab-toolbox'}))))
assert(all(cellfun(@numel, {s.expected}) == 40))
assert(isfolder(externalDir('CADyn', 'gen')))

%% missing, correct and different version
g= @(r, args) assert(system(sprintf('git -C "%s" -c user.name=t -c user.email=t@t -c protocol.file.allow=always %s', r, args)) == 0);
a= fullfile(d, 'a'); top= fullfile(d, 'top'); mkdir(a), mkdir(top)
g(a, 'init -q'), g(a, 'commit -q --allow-empty -m 1')
g(top, 'init -q'), g(top, sprintf('submodule --quiet add "%s" external/a', a))
s= submoduleStatus(top);
assert(strcmp(s.path, 'external/a') && strcmp(s.actual, s.expected))
lastwarn(''), check_installRepositories(top), assert(isempty(lastwarn))
g(fullfile(top, 'external', 'a'), 'commit -q --allow-empty -m 2')
s= submoduleStatus(top);
assert(~strcmp(s.actual, s.expected) && numel(s.actual) == 40)
w= warning('off', 'CADynTurb:submoduleVersion'); check_installRepositories(top), warning(w)
[~, id]= lastwarn; assert(strcmp(id, 'CADynTurb:submoduleVersion'))
g(top, 'submodule --quiet deinit -f external/a')
s= submoduleStatus(top);
assert(isempty(s.actual))

%% a folder without git gives an instruction
e= [];
z= fullfile(d, 'zip'); mkdir(z)
try submoduleStatus(z), catch e, end
assert(~isempty(e) && contains(e.message, 'git clone --recurse-submodules'))

%% generated code is renewed if CADyn is newer, and otherwise kept
mac= fullfile(repo, 'model', 'T1', 'T1.mac'); f= fullfile(d, 'gen', 'model_indices.m');
P= T1_sids(repo);
gen= @() run_genCode(mac, fullfile(d, 'gen'), P);
gen();
writelines("% old", f, 'WriteMode', 'append')
gen(); assert(contains(fileread(f), '% old'))
t= dir(newestFile(externalDir('CADyn', 'gen')));
assert(java.io.File(f).setLastModified(posixtime(datetime(t.datenum, 'ConvertFrom', 'datenum', 'TimeZone', 'local'))*1000 - 60000))
m= fullfile(d, 'gen', 'T1.mac'); assert(java.io.File(m).setLastModified(0))   % so the model itself is not the reason
gen(); assert(~contains(fileread(f), '% old'))

function P= T1_sids(repo)
[P.param, ~, P.tw_sid, P.bd_sid]= FAST2CADynTurb(fullfile(repo, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst'), {[1 -2]}, 1);
end

function run_genCode(mac, gen_dir, P) %#ok<INUSD>
evalc('genCode(mac, gen_dir, {''model_indices.m''}, P.param, P.tw_sid, P.bd_sid, [0 1])');
end
