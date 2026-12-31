function genCode(mac_file, target_path, files_to_generate, param, tw_sid, bd_sid, reduce_consts, skip_gen)
% make target_path directories up to two levels
dn= fileparts(target_path);
if ~exist(dn, 'dir')
    mkdir(dn);
end
dn= target_path;
if ~exist(dn, 'dir')
    mkdir(dn);
end

if exist('tw_sid', 'var') && ~isempty(tw_sid)
    write_sid_maxima(tw_sid, fullfile(target_path, 'tw_sid'), 'tower', 'last', 1e-5, 1);
end
if exist('bd_sid', 'var') && ~isempty(bd_sid)
    write_sid_maxima(bd_sid, fullfile(target_path, 'bd_sid'), 'blade', 'all', 1e-5, 1);
end
if ~exist('reduce_consts', 'var')
    reduce_consts= 0;
end
if ~exist('skip_gen', 'var')
    skip_gen= [];
end

[~, model_name]= fileparts(mac_file);
mac_file_gen= fullfile(target_path, [model_name '.mac']);
copyfile(mac_file, mac_file_gen)

ext_file_src= strrep(mac_file, '.mac', '_Externals.hpp');
ext_file_gen= fullfile(target_path, [model_name '_Externals.hpp']);
if any(strcmp(files_to_generate, '_direct.hpp')) && recompile(ext_file_gen, {ext_file_src})
    copyfile(ext_file_src, ext_file_gen)
end

acados_ext_file_gen= fullfile(target_path, [model_name '_acados_external.m']);
acados_ext_file_src= strrep(mac_file, '.mac', '_acados_external.m');
if any(strcmp(files_to_generate, '_acados.m')) && recompile(acados_ext_file_gen, {acados_ext_file_src})
    copyfile(acados_ext_file_src, acados_ext_file_gen)
end

% makeCAGEM keeps the files that are newer than the model. They are also outdated if CADyn has changed since.
if isempty(skip_gen)
    cadyn_gen= newestFile(externalDir('CADyn', 'gen'));
    for i= 1:numel(files_to_generate)
        f= files_to_generate{i};
        if startsWith(f, '_'), f= [model_name f]; end %#ok<AGROW>
        f= fullfile(target_path, f);
        if isfile(f) && recompile(f, {cadyn_gen}), delete(f), end
    end
end

makeCAGEM(mac_file_gen, target_path, skip_gen, files_to_generate, reduce_consts)

% CADyn's gentran output wraps statements at clinelen (1000, cadyn_gen_template): harmless in C++,
% a syntax error in MATLAB. Join the wrapped lines of the generated .m files.
for i= 1:numel(files_to_generate)
    f= files_to_generate{i};
    if ~endsWith(f, '.m'), continue, end
    if startsWith(f, '_'), f= [model_name f]; end
    f= fullfile(target_path, f);
    if exist(f, 'file'), joinWrappedLines(f, 900); end
end
end

function joinWrappedLines(file, min_len)
% A line of at least min_len characters that does not end its statement continues on the next line.
L= readlines(file);
out= strings(0, 1);
k= 1;
n_join= 0;
while k <= numel(L)
    s= L(k);
    while strlength(s) >= min_len && ~endsWith(strtrim(s), [";" "," "..."]) && k < numel(L)
        k= k + 1;
        s= s + strtrim(L(k));
        n_join= n_join + 1;
    end
    out(end+1, 1)= s; %#ok<AGROW>
    k= k + 1;
end
if n_join > 0, writelines(out, file); end
end
