function B= compileENMPC_DISCON(out_dir, ocp_dir, ocp_name, ekf_dir, ekf_name, opts)
% Compiles the controller DLL of an economic MPC with Kalman filter (simulator/DISCON_ENMPC.cpp).
%
% out_dir   folder for the DLL and, on Linux, the acados libraries it needs (Windows: they are part of the DLL). It can be
%           moved or copied as a whole. The log of the compiler is in build.log
% ocp_dir   def.code_dir of the OCP built with ocpBuild, ocp_name: def.name
% ekf_dir   folder with the generated code of the estimator model (genCode, makeEKFMexSource), ekf_name: its name, e.g. 'T1_est'
% opts      optional struct
%   .native    optimise for the processor of this computer (default true). false: runs on other computers too, but slower
%   .dll_name  default 'DISCON_ENMPC.so', on Windows 'DISCON_ENMPC.dll'
%   .include_dirs  cell array with further folders for header files that the estimator model includes
%   .observer  for models with the inflow states vi_a and vi_b: struct with the CasADi functions
%                .targets  enmpc_obs_targets(vwind, rotor speed, pitch, tower speed) -> (target values [2], rates [2])
%                .inf_x0   enmpc_inf_x0(vwind, lambda, pitch_deg) -> start values [2]
%
% B.dll     the DLL
% B.tag     checksum of the generated code in the DLL. The DLL only accepts a parameter file with the same tag
%           (collectENMPCParams), so that it cannot be used with the settings of another controller.
o= struct('native', true, 'dll_name', default_name, 'include_dirs', {{}}, 'observer', []);
if nargin > 5, for f= fieldnames(opts)'
    if ~isfield(o, f{1}), error('compileENMPC_DISCON: unknown option "%s"', f{1}), end
    o.(f{1})= opts.(f{1});
end, end
if ~isfolder(out_dir), mkdir(out_dir), end
[~, a]= fileattrib(out_dir); out_dir= a.Name;
src_dir= fullfile(out_dir, 'src'); if ~isfolder(src_dir), mkdir(src_dir), end
root= getenv('CADYNTURB_DIR');
acados= getenv('ACADOS_INSTALL_DIR');
sim_dir= fullfile(root, 'simulator');
gen= fullfile(ocp_dir, 'c_generated_code');
if ~isfile(fullfile(gen, ['acados_solver_' ocp_name '.c'])), error('compileENMPC_DISCON: no generated solver "%s" in %s', ocp_name, gen), end
ekf_files= fullfile(ekf_dir, strcat(ekf_name, {'_direct.hpp', '_param.hpp', '_ekf.hpp'}));
if ~all(isfile(ekf_files)), error('compileENMPC_DISCON: the code of the estimator model %s is not complete in %s', ekf_name, ekf_dir), end
ext= fullfile({ekf_dir, fileparts(ekf_dir), sim_dir}, [ekf_name '_Externals.hpp']);
ekf_files= [ekf_files ext(find(isfile(ext), 1))];

c_src= files_in(gen, '.c');
c_src= c_src(~contains(c_src, {'acados_mex_', 'main_', 'acados_sim_solver_'}));
defs= '';
if ~isempty(o.observer)
    cg= casadi.CodeGenerator('enmpc_obs.c', struct('casadi_int', 'long long'));
    for f= {o.observer.targets, o.observer.inf_x0}
        % sizes of the work arrays in enmpc_controller.hpp
        if f{1}.sz_w() > 4096 || f{1}.sz_iw() > 64, error('compileENMPC_DISCON: %s needs too much working memory', f{1}.name()), end
        cg.add(f{1});
    end
    old= cd(src_dir); c= onCleanup(@() cd(old));
    cg.generate();
    clear c
    c_src{end+1}= fullfile(src_dir, 'enmpc_obs.c');
    defs= '-DENMPC_INFLOW_OBSERVER';
end
B.tag= checksum([c_src(:); files_in(gen, '.h')'; ekf_files(:)]);

log_file= fullfile(out_dir, 'build.log');
if isfile(log_file), delete(log_file), end
inc= sprintf('-I"%s" ', gen, ekf_dir, fileparts(ekf_files{end}), sim_dir, fullfile(sim_dir, 'enmpc'), externalDir('CADyn', 'src'), getenv('EIGEN3'), ...
    fullfile(acados, 'include'), fullfile(acados, 'include', 'blasfeo', 'include'), fullfile(acados, 'include', 'hpipm', 'include'), o.include_dirs{:});
obj_dir= fullfile(out_dir, 'obj'); if ~isfolder(obj_dir), mkdir(obj_dir), end
objs= cell(1, numel(c_src));
for i= 1:numel(c_src)
    [~, n]= fileparts(c_src{i});
    objs{i}= fullfile(obj_dir, sprintf('%s_%d.o', n, i));
    run_cmd(sprintf('gcc -O2 -fPIC -c %s "%s" -o "%s"', inc, c_src{i}, objs{i}), log_file)
end
B.dll= fullfile(out_dir, o.dll_name);
if ispc
    link_windows(B.dll, o.native, sprintf('%s -DOCP_NAME=%s -DOCP_HEADER=acados_solver_%s.h -DEKF_HEADER=%s_ekf.hpp -DCODEGEN_TAG=%s %s', ...
        defs, ocp_name, ocp_name, ekf_name, B.tag, inc), fullfile(sim_dir, 'DISCON_ENMPC.cpp'), objs, fullfile(acados, 'lib'), log_file)
    return
end
libs= {'libacados.so', 'libhpipm.so', 'libblasfeo.so.0', 'libqpOASES_e.so'};
for l= libs, copyfile(fullfile(acados, 'lib', l{1}), out_dir), end
native= ''; if o.native, native= '-march=native'; end
run_cmd(sprintf(['g++ -std=c++17 -O2 %s -DNDEBUG -fno-predictive-commoning -fexceptions -fno-omit-frame-pointer -pthread -fPIC -shared ' ...
    '%s -DOCP_NAME=%s -DOCP_HEADER=acados_solver_%s.h -DEKF_HEADER=%s_ekf.hpp -DCODEGEN_TAG=%s %s "%s" %s -o "%s" -L"%s" ' ...
    '-Wl,--no-as-needed -l:libqpOASES_e.so -l:libblasfeo.so.0 -l:libhpipm.so -l:libacados.so -Wl,--as-needed -lm ' ...
    '-Wl,--disable-new-dtags,-rpath,''$ORIGIN'''], native, defs, ocp_name, ocp_name, ekf_name, B.tag, inc, ...
    fullfile(sim_dir, 'DISCON_ENMPC.cpp'), sprintf('"%s" ', objs{:}), B.dll, out_dir), log_file)

% all acados libraries must be found next to the DLL
[~, txt]= system(sprintf('env -u LD_LIBRARY_PATH ldd "%s"', B.dll));
for l= {'libacados', 'libhpipm', 'libblasfeo', 'libqpOASES'}
    p= regexp(txt, [l{1} '\S*\s*=>\s*(\S+)'], 'tokens', 'once');
    if isempty(p) || ~startsWith(p{1}, out_dir), error('compileENMPC_DISCON: %s is not taken from %s:\n%s', l{1}, out_dir, txt), end
end
end

function link_windows(dll, native, flags, src, objs, lib_dir, log_file)
% acados and the libraries of MinGW are linked statically: the DLL needs nothing but Windows. No AVX in the C++ code:
% gcc does not align the stack for it on Windows (gcc bug 54412), which crashes. The solver libraries choose their code themselves.
opt= ''; if native, opt= '-march=native -mno-avx'; end
rsp= fullfile(fileparts(dll), 'obj', 'link.rsp');   % the command would be too long for cmd
libs= fullfile(lib_dir, {'acados.lib', 'hpipm.lib', 'blasfeo.lib'});
writelines(strrep(string(strcat('"', [objs libs], '"')), '\', '/'), rsp)
run_cmd(sprintf(['g++ -std=c++17 -O2 %s -DNDEBUG -D_USE_MATH_DEFINES -Wa,-mbig-obj -fno-predictive-commoning -fexceptions -fno-omit-frame-pointer ' ...
    '-shared -static %s "%s" @"%s" -o "%s"'], opt, flags, src, strrep(rsp, '\', '/'), dll), log_file)
[st, txt]= system(sprintf('objdump -p "%s"', dll));
needed= regexp(txt, 'DLL Name: (\S+)', 'tokens'); needed= [needed{:}];
bad= needed(~cellfun(@(n) isfile(fullfile(getenv('SystemRoot'), 'System32', n)) || startsWith(n, 'api-ms-win-'), needed));
if st || isempty(needed) || ~isempty(bad), error('compileENMPC_DISCON: %s needs other libraries: %s', dll, strjoin(bad, ', ')), end
end

function n= default_name()
if ispc, n= 'DISCON_ENMPC.dll'; else, n= 'DISCON_ENMPC.so'; end
end

function f= files_in(d, ext)
s= dir(fullfile(d, '**', ['*' ext]));
f= sort(fullfile({s.folder}, {s.name}));
end

function t= checksum(files)
md= java.security.MessageDigest.getInstance('SHA-256');
for i= 1:numel(files)
    fid= fopen(files{i}, 'r'); b= fread(fid, Inf, '*uint8'); fclose(fid);
    md.update(typecast(b, 'int8'));
end
t= lower(reshape(dec2hex(typecast(md.digest(), 'uint8'))', 1, []));
t= ['t' t(1:15)];   % starts with a letter: digits only would be read as a number
end

function run_cmd(cmd, log_file)
[st, txt]= system([cmd ' 2>&1']);
fid= fopen(log_file, 'a'); fprintf(fid, '$ %s\n%s\n', cmd, txt); fclose(fid);
if st, error('compileENMPC_DISCON: command failed, see %s:\n%s\n%s', log_file, cmd, txt), end
end
