function f= deriveROSCOConfig(src, dst_dir, name, ov)
% Copy of a ROSCO DISCON.IN with parameters replaced: ov is a struct, field = parameter name as in
% the file (the word after "!"), value = scalar or row vector. Writes dst_dir/<name>.IN; the
% performance file (PerfFileName, relative to src) is referred to by its absolute path. Errors if a
% field is not found exactly once.
L= splitlines(fileread(src));
keys= fieldnames(ov);
hit= zeros(size(keys));
for i= 1:numel(L)
    tok= regexp(L{i}, '^(.*?)(\s*!\s*)(\w+)(.*)$', 'tokens', 'once');
    if isempty(tok), continue, end
    k= find(strcmp(keys, tok{3}));
    if strcmp(tok{3}, 'PerfFileName')
        pf= regexp(tok{1}, '"([^"]*)"', 'tokens', 'once');
        L{i}= sprintf('"%s"%s%s%s', fullfile(fileparts(src), pf{1}), tok{2}, tok{3}, tok{4});
    end
    if isempty(k), continue, end
    hit(k)= hit(k) + 1;
    L{i}= sprintf('%-20s%s%s%s', strjoin(compose('%.10g', ov.(keys{k})), ' '), tok{2}, tok{3}, tok{4});
end
if any(hit ~= 1)
    error('deriveROSCOConfig: parameters not found exactly once: %s', strjoin(keys(hit ~= 1), ', '))
end
if ~exist(dst_dir, 'dir'), mkdir(dst_dir); end
f= fullfile(dst_dir, [name '.IN']);
fid= fopen(f, 'w');
fprintf(fid, '%s\n', L{:});
fclose(fid);
end
