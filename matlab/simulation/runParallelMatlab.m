function res= runParallelMatlab(case_fun, cfg, items, n_proc, work_dir)
% Run res{i} = case_fun(cfg, items(i)) in up to n_proc separate MATLAB processes. Linux only.
%
% case_fun  function name (char); it must be on the path after setupCADynTurb or in a folder of cfg.path
% cfg       struct passed to every call; optional field cfg.path: cell of folders added to the path
% items     array, one element per call; process k gets the items k, k+n_proc, ...
% work_dir  folder for the job file, the log (job_<k>.log) and the result (job_<k>.mat) of each process
%
% Use it instead of parfor when the calls load acados solvers or controller DLLs, which exist only once per
% process. Each process sets up this copy of CADynTurb and uses one computational thread.
% If one job fails, an error is raised. The processes still running then, or on Ctrl+C, are stopped.
if strcmp(case_fun, '-worker')
    run_job(cfg, items)
    return
end
if ~isunix, error('runParallelMatlab: Linux only'), end
matlab_dir= fileparts(fileparts(mfilename('fullpath')));
if ~isfolder(work_dir), mkdir(work_dir), end
work_dir= char(java.io.File(work_dir).getCanonicalPath());   % the processes may start in another folder
n_proc= min(n_proc, numel(items));
job_file= fullfile(work_dir, 'jobs_in.mat');
save(job_file, 'cfg', 'items', 'case_fun', 'n_proc')
res_file= @(k) fullfile(work_dir, sprintf('job_%d.mat', k));
log_file= @(k) fullfile(work_dir, sprintf('job_%d.log', k));
for k= 1:n_proc   % results of an earlier call would count as finished
    if isfile(res_file(k)), delete(res_file(k)), end
end

pids= java.util.ArrayList;   % a handle, so the cleanup sees processes started after its creation
cleaner= onCleanup(@() stop_all(pids));
for k= 1:n_proc
    % the environment is inherited: with CADYNTURB_SETUP set, setupCADynTurb would not set the path
    cmd= sprintf('maxNumCompThreads(1); setenv(''CADYNTURB_SETUP'', ''''); addpath(''%s''); setupCADynTurb(true); runParallelMatlab(''-worker'', ''%s'', %d)', ...
        matlab_dir, job_file, k);
    % setsid: own process group, so that the children of the process can be stopped with it
    [~, out]= system(sprintf('setsid "%s" -batch "%s" > "%s" 2>&1 < /dev/null & echo $!', fullfile(matlabroot, 'bin', 'matlab'), cmd, log_file(k)));
    pids.add(str2double(strtrim(out)));
end
res= cell(1, numel(items));
open_jobs= 1:n_proc;
while ~isempty(open_jobs)
    pause(1)
    for k= open_jobs
        % order matters: a process may write its result and end between the two checks
        ended= system(sprintf('kill -0 %d 2>/dev/null', pids.get(k-1))) ~= 0;
        if isfile(res_file(k))
            s= load(res_file(k));
            if ~isempty(s.err), error('runParallelMatlab:jobFailed', 'job %d failed: %s (see %s)', k, s.err, log_file(k)), end
            res(s.idx)= s.out;
            open_jobs= setdiff(open_jobs, k);
        elseif ended
            error('runParallelMatlab:jobEnded', 'job %d ended without a result, see %s', k, log_file(k))
        end
    end
end
end

function run_job(job_file, k)
s= load(job_file);
if isfield(s.cfg, 'path'), addpath(s.cfg.path{:}), end
idx= k:s.n_proc:numel(s.items);
out= cell(1, numel(idx));
err= '';
try
    for j= 1:numel(idx)
        fprintf('job %d: item %d of %d\n', k, idx(j), numel(s.items));
        out{j}= feval(s.case_fun, s.cfg, s.items(idx(j)));
    end
catch e
    err= getReport(e, 'extended', 'hyperlinks', 'off');
    fprintf(2, '%s\n', err);
end
% renamed when complete, so an existing result file is always a finished one
f= fullfile(fileparts(job_file), sprintf('job_%d.mat', k));
save([f '.tmp'], 'idx', 'out', 'err', '-v7.3')
movefile([f '.tmp'], f)
end

function stop_all(pids)
for i= 0:pids.size()-1
    system(sprintf('kill -TERM -- -%d 2>/dev/null', pids.get(i)));
end
end
