function setupCADynTurb(acados_wanted)
arguments
    acados_wanted = false;
end

if acados_wanted
    already_setup = strcmp(getenv('CADYNTURB_SETUP'), 'SUCCESS_WITH_ACADOS');
else
    already_setup = startsWith(getenv('CADYNTURB_SETUP'), 'SUCCESS');
end
if already_setup, return, end

%% check path
CADynTurb_dir= fileparts(fileparts(mfilename('fullpath')));
assignin('base', 'CADynTurb_dir', CADynTurb_dir)

if any(CADynTurb_dir>127) || any(CADynTurb_dir==' ')
    error('The path of your CADynTurb installation contains ASCII characters >127 or spaces. This is currently not supported.')
end

addpath(fullfile(CADynTurb_dir, 'matlab'))
addpath(fullfile(CADynTurb_dir, 'matlab', 'setup'))

%% Try to load the environment variables to determine which ones are missing
try
    my_configCADynTurb
catch e
end

checkMatlabLib
check_installGit(CADynTurb_dir)
check_installRepositories(CADynTurb_dir)
check_installMaxima(CADynTurb_dir)
check_installCompiler(CADynTurb_dir)
check_installAeroDyn_Driver(CADynTurb_dir)
check_installEigen3(CADynTurb_dir)
if isempty(getenv('ACADOS_INSTALL_DIR')) && isfolder(externalDir('acados', 'lib')) % submodule already built
    setenv('ACADOS_INSTALL_DIR', externalDir('acados'))
end
if acados_wanted
    check_installAcados(CADynTurb_dir)
end

%% reload the now hopefully complete environment variables
try
    my_configCADynTurb
catch e
end
setenv('cagem_path', externalDir('CADyn', 'gen', 'cagem.mac'))
mc = mex.getCompilerConfigurations('C++', 'Selected');
setenv('CPP', mc.Details.CompilerExecutable)
set_path

%% Install OpenFAST for the reference simulations
make_ref_sims= false;
if ~strcmp(getenv('NO_REF_SIM'), 'true')
    setenv('CADYNTURB_DIR', CADynTurb_dir)
    if ~isfolder(refSimSetDir('5MW-standard'))
        fprintf(['The examples and the scripts in the folder "model" compare with reference simulations of the NREL 5 MW turbine.' newline ...
            'For these you will also need the OpenFAST turbine simulation program.' newline ...
            'In the following you will have the opportunity to download or install this program.' newline ...
            'If you never want to use reference simulations, please set the environment variable "NO_REF_SIM" to "true" in the file "my_configCADynTurb".' newline])
        make_ref_sims= askYesNo('Do you want to proceed with the process to generate reference simulations.', true);
        if make_ref_sims
            setenv('OPENFAST', check_installOpenFAST(CADynTurb_dir))
            setenv('TURBSIM', check_installTurbSim(CADynTurb_dir))
        end
    end
end

setMexCompiler

% the following call needs CPP environment and full path
check_installDISCONmex(CADynTurb_dir)

if ~isempty(getenv('ACADOS_INSTALL_DIR'))
    if ~ispc
        % the following is necessary to make the dynamic linker search for libs in the
        % current directory because MATLAB doesn't pass the LD_LIBRARY_PATH
        % correctly
        Rpath= ['-Wl,--disable-new-dtags,-rpath,\$ORIGIN,-rpath,' getenv('ACADOS_INSTALL_DIR') '/lib'];
        if ~contains(getenv('LDFLAGS'), Rpath)
            setenv('ACADOS_MEX_FLAGS', ['LDFLAGS=$LDFLAGS ' Rpath])
            % this doesn't seem to work:
            setenv('LDFLAGS', [getenv('LDFLAGS') ' ' Rpath])
            % apparently, this gets copied into new mex-files, but it doesnt
            % take immediate effect
            % it makes the libraries next to the mex-file and in the current folder findable
            setenv('LD_RUN_PATH', ['$ORIGIN:.:' getenv('ACADOS_INSTALL_DIR') '/lib'])
        end

        % We don't need to run env.sh, its purpose is already fulfilled by the
        % previous setups
        setenv('ENV_RUN', 'true')
    else
        acados_env_variables_windows
    end
end

setenv('CADYNTURB_DIR', CADynTurb_dir)

if make_ref_sims
    makeRefSimSet(fullfile(CADynTurb_dir, 'ref_sim', 'openFAST_config_standard.xlsx'), '5MW-standard', 'Jobs', 4)
end

if acados_wanted
    setenv('CADYNTURB_SETUP', 'SUCCESS_WITH_ACADOS')
else
    setenv('CADYNTURB_SETUP', 'SUCCESS')
end
