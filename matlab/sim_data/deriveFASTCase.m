function C= deriveFASTCase(fst_src, out_dir, opts)
% Copy of an OpenFAST case with changed inputs, written to out_dir; the source (e.g. a pinned
% reference set) is only read.
%
% fst_src   main input file of the source case
% out_dir   directory for the new main input file, its modified module files and all outputs
% opts      .external  true: ServoDyn PCMode = VSContrl = 4 (pitch and torque from the caller)
%           .add_out   struct, module name -> cellstr of output channels appended to that module's
%                      OutList if missing; modules 'ED', 'SrvD', 'AD', 'IfW'
%           .TMax      simulation length (s); default: the source's
%           .set       struct, module name -> struct of input key -> value (char), set in that
%                      module's file, e.g. set.AD.DBEMT_Mod = '2'; modules as add_out; for keys that
%                      are no field names (PreCone(1)) a cell array {key, value; ...} instead;
%                      module 'FST' sets keys of the main file (e.g. DT, NumCrctn)
%
% Only the main file and the modules that change are copied; every quoted path in a copied file
% that names an existing file relative to its source directory becomes absolute, so unchanged
% modules and data (blades, airfoils, wind, DLL) are used in place.
%
% Returns C.fst (new main input file), C.root (output root name with path), C.GenEff (-, ServoDyn),
% C.dt (s), C.TMax (s), C.files (copied files).
if nargin < 3, opts= struct(); end
if ~isfield(opts, 'external'), opts.external= false; end
if ~isfield(opts, 'add_out'), opts.add_out= struct(); end
if ~isfield(opts, 'set'), opts.set= struct(); end
if ~exist(out_dir, 'dir'), mkdir(out_dir), end
[src_dir, name]= fileparts(fst_src);
keys= struct('ED', 'EDFile', 'IfW', 'InflowFile', 'AD', 'AeroFile', 'SrvD', 'ServoFile');
lines= readlines(fst_src);
C.files= {};
mods= fieldnames(keys);
for i= 1:numel(mods)
    m= mods{i};
    li= find(contains(lines, keys.(m)), 1);
    f= regexp(lines(li), '"([^"]*)"', 'tokens', 'once');
    f_src= abs_path(src_dir, f{1});
    change= isfield(opts.add_out, m) || isfield(opts.set, m) || (strcmp(m, 'SrvD') && opts.external);
    if change
        ml= absolutize(readlines(f_src), fileparts(f_src));
        if isfield(opts.add_out, m), ml= add_outputs(ml, opts.add_out.(m)); end
        if isfield(opts.set, m)
            kv= opts.set.(m);
            if isstruct(kv), kv= [fieldnames(kv) struct2cell(kv)]; end
            for k= 1:size(kv, 1)
                ml= set_value(ml, kv{k, 1}, kv{k, 2});
            end
        end
        if strcmp(m, 'SrvD') && opts.external
            ml= set_value(ml, 'PCMode', '4');
            ml= set_value(ml, 'VSContrl', '4');
        end
        [~, fn, fe]= fileparts(f_src);
        f_new= fullfile(out_dir, [name '_' fn fe]);
        writelines(ml, f_new);
        C.files{end+1}= f_new;
        lines(li)= replace(lines(li), ['"' f{1} '"'], ['"' f_new '"']);
    end
    if strcmp(m, 'SrvD')
        C.GenEff= str2double(get_value(readlines(f_src), 'GenEff'))/100;
    end
end
lines= absolutize(lines, src_dir);
if isfield(opts.set, 'FST')
    kv= opts.set.FST;
    if isstruct(kv), kv= [fieldnames(kv) struct2cell(kv)]; end
    for k= 1:size(kv, 1), lines= set_value(lines, kv{k, 1}, kv{k, 2}); end
end
if isfield(opts, 'TMax'), lines= set_value(lines, 'TMax', num2str(opts.TMax, 10)); end
C.TMax= str2double(get_value(lines, 'TMax'));
C.dt= str2double(get_value(lines, 'DT'));
C.fst= fullfile(out_dir, [name '.fst']);
writelines(lines, C.fst);
C.files= [{C.fst} C.files];
C.root= fullfile(out_dir, name);
end

function p= abs_path(d, f)
if startsWith(f, '/'), p= f; else, p= char(java.io.File(fullfile(d, f)).getCanonicalPath()); end
end

function lines= absolutize(lines, d)
for i= 1:numel(lines)
    toks= regexp(lines(i), '"([^"]*)"', 'tokens');
    for k= 1:numel(toks)
        t= toks{k}{1};
        if isempty(t) || startsWith(t, '/'), continue, end
        cand= fullfile(d, t);
        if isfile(cand)
            lines(i)= replace(lines(i), ['"' t '"'], ['"' abs_path(d, t) '"']);
        end
    end
end
end

function v= get_value(lines, key)
for i= 1:numel(lines)
    t= split(strtrim(lines(i)));
    if numel(t) >= 2 && t(2) == key, v= t(1); return, end
end
error('deriveFASTCase: key %s not found', key)
end

function lines= set_value(lines, key, val)
% value in the first column of the line whose second token is key
for i= 1:numel(lines)
    t= split(strtrim(lines(i)));
    if numel(t) >= 2 && t(2) == key
        lines(i)= sprintf('%12s   %s', val, strjoin(t(2:end), ' '));
        return
    end
end
error('deriveFASTCase: key %s not found', key)
end

function lines= add_outputs(lines, ch)
io= find(contains(lines, 'OutList') & ~startsWith(strtrim(lines), '"'), 1);
ie= io - 1 + find(startsWith(lines(io:end), 'END'), 1);
present= regexp(strjoin(lines(io:ie), newline), '"(\w+)"', 'tokens');
present= cellfun(@(c) c{1}, present, 'UniformOutput', false);
new= setdiff(ch, present, 'stable');
lines= [lines(1:ie-1); string(strcat('"', new(:), '"')); lines(ie:end)];
end
