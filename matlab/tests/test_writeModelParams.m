% Unit tests for writeModelParams against the reader of the controller DLL (simulator/enmpc/enmpc_config.hpp), run with
% runtests('matlab/tests/test_writeModelParams.m'). Needs g++.
d= tempname; mkdir(d); clean= onCleanup(@() rmdir(d, 's'));
exe= fullfile(d, 'rd');
[st, txt]= system(sprintf('g++ -std=c++17 -O1 -o "%s" "%s"', exe, fullfile(getenv('CADYNTURB_DIR'), 'simulator', 'enmpc', 'test_enmpc_config.cpp')));
assert(st == 0, '%s', txt)
P= struct('a', pi, 'tiny', -realmin*3, 'v', [1/3 -2/3 0 1e-17], 'M', [1 2; 3 4; 5 6]/7, 'flag', true, 'name', 'some text  with spaces', 'skip', {{1}});
f= writeModelParams(P, d, fieldnames(P), 'a.txt');
read= @(f, spec) system(sprintf('"%s" "%s" %s', exe, f, spec));

%% numbers, matrix, logical value and text are read back exactly
[st, out]= read(f, 'a:s tiny:s v:v M:m3x2 flag:s name:t');
assert(st == 0, '%s', out)
L= splitlines(strtrim(out));
val= @(l) cellfun(@hex2num_c, regexp(l, '(?<= )\S+', 'match'));
assert(isequal(val(L{1}), pi) && isequal(val(L{2}), P.tiny) && isequal(val(L{3}), P.v) && isequal(val(L{4}), P.M(:)') && isequal(val(L{5}), 1))
assert(strcmp(L{6}, 'name|some text  with spaces|') && ~contains(fileread(f), 'skip'))
assert(~isfile(fullfile(d, 'params_config.mat')), 'only for params.txt')

%% default file name also saves params_config.mat
writeModelParams(P, d, {'a', 'M'});
S= load(fullfile(d, 'params_config.mat'));
assert(isfile(fullfile(d, 'params.txt')) && isequal(S.p_, struct('a', pi, 'M', P.M)))

%% errors: text of two lines, empty text; reader: wrong size, missing entry
for t= {sprintf('a\nb'), ''}
    failed= false; try, writeModelParams(struct('s', t{1}), d, {'s'}, 'b.txt'); catch, failed= true; end
    assert(failed)
end
[st, out]= read(f, 'M:m2x3'); assert(st == 2 && contains(out, '3x2'))
[st, out]= read(f, 'nothing:s'); assert(st == 2 && contains(out, 'missing'))

%% help function
function x= hex2num_c(s)
% number in C's %a format, exact
t= regexp(s, '^(-?)0x([01])\.?([0-9a-f]*)p([+-]\d+)$', 'tokens', 'once');
m= hex2dec(t{2}); if ~isempty(t{3}), m= m + hex2dec(t{3})/16^numel(t{3}); end
x= m*pow2(str2double(t{4})); if ~isempty(t{1}), x= -x; end
end
