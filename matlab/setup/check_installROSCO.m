function R= check_installROSCO(tag, base_dir)
% ROSCO controller library of a fixed release. If missing, it is cloned to base_dir/ROSCO_<tag> and built (needs git,
% cmake and gfortran). Not part of setupCADynTurb: call it when you need ROSCO.
%
% tag       release, default 'v2.10.6'
% base_dir  default: next to the CADynTurb folder, like the other tools
% R         .lib (shared library), .example (DISCON.IN of the NREL 5MW example, see deriveROSCOConfig), .dir, .tag
if nargin < 1 || isempty(tag), tag= 'v2.10.6'; end
if nargin < 2, base_dir= fileparts(fileparts(fileparts(fileparts(mfilename('fullpath'))))); end
R.tag= tag;
R.dir= fullfile(base_dir, ['ROSCO_' tag]);
src_dir= fullfile(R.dir, 'rosco', 'controller');
if ~isfile(fullfile(src_dir, 'CMakeLists.txt'))
    run_cmd(sprintf('git clone -q --depth 1 -b %s https://github.com/NREL/ROSCO.git "%s"', tag, R.dir))
end
build_dir= fullfile(src_dir, 'build');
if ismac, ext= 'dylib'; elseif ispc, ext= 'dll'; else, ext= 'so'; end
R.lib= fullfile(build_dir, ['libdiscon.' ext]);
if ~isfile(R.lib)
    if ~isfolder(build_dir), mkdir(build_dir), end
    % MATLAB's own libraries in LD_LIBRARY_PATH break the system's cmake
    run_cmd(sprintf('cd "%s" && env -u LD_LIBRARY_PATH cmake .. -DCMAKE_BUILD_TYPE=Release > cmake.log 2>&1 && env -u LD_LIBRARY_PATH make -j4 > make.log 2>&1', build_dir))
end
R.example= fullfile(R.dir, 'Examples', 'Test_Cases', 'NREL-5MW', 'DISCON.IN');
if ~isfile(R.lib) || ~isfile(R.example), error('check_installROSCO: %s or %s missing', R.lib, R.example), end
end

function run_cmd(cmd)
[st, out]= system(cmd);
if st, error('check_installROSCO: "%s" failed:\n%s', cmd, out), end
end
