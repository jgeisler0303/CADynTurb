addpath(CADynTurb_dir)
addpath(fullfile(CADynTurb_dir, 'matlab/gen'))
addpath(fullfile(CADynTurb_dir, 'matlab/plot'))
addpath(fullfile(CADynTurb_dir, 'matlab/sim_data'))
addpath(fullfile(CADynTurb_dir, 'matlab/simulation'))
addpath(fullfile(CADynTurb_dir, 'matlab/lin_model'))
addpath(fullfile(CADynTurb_dir, 'matlab/acados'))
addpath(fullfile(CADynTurb_dir, 'matlab/ocp'))
addpath(fullfile(CADynTurb_dir, 'matlab/ocp/cost'))
addpath(fullfile(CADynTurb_dir, 'matlab/mpc'))
addpath(fullfile(CADynTurb_dir, 'matlab/observer'))
addpath(fullfile(CADynTurb_dir, 'matlab/aerodyn'))
addpath(fullfile(CADynTurb_dir, 'matlab/dyninflow'))
addpath(fullfile(CADynTurb_dir, 'matlab/postprocessing'))

addpath(externalDir('matlab-toolbox', 'FAST2MATLAB'))
addpath(externalDir('matlab-toolbox', 'MATLAB2FAST'))
addpath(externalDir('matlab-toolbox', 'Utilities'))
addpath(externalDir('matlab-toolbox', 'Utilities', 'compatibility'))
addpath(externalDir('AMPoWS', 'Matlab', 'pre_processing'))
addpath(externalDir('FEMBeam'))
addpath(externalDir('CADyn', 'gen'))
addpath(externalDir('CADynM', 'toolbox'))
addpath(externalDir('CADynM', 'toolbox', 'utils'))
addpath(externalDir('MAMaS', 'toolbox'))

if ~isempty(getenv('ACADOS_INSTALL_DIR'))
    addpath(fullfile(getenv('ACADOS_INSTALL_DIR'), 'examples', 'acados_matlab_octave', 'getting_started'))
    addpath(fullfile(getenv('ACADOS_INSTALL_DIR'), 'interfaces/acados_matlab_octave'));
    addpath(fullfile(getenv('ACADOS_INSTALL_DIR'), 'external/casadi-matlab'))
    
    % depricated in new acados
    % addpath(fullfile(getenv('ACADOS_INSTALL_DIR'), 'interfaces/acados_matlab_octave/acados_template_mex'));
end
