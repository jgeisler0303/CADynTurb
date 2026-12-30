% Unit test for runSimSets with makefiles that only write log files; run with runtests('matlab/tests/test_runSimSets.m'). Needs make.
root = tempname; c = onCleanup(@() rmdir(root, 's'));
ok = 'OpenFAST terminated normally.'; txt = {ok, ok, 'Aborting OpenFAST.'};
S = cell(1, 3);
for i = 1:3
    S{i} = struct('set_dir', fullfile(root, sprintf('s%d', i)), 'sim_dir', fullfile(root, sprintf('s%d', i), 'sim'));
    mkdir(S{i}.sim_dir)
    S{i}.cases = {fullfile(S{i}.sim_dir, 'a.fst'), fullfile(S{i}.sim_dir, 'b.fst')};
    writelines(["all: a.log b.log"; "%.log:"; sprintf("\techo '%s' > $@", txt{i})], fullfile(S{i}.sim_dir, 'Makefile'))
end

%% All sets are run
assert(isempty(runSimSets(S(1:2), 2)))
assert(isfile(fullfile(S{1}.sim_dir, 'b.log')) && isfile(fullfile(S{2}.sim_dir, 'b.log')))

%% Runs that did not end normally are reported although make succeeded; without output argument as an error
bad = runSimSets(S, 2);
assert(numel(bad) == 2 && all(contains(bad, fullfile('s3', 'sim'))))
msg = ''; try, runSimSets(S, 2), catch e, msg = e.message; end
assert(contains(msg, 'not terminated normally'), '%s', msg)
