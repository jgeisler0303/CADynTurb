%% Demonstration/Test simulation of a model with tower fa, rotational and individual blade DOF using cpp compiled standalone and mex function versions
% ATTENTION: Generating this model will take a very long time (hours)

%% Setup environment
% RUN THE ENTIRE SCRIPT ONCE (F5), NOT THE CELL, OTHERWISE mfilename will not work!
% The rest of this schript is intended to be run cell by cell (Crtl+Enter)

clc
model_dir= fileparts(mfilename('fullpath'));
CADynTurb_dir= fullfile(model_dir, '../..');
addpath(fullfile(CADynTurb_dir, 'matlab'))
setupCADynTurb()

fst_file= fullfile(CADynTurb_dir, '5MW_Baseline/5MW_Land_DLL_WTurb.fst');

model_name= 'T1B1i';
gen_dir= fullfile(model_dir, 'generated');

files_to_generate= {'_direct.hpp', '_param.hpp', 'model_indices.m', 'model_parameters.m'};

if ~exist('TEST_MODE', 'var') || ~TEST_MODE; return; end

%% calculate parameters
cd(model_dir)
if exist('./params.mat', 'file')
    load('params.mat')
else
    [param, ~, tw_sid, bd_sid]= FAST2CADynTurb(fst_file, {[1 -2]}, 1);
    save('params', 'param', 'tw_sid', 'bd_sid')
end

%% generate and compile all source code
cd(model_dir)
genCode([model_name '.mac'], gen_dir, files_to_generate, param, tw_sid, bd_sid);
writeModelParams(param, gen_dir);
compileModel(model_name, model_dir, gen_dir, files_to_generate)

%% compare stand-alone simulator with OpenFAST
cd(gen_dir)
% fast_file= fullfile(refSimSetDir('5MW-standard'), 'sim', 'impulse_URef-13_maininput.fst');
% wind_dir= '';
% 
% [~, base_file]= fileparts(fast_file);
% sim_file= fullfile(gen_dir, [strrep(base_file, '_maininput', '') '.outb']);

sim_dir= fullfile(refSimSetDir('5MW-standard'), 'sim');
wind_dir= fullfile(refSimSetDir('5MW-standard'), 'wind');

ref_sims= get_ref_sims(sim_dir, '1p2*_maininput.outb');
v= 13;
i= find(ref_sims.vv==13)';
fast_file= strrep(ref_sims.files{i}, '.outb', '.fst');

[~, base_file]= fileparts(fast_file);
sim_file= fullfile(gen_dir, [strrep(base_file, '_maininput', '') '.outb']);

d_sim= sim_standalone(fullfile(gen_dir, ['sim_' model_name]), fast_file, sim_file, '-a 0.99');

d_FAST= loadData(fast_file);

% plot_timeseries_cmp(d_FAST, d_sim, {'RAWS', 'BlPitchC1', 'LSSTipPxa', 'YawBrTDxp', {'RootMxb1' 'RootMxb2' 'RootMxb3'}, {'RootMyb1' 'RootMyb2' 'RootMyb3'}})
plot_timeseries_cmp(d_FAST, d_sim, {'RAWS', 'RootMxb1' 'RootMxb2' 'RootMxb3', 'RootMyb1' 'RootMyb2' 'RootMyb3'})
