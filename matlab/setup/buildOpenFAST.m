function build_dir = buildOpenFAST(CADynTurb_dir)
% Clone OpenFAST v5.0.1 next to CADynTurb and build OpenFAST, TurbSim, the AeroDyn driver and the DISCON controller (Linux only).
% Returns the build folder, or '' if the user stops because of too little memory. The callers verify the programs.
build_dir = '';
[res, msg] = system('grep MemTotal /proc/meminfo');
tokens = regexp(msg, '(\d+)', 'match');
if res~=0 || isempty(tokens)
    warning('Could not determine your RAM. You could be in trouble compiling OpenFAST.');
elseif str2double(tokens{1}) < 15 * 1024^2
    if ~askYesNo('It seems you have less than 16GB of RAM. You will probably have trouble to compile OpenFAST, MATLAB may crash. Do you want to continue?', false)
        return
    end
end

checks = {'git --version', 'cmake --version', 'gfortran --version', 'g++ --version', 'dpkg -s libblas-dev', 'dpkg -s liblapack-dev'};
missing = false;
for i = 1:numel(checks)
    [res, ~] = system(['env -u LD_LIBRARY_PATH ' checks{i}]);   % cmake does not start with MATLAB's libraries
    missing = missing || res~=0;
end
if missing
    fprintf('Installing prerequisites for building OpenFAST... ')
    system([
        'env -u LD_LIBRARY_PATH x-terminal-emulator -e ', ...
        'bash -lc "sudo apt update && sudo apt install git cmake libblas-dev liblapack-dev gfortran g++"'
    ]);
    fprintf('Done.\n')
end

% its own folder, because an existing clone may have another version
src_dir = fullfile(CADynTurb_dir, '..', 'OpenFAST_v5.0.1');
if ~exist(fullfile(src_dir, '.git'), 'dir')
    fprintf('Cloning openfast repository ... ')
    system(['git clone --depth 1 -b v5.0.1 https://github.com/OpenFAST/openfast.git "' src_dir '"']);
    fprintf('Done.\n')
end

fprintf('Starting build process ... ')
old_dir = pwd;
cleanupObj = onCleanup(@() cd(old_dir));
build_dir = fullfile(src_dir, 'build');
[~, ~] = mkdir(build_dir);
cd(build_dir);
system('env -u LD_LIBRARY_PATH cmake -DDOUBLE_PRECISION=ON ..');
system('env -u LD_LIBRARY_PATH make openfast turbsim aerodyn_driver -j4');

discon_dir = fullfile(src_dir, 'share', 'discon', 'build');
[~, ~] = mkdir(discon_dir);
cd(discon_dir);
system('env -u LD_LIBRARY_PATH cmake ..');
system('env -u LD_LIBRARY_PATH make');
fprintf('Done.\n')
end
