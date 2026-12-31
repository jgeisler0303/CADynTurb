% Unit test for deriveFASTCase; run with runtests('matlab/tests/test_deriveFASTCase.m'). A minimal case: main file, ServoDyn and
% ElastoDyn files with a relative data file and an output list.
d= tempname; src_dir= fullfile(d, 'src'); mkdir(src_dir);
w= @(f, L) writelines(string(L), fullfile(src_dir, f));
w('m.fst', {'------- main', '630           TMax            - Total run time (s)', ...
    '0.01          DT              - Recommended module time step (s)', ...
    '"m_ed.dat"    EDFile          - ElastoDyn', '"m_ifw.dat"   InflowFile      - InflowWind', ...
    '"m_ad.dat"    AeroFile        - AeroDyn', '"m_srvd.dat"  ServoFile       - ServoDyn', '"unknown"     HydroFile       - none'});
w('m_ed.dat', {'------- ED', '"twr.dat"     TwrFile     - tower', '              OutList     - outputs', ...
    '"BlPitch1"                - pitch', '"YawBrTDxp"               - tower top', 'END of input file'});
w('twr.dat', {'tower'});
w('m_ifw.dat', {'------- IfW'});
w('m_ad.dat', {'------- AD', '          2   DBEMT_Mod    - wake model'});
w('m_srvd.dat', {'------- SrvD', '          5   PCMode       - pitch control mode', ...
    '          5   VSContrl     - torque control mode', '       94.4   GenEff       - Generator efficiency (%)', ...
    '"DISCON.dll"  DLL_FileName - controller'});
w('DISCON.dll', {'not a library'});

%% Unchanged case: only the main file is copied; module paths become absolute, values are read
C= deriveFASTCase(fullfile(src_dir, 'm.fst'), fullfile(d, 'out1'));
L= readlines(C.fst);
assert(numel(C.files) == 1 && isfile(C.fst), 'unchanged case copied module files')
assert(contains(L(4), ['"' fullfile(src_dir, 'm_ed.dat') '"']), 'EDFile not absolute: %s', L(4))
assert(contains(L(8), '"unknown"'), 'non-file string changed: %s', L(8))
assert(C.TMax == 630 && C.dt == 0.01 && abs(C.GenEff - 0.944) < 1e-12, 'values read wrongly')
assert(strcmp(C.root, fullfile(d, 'out1', 'm')), 'root: %s', C.root)

%% External control, extra outputs, TMax: ServoDyn and ElastoDyn copied and changed
C= deriveFASTCase(fullfile(src_dir, 'm.fst'), fullfile(d, 'out2'), struct('external', true, 'TMax', 60, ...
    'add_out', struct('ED', {{'YawBrTVxp', 'BlPitch1'}})));
assert(numel(C.files) == 3 && C.TMax == 60, 'files or TMax')
S= readlines(C.files{contains(C.files, 'srvd')});
assert(any(startsWith(strtrim(S), "4   PCMode")) && any(startsWith(strtrim(S), "4   VSContrl")), 'external modes not set')
assert(any(contains(S, ['"' fullfile(src_dir, 'DISCON.dll') '"'])), 'DLL path not absolute')
E= readlines(C.files{contains(C.files, 'ed.dat')});
iE= find(startsWith(E, 'END'));
assert(E(iE - 1) == """YawBrTVxp""" && sum(contains(E, 'BlPitch1')) == 1, 'outputs not appended once before END')
assert(any(contains(E, ['"' fullfile(src_dir, 'twr.dat') '"'])), 'TwrFile not absolute in the copy')
M= readlines(C.fst);
assert(any(contains(M, ['"' C.files{contains(C.files, 'srvd')} '"'])), 'main file does not point at the new ServoDyn file')
assert(isfile(fullfile(src_dir, 'm_srvd.dat')) && contains(fileread(fullfile(src_dir, 'm_srvd.dat')), '5   PCMode'), 'source changed')

%% Module input override (.set): AeroDyn copied with the new value, nothing else changed
C= deriveFASTCase(fullfile(src_dir, 'm.fst'), fullfile(d, 'out3'), struct('set', struct('AD', struct('DBEMT_Mod', '1'))));
assert(numel(C.files) == 2, 'set: files')
A= readlines(C.files{contains(C.files, 'ad.dat')});
assert(any(startsWith(strtrim(A), "1   DBEMT_Mod")) && ~any(startsWith(strtrim(A), "2   DBEMT_Mod")), 'set: DBEMT_Mod not set')

%% Override as key/value cell (keys that are no field names) together with a struct-form module
w('m_ed2.dat', {'------- ED', '       -2.5   PreCone(1)  - cone', '       -2.5   PreCone(2)  - cone', 'True          FlapDOF2    - flap'});
M0= readlines(fullfile(src_dir, 'm.fst')); M0= replace(M0, '"m_ed.dat"', '"m_ed2.dat"'); writelines(M0, fullfile(src_dir, 'm2.fst'));
C= deriveFASTCase(fullfile(src_dir, 'm2.fst'), fullfile(d, 'out4'), struct('set', struct('ED', {{'PreCone(1)', '0'; 'FlapDOF2', 'False'}}, ...
    'AD', struct('DBEMT_Mod', '1'))));
E= readlines(C.files{contains(C.files, 'ed2.dat')});
assert(any(startsWith(strtrim(E), "0   PreCone(1)")) && any(startsWith(strtrim(E), "-2.5   PreCone(2)")), 'cell set: PreCone')
assert(any(startsWith(strtrim(E), "False   FlapDOF2")), 'cell set: FlapDOF2')
A= readlines(C.files{contains(C.files, 'ad.dat')});
assert(any(startsWith(strtrim(A), "1   DBEMT_Mod")), 'cell set: struct module')

%% Main-file override (FST): DT read back, modules untouched
C= deriveFASTCase(fullfile(src_dir, 'm.fst'), fullfile(d, 'out5'), struct('set', struct('FST', struct('DT', '0.005'))));
assert(numel(C.files) == 1 && C.dt == 0.005, 'FST set: DT')
