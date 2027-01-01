function set_dir = makeRefSimSet(config_xlsx, set_name, opts)
% Create a set of reference simulations with AMPoWS and OpenFAST in a directory of its own: copies the AMPoWS
% configuration, the turbine files and the output list there, records where everything came from (provenance.txt),
% writes all input files and runs all simulations. An existing set is never changed: a changed
% configuration needs a new name. After an error the unfinished set is renamed to <set_name>_failed.
%
% config_xlsx       AMPoWS configuration; its paths are relative to the set (./<turbine>/..., ./sim, ./wind)
% set_name          name of the set, see refSimSetDir for its location
% opts.OutList      output list, default ref_sim/OutListParameters.xlsx
% opts.TurbineDir   turbine files including DISCON.dll, default 5MW_Baseline
% opts.Root         parent directory of the set, default see refSimSetDir
% opts.Run          false: only write the input files
% opts.Jobs         number of parallel processes; Windows has no make and runs one simulation after the other
% opts.Make         false: run without make, default on Windows
%
% Read the results with getRefSimSet. See also: deriveSimSet
arguments
    config_xlsx (1,:) char
    set_name (1,:) char
    opts.OutList (1,:) char = ''
    opts.TurbineDir (1,:) char = ''
    opts.Root (1,:) char = ''
    opts.Run (1,1) logical = true
    opts.Jobs (1,1) double = 8
    opts.Make (1,1) logical = ~ispc
end

cdt_dir = getenv('CADYNTURB_DIR');
if isempty(cdt_dir), error('CADYNTURB_DIR is not set; run setupCADynTurb first'); end
openfast_exe = getenv('OPENFAST');
turbsim_exe = getenv('TURBSIM');
if isempty(openfast_exe) || isempty(turbsim_exe)
    error('The environment variables OPENFAST and TURBSIM must be set to the paths of the programs (my_configCADynTurb.m)');
end
if isempty(opts.TurbineDir)
    opts.TurbineDir = fullfile(cdt_dir, '5MW_Baseline');
    check_installDISCON(cdt_dir)   % not part of the repository
end
if isempty(opts.OutList), opts.OutList = fullfile(cdt_dir, 'ref_sim', 'OutListParameters.xlsx'); end

if isempty(opts.Root), set_dir = refSimSetDir(set_name); else, set_dir = fullfile(opts.Root, set_name); end
if exist(set_dir, 'dir'), error('Reference set "%s" already exists', set_dir); end
if ~exist(fullfile(opts.TurbineDir, 'DISCON.dll'), 'file')
    error('makeRefSimSet:noDISCON', 'No DISCON.dll in "%s". Copy the controller of the OpenFAST installation there.', opts.TurbineDir);
end
mkdir(set_dir)
c = onCleanup(@() renameUnfinished(set_dir));   % also after Ctrl+C

[~, turbine_name] = fileparts(opts.TurbineDir);
copyfile(opts.TurbineDir, fullfile(set_dir, turbine_name))
copyfile(opts.OutList, fullfile(set_dir, 'OutListParameters.xlsx'))
copyfile(config_xlsx, fullfile(set_dir, 'openFAST_config.xlsx'))

if opts.Run && ~(verifyOpenFAST(openfast_exe) && verifyTurbSim(turbsim_exe))
    error('makeRefSimSet:version', ['CADynTurb needs OpenFAST and TurbSim 5.0.1. OPENFAST or TURBSIM in my_configCADynTurb.m is another version:\n  %s\n  %s\n' ...
        'Remove both lines there and run check_installOpenFAST and check_installTurbSim with the folder of CADynTurb as argument to install them.'], openfast_exe, turbsim_exe)
end
writeProvenance(fullfile(set_dir, 'provenance.txt'), cdt_dir, config_xlsx, ...
    fullfile(set_dir, turbine_name, 'DISCON.dll'), openfast_exe, turbsim_exe)

checkSimSetConfig(fullfile(set_dir, 'openFAST_config.xlsx'))
openFAST_preprocessor(fullfile(set_dir, 'openFAST_config.xlsx'), openfast_exe, turbsim_exe);

if opts.Run
    sim_rel = readcell(fullfile(set_dir, 'openFAST_config.xlsx'), 'Sheet', 'config', 'Range', 'B10');
    sim_dir = fullfile(set_dir, sim_rel{1});
    if opts.Make
        status = system(sprintf('make -C "%s" -j %d > "%s" 2>&1', sim_dir, opts.Jobs, fullfile(set_dir, 'make.log')));
        if status, error('make failed, see %s', fullfile([set_dir '_failed'], 'make.log')); end
    else
        wind_rel = readcell(fullfile(set_dir, 'openFAST_config.xlsx'), 'Sheet', 'config', 'Range', 'B11');
        runAll(turbsim_exe, fullfile(set_dir, wind_rel{1}), '*_turbsim.inp')
        runAll(openfast_exe, sim_dir, '*_maininput.fst')
    end
    % OpenFAST may abort after writing a partial .outb, which make treats as success
    logs = dir(fullfile(sim_dir, '*_maininput.log'));
    bad = {};
    for i = 1:numel(logs)
        if ~contains(fileread(fullfile(sim_dir, logs(i).name)), 'OpenFAST terminated normally')
            bad{end+1} = logs(i).name; %#ok<AGROW>
        end
    end
    if ~isempty(bad)
        error('OpenFAST did not terminate normally in:\n  %s', strjoin(bad, '\n  '));
    end
end
fclose(fopen(finishedFile(set_dir), 'w'));
clear c
end


function runAll(exe, folder, pattern)
old_dir = cd(folder); c = onCleanup(@() cd(old_dir));
files = dir(pattern);
for i = 1:numel(files)
    [~, name] = fileparts(files(i).name);
    fprintf('%s: %s (%d of %d)\n', char(datetime('now', 'Format', 'HH:mm')), files(i).name, i, numel(files))
    % "call": cmd removes the first and last quotation mark of a command that starts with one
    cmd = ['"' exe '" "' files(i).name '" > "' name '.log" 2>&1']; if ispc, cmd = ['call ' cmd]; end %#ok<AGROW>
    if system(cmd), error('makeRefSimSet:failed', 'Simulation "%s" failed, see "%s.log" in the folder "%s_failed"', files(i).name, name, fileparts(fileparts(fullfile(folder, 'x')))); end
end
end

function file = finishedFile(set_dir)
file = fullfile(set_dir, '.finished');
end

function renameUnfinished(set_dir)
% an unfinished set must not be taken for a complete one, but its logs are needed to find the error
if exist(finishedFile(set_dir), 'file'), delete(finishedFile(set_dir)), return, end
failed_dir = [set_dir '_failed'];
if exist(failed_dir, 'dir'), rmdir(failed_dir, 's'), end
movefile(set_dir, failed_dir)
fprintf('The unfinished reference set is now in "%s"\n', failed_dir)
end


function writeProvenance(file, cdt_dir, config_xlsx, discon, openfast_exe, turbsim_exe)
fid = fopen(file, 'w');
c = onCleanup(@() fclose(fid));
fprintf(fid, 'created: %s\n', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fid, 'config source: %s\n', repoRelative(config_xlsx));
fprintf(fid, 'CADynTurb: %s\n', gitDescribe(cdt_dir));
fprintf(fid, 'AMPoWS: %s\n', gitDescribe(externalDir('AMPoWS')));
fprintf(fid, 'OpenFAST: %s\n', toolVersion(openfast_exe, 'OpenFAST-v'));
fprintf(fid, 'TurbSim: %s\n', toolVersion(turbsim_exe, 'TurbSim'));
fprintf(fid, 'DISCON.dll sha256: %s\n', sha256(discon));
end

function s = gitDescribe(repo)
[~, h] = system(['git -C "' repo '" rev-parse HEAD']);
[~, d] = system(['git -C "' repo '" status --porcelain --untracked-files=no']);
s = strtrim(h);
if ~isempty(strtrim(d)), s = [s ' (dirty)']; end
end

function s = repoRelative(file)
[st, top] = system(['git -C "' fileparts(file) '" rev-parse --show-prefix']);
[~, name, ext] = fileparts(file);
if st, s = [name ext]; else, s = [strtrim(top) name ext]; end
end

function s = toolVersion(exe, pattern)
if isempty(exe), s = 'unknown'; return, end
[~, out] = system(['"' exe '" -v']);
lines = strtrim(splitlines(out));
idx = find(contains(lines, pattern), 1);
if isempty(idx), s = 'unknown'; else, s = lines{idx}; end
% TurbSim prints its name alone; the version follows on a later line
v = regexp(out, 'v\d+\.\d+\.\d+[^\s]*', 'match', 'once');
if ~isempty(v) && ~contains(s, v), s = [s ' ' v]; end
end

function s = sha256(file)
if ispc
    [st, out] = system(['certutil -hashfile "' file '" SHA256']);
else
    [st, out] = system(['sha256sum "' file '"']);
end
s = regexp(out, '\<[0-9a-fA-F]{64}\>', 'match', 'once');
if st || isempty(s), s = 'unknown'; end
end
