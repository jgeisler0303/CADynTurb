function S = deriveSimSet(src_set, set_dir, o)
% Derive an OpenFAST simulation set (AMPoWS, as makeRefSimSet) from a reference set, for another
% controller: the same turbine deck, OutList, initial conditions and turbulent wind (the source set's
% .bts files, not regenerated), only the Bladed-style DLL and its input file differ.
%
% src_set   name of a reference set (getRefSimSet) or its directory
% set_dir   new directory (must not exist); results stay there
% o         .v        wind speeds (m/s), a subset of the source group's
%           .dll      controller library (copied with every file of its directory into set_dir/ctrl, so
%                     libraries next to it, found via rpath $ORIGIN, come along)
%           .infile   input file for the DLL (DLL_InFile): a char (one file for all cases) or a function
%                     handle @(v) or @(v, group) -> file (per case); copied into set_dir/ctrl
%           .group    source DLC group (default '1p2') or a cell of groups, e.g. one per seed of a
%                     multi-seed set ({'1p2k0', ..., '1p2k5'}); derived groups are '<group>-v<v>', one per
%                     source group and speed, so the input file can differ per case; cases
%                     '<group>-v<v>_maininput'
%           .TMax     optional simulation time (s); default the source group's Duration
%           .servodyn optional struct of further ServoDyn parameters for all cases (e.g. DLL_DT)
%           .run      run it (runSimSets, default true); .jobs parallel OpenFAST processes (default 8,
%                     on Windows at most the number of cores)
% S         .set_dir, .sim_dir, .ctrl_dir, .cases (fst files, ordered as o.v within each group, groups
%           in o.group's order), .case_v, .case_group (speed and source group per case)
%
% Running fails if any OpenFAST log lacks "terminated normally" (as makeRefSimSet).
arguments
    src_set (1,:) char
    set_dir (1,:) char
    o struct
end
if ~isfield(o, 'group'), o.group = '1p2'; end
if ~isfield(o, 'run'), o.run = true; end
if ~isfield(o, 'jobs'), o.jobs = 8; end
src_dir = refSimSetDir(src_set);
if ~isfolder(src_dir), src_dir = src_set; end
if ~exist(fullfile(src_dir, 'openFAST_config.xlsx'), 'file'), error('deriveSimSet: no reference set at %s', src_dir), end
if exist(set_dir, 'dir'), error('deriveSimSet: %s exists', set_dir), end
mkdir(set_dir)

src_cfg = fullfile(src_dir, 'openFAST_config.xlsx');
C = readcell(src_cfg, 'Sheet', 'config');
D = readcell(src_cfg, 'Sheet', 'DLC_List');
deck = fileparts(strrep(C{2, 2}, './', ''));
copyfile(fullfile(src_dir, deck), fullfile(set_dir, deck))
copyfile(fullfile(src_dir, 'OutListParameters.xlsx'), fullfile(set_dir, 'OutListParameters.xlsx'))
ctrl_dir = fullfile(set_dir, 'ctrl');
mkdir(ctrl_dir)
copyfile(fullfile(fileparts(o.dll), '*'), ctrl_dir)
[~, dn, de] = fileparts(o.dll);

% names used by the config's wind-speed expressions (AMPoWS)
v_i = str2double(string(C{13, 2})); v_r = str2double(string(C{14, 2})); v_o = str2double(string(C{15, 2})); %#ok<NASGU>
groups = cellstr(o.group);
hdr = D(1, :);
col = @(name) find(strcmp(hdr, name), 1);
src_wind = fullfile(src_dir, strrep(C{11, 2}, './', ''));
sim_rel = strrep(C{10, 2}, './', '');
add = {'DLL_FileName', 'DLL_InFile'};
if isfield(o, 'servodyn'), add = [add fieldnames(o.servodyn)']; end
hdr_new = [hdr add];
[cv, cg] = ndgrid(o.v, 1:numel(groups));
cv = cv(:)'; cg = cg(:)';
rows = cell(numel(cv), numel(hdr_new));
for i = 1:numel(cv)
    v = cv(i); grp = groups{cg(i)};
    row = find(strcmp(D(:, 1), grp));
    if numel(row) ~= 1, error('deriveSimSet: group %s not found once in %s', grp, src_cfg), end
    src = D(row, :);
    grid = eval(regexprep(char(string(src{col('Wind-Speed')})), '^<[^>]*>', ''));   % the group's own speeds, e.g. '<!URef>11:18'
    if ~any(grid == v), error('deriveSimSet: group %s has no %g m/s in %s', grp, v, src_cfg), end
    r = [src cell(1, numel(add))];
    r{1} = sprintf('%s-v%g', grp, v);
    % the source's NTM wind file for this group and speed, by the name AMPoWS gave it: the Wind-Type
    % with ':' -> '_' (e.g. 'NTM:k3' -> 'NTM_k3_URef-8_...'), so groups of a multi-seed set stay apart
    bts = dir(fullfile(src_wind, sprintf('%s_URef-%g_*.bts', strrep(src{col('Wind-Type')}, ':', '_'), v)));
    if numel(bts) ~= 1, error('deriveSimSet: no unique .bts for %s at %g m/s in %s', grp, v, src_wind), end
    % AMPoWS prefixes the set's wind dir and sprintf's URef and seed into the name: relative path, no fields
    r{col('Wind-Type')} = ['BTS:' relpath(fullfile(set_dir, strrep(C{11, 2}, './', '')), fullfile(src_wind, bts.name)) '%.0s%.0s'];
    r{col('Wind-Speed')} = num2str(v);
    r{col('Seed')} = num2str(1000 + v);
    if isfield(o, 'TMax'), r{col('Duration')} = num2str(o.TMax); end
    for j = 1:numel(hdr)
        x = src{j};
        if ischar(x) && startsWith(x, '<URef>[')   % per-speed vector over the source grid
            e = eval(extractAfter(x, '<URef>'));
            if numel(e) ~= numel(grid), error('deriveSimSet: column %s does not match the speeds of group %s', hdr{j}, grp), end
            r{j} = num2str(e(grid == v));
        end
    end
    if ~isa(o.infile, 'function_handle'), infl = o.infile;
    elseif nargin(o.infile) == 1, infl = o.infile(v);
    else, infl = o.infile(v, grp);
    end
    [~, inn, ine] = fileparts(infl);
    copied = fullfile(ctrl_dir, [inn ine]);
    if ~exist(copied, 'file'), copyfile(infl, ctrl_dir)
    elseif ~strcmp(fileread(copied), fileread(infl))
        error('deriveSimSet:sameName', 'deriveSimSet: two different files with the name %s, next to the DLL or as infile of several cases', [inn ine])
    end
    r{end - numel(add) + 1} = ['"' fullfile('..', 'ctrl', [dn de]) '"'];
    r{end - numel(add) + 2} = ['"' fullfile('..', 'ctrl', [inn ine]) '"'];
    if isfield(o, 'servodyn')
        f = fieldnames(o.servodyn);
        for k = 1:numel(f), r{end - numel(add) + 2 + k} = num2str(o.servodyn.(f{k})); end
    end
    rows(i, :) = r;
end
cfg_file = fullfile(set_dir, 'openFAST_config.xlsx');
nomiss = @(X) cellfun(@(x) ifmissing(x), X, 'UniformOutput', false);
writecell(nomiss(C), cfg_file, 'Sheet', 'config')
writecell(nomiss([hdr_new; rows]), cfg_file, 'Sheet', 'DLC_List')
writelines([sprintf("created: %s", string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss'))); ...
    "derived from: " + string(src_dir); "controller: " + string([dn de]) + " sha256 " + sha256(o.dll)], ...
    fullfile(set_dir, 'provenance.txt'))

checkSimSetConfig(cfg_file)
openFAST_preprocessor(cfg_file, getenv('OPENFAST'), getenv('TURBSIM'));
S.set_dir = set_dir; S.sim_dir = fullfile(set_dir, sim_rel); S.ctrl_dir = ctrl_dir;
S.cases = arrayfun(@(v, g) fullfile(S.sim_dir, sprintf('%s-v%g_maininput.fst', groups{g}, v)), cv, cg, 'UniformOutput', false);
S.case_v = cv; S.case_group = groups(cg);
for i = 1:numel(S.cases)
    if ~exist(S.cases{i}, 'file'), error('deriveSimSet: AMPoWS did not write %s', S.cases{i}), end
end
if o.run, runSimSets({S}, o.jobs); end
end

function r = relpath(from_dir, to_file)
a = strsplit(char(java.io.File(from_dir).getCanonicalPath()), filesep);
b = strsplit(char(java.io.File(to_file).getCanonicalPath()), filesep);
n = 0;
while n < min(numel(a), numel(b)) && strcmp(a{n+1}, b{n+1}), n = n + 1; end
r = strjoin([repmat({'..'}, 1, numel(a) - n) b(n+1:end)], '/');
end

function x = ifmissing(x)
if isempty(x) || (~ischar(x) && ~isstring(x) && all(ismissing(x))), x = ''; end
end

function s = sha256(file)
if ispc, cmd = ['certutil -hashfile "' file '" SHA256']; else, cmd = ['sha256sum "' file '"']; end
[st, out] = system(cmd);
s = regexp(out, '\<[0-9a-fA-F]{64}\>', 'match', 'once');
if st || isempty(s), s = 'unknown'; end
end
