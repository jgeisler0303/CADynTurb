function bad = runSimSets(sets, n_total)
% Run the makefiles of several simulation sets (deriveSimSet results) together, with at most n_total
% OpenFAST processes at any time over all sets: a wrapper makefile calls each set's make recursively,
% so GNU make's jobserver shares one -j n_total among them (no per-set split that could add up beyond
% the budget). OMP_NUM_THREADS=1 keeps every process single-threaded. Checks that every case ended with
% "OpenFAST terminated normally" (make counts a partial .outb as success). Each set's make output goes
% to <set_dir>/make.log. With an output argument, the failures are returned (cell of messages)
% instead of raised.
wdir = tempname; mkdir(wdir)
c = onCleanup(@() rmdir(wdir, 's'));
mk = {'export OMP_NUM_THREADS = 1', '.PHONY: all', ['all: ' strjoin(arrayfun(@(i) sprintf('s%d', i), 1:numel(sets), 'UniformOutput', false), ' ')]};
for i = 1:numel(sets)
    mk{end+1} = sprintf('s%d:', i); %#ok<AGROW>
    mk{end+1} = sprintf('\t-$(MAKE) -C "%s" > "%s" 2>&1; echo $$? > "%s"', sets{i}.sim_dir, ...
        fullfile(sets{i}.set_dir, 'make.log'), fullfile(sets{i}.set_dir, 'make.status')); %#ok<AGROW>
end
writelines(string(mk), fullfile(wdir, 'Makefile'))
system(sprintf('make -j %d -C "%s" all > "%s" 2>&1', n_total, wdir, fullfile(wdir, 'top.log')));
bad = {};
for i = 1:numel(sets)
    sf = fullfile(sets{i}.set_dir, 'make.status');
    st = NaN; if exist(sf, 'file'), st = str2double(fileread(sf)); end
    if st ~= 0, bad{end+1} = sprintf('make failed (%g), see %s', st, fullfile(sets{i}.set_dir, 'make.log')); end %#ok<AGROW>
    for k = 1:numel(sets{i}.cases)
        lg = strrep(sets{i}.cases{k}, '.fst', '.log');
        if ~exist(lg, 'file') || ~contains(fileread(lg), 'OpenFAST terminated normally'), bad{end+1} = ['not terminated normally: ' lg]; end %#ok<AGROW>
    end
end
if ~isempty(bad) && nargout == 0, error('runSimSets:\n  %s', strjoin(bad, '\n  ')), end
end
