% Unit test for deriveROSCOConfig; run with runtests('matlab/tests/test_deriveROSCOConfig.m'). A minimal DISCON.IN-style file.
d= tempname; mkdir(d);
src= fullfile(d, 'DISCON.IN');
fid= fopen(src, 'w');
fprintf(fid, '%s\n', '! Controller parameter input file', '"Cp_Ct_Cq.txt"      ! PerfFileName - performance file', ...
    '0                   ! TD_Mode         - tower damper', '34.64286            ! VS_MinOMSpd		- Minimum generator speed [rad/s]', ...
    '0.0 0.0             ! FA_KI           - gains');
fclose(fid);

%% Replaces named parameters (scalars and vectors) and makes the performance file absolute
f= deriveROSCOConfig(src, fullfile(d, 'out'), 'case1', struct('VS_MinOMSpd', 70.16, 'FA_KI', [0.04 1]));
L= splitlines(fileread(f));
assert(startsWith(L{4}, '70.16 ') && contains(L{4}, '! VS_MinOMSpd'), 'VS_MinOMSpd line: %s', L{4})
assert(startsWith(L{5}, '0.04 1 ') && contains(L{5}, '! FA_KI'), 'FA_KI line: %s', L{5})
assert(contains(L{2}, ['"' fullfile(d, 'Cp_Ct_Cq.txt') '"']), 'PerfFileName line: %s', L{2})
assert(strcmp(L{3}, '0                   ! TD_Mode         - tower damper'), 'untouched line changed')

%% Errors on a parameter that is not in the file
msg= '';
try, deriveROSCOConfig(src, fullfile(d, 'out'), 'case2', struct('NoSuchParam', 1)); catch e, msg= e.message; end
assert(contains(msg, 'NoSuchParam'), 'missing parameter accepted: %s', msg)
