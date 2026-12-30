% Unit test for runParallelMatlab; run with runtests('matlab/tests/test_runParallelMatlab.m'). Linux only, starts MATLAB processes.
d= tempname; mkdir(d);
cleaner= onCleanup(@() rmdir(d, 's'));
writelines(["function r= parallel_case(cfg, item)"
    "if strcmp(cfg.mode, 'fail') && item == 1, error('case one is broken'), end"
    "if strcmp(cfg.mode, 'fail'), pause(300), end"
    "if strcmp(cfg.mode, 'quit'), exit(3), end"
    "r= struct('value', cfg.factor*item, 'pid', feature('getpid'), 'threads', maxNumCompThreads);"
    "end"], fullfile(d, 'parallel_case.m'));
cfg= struct('factor', 10, 'mode', 'ok', 'path', {{d}});
w= fullfile(d, 'work');

%% Results in the order of the items, from separate processes with one thread; old results are not used
mkdir(w), idx= 1; out= {-1}; err= ''; save(fullfile(w, 'job_1.mat'), 'idx', 'out', 'err')
r= runParallelMatlab('parallel_case', cfg, [3 1 2], 2, w);
r= [r{:}];
assert(isequal([r.value], [30 10 20]), 'wrong results: %s', mat2str([r.value]))
assert(r(1).pid == r(3).pid && r(1).pid ~= r(2).pid && ~any([r.pid] == feature('getpid')), 'wrong processes')
assert(all([r.threads] == 1), 'more than one thread')

%% An error in one job is raised with its message, and the other process is stopped
cfg.mode= 'fail'; e= [];
t0= tic;
try, runParallelMatlab('parallel_case', cfg, [1 2], 2, w); catch e, end
assert(~isempty(e) && strcmp(e.identifier, 'runParallelMatlab:jobFailed') && contains(e.message, 'case one is broken'), 'error not raised')
assert(toc(t0) < 200, 'waited for the other job')
pause(3)
[~, n]= system(sprintf('ps -eo args | grep -F "%s" | grep -vc grep', fullfile(w, 'jobs_in.mat')));
assert(str2double(n) == 0, '%s processes still running', strtrim(n))

%% A process that ends without a result is an error
cfg.mode= 'quit'; e= [];
try, runParallelMatlab('parallel_case', cfg, 1, 1, w); catch e, end
assert(~isempty(e) && strcmp(e.identifier, 'runParallelMatlab:jobEnded'), 'missing result accepted')
