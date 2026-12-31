function g= genAcadosModel(mac_file, model_dir, fst_file, param_fun, tower_modes, blade_modes)
% Generates a CADynTurb model for acados (if needed) and creates its CasADi expressions.
%
% mac_file    model definition; <name>_acados_external.m must be in the same folder
% model_dir   folder for the generated code and the parameters (params.mat)
% fst_file    OpenFAST model from which the parameters are extracted
% param_fun   function param= param_fun(param) that adds data not contained in the OpenFAST model, or []
% tower_modes, blade_modes   see FAST2CADynTurb
%
% The parameters are extracted again if the OpenFAST main file, the extraction functions or the modes have changed, the
% code is generated again if the model, its external, the parameters or CADyn are newer.
%
% g.model             AcadosModel in physical units (implicit form)
% g.x_names, g.u_names, g.idx   names of the states and inputs, index of each state
% g.info              expressions of the external and of the model outputs
% g.param             parameters
% g.parameter_names, g.p_idx, g.p_values   parameter vector: names, indices of each parameter, values
% g.p_of(param)       parameter vector for other parameters
[src_dir, name]= fileparts(mac_file);
if ~isfolder(model_dir), mkdir(model_dir), end
params_file= fullfile(model_dir, 'params.mat');
s= struct();
if isfile(params_file) && ~recompile(params_file, {which('FAST2CADynTurb'), which('FASTStructureSID'), fst_file})
    s= load(params_file);
end
if ~isfield(s, 'tower_modes') || ~isequal(s.tower_modes, tower_modes) || ~isequal(s.blade_modes, blade_modes)
    s= struct('tower_modes', {tower_modes}, 'blade_modes', {blade_modes});
    [s.param, ~, s.tw_sid, s.bd_sid]= FAST2CADynTurb(fst_file, tower_modes, blade_modes);
    save(params_file, '-struct', 's')
end
param= s.param;
if ~isfield(param, 'vwind'), param.vwind= 0; end
if ~isempty(param_fun), param= param_fun(param); end

files= {'model_indices.m', 'model_parameters.m', '_acados.m'};
targets= fullfile(model_dir, {'model_indices.m', 'model_parameters.m', [name '_acados.m']});
if any(cellfun(@(f) recompile(f, {mac_file, fullfile(src_dir, [name '_acados_external.m']), params_file, newestFile(externalDir('CADyn', 'gen'))}), targets))
    % genCode keeps existing files
    for f= targets, if isfile(f{1}), delete(f{1}), end, end
    genCode(mac_file, model_dir, files, param, s.tw_sid, s.bd_sid, [0 1]);
    rehash
end
addpath(model_dir)
[g.parameter_names, g.u_names]= read_names(model_dir);
acados_model= str2func([name '_acados']);
[g.model, idx_name, g.info]= acados_model(param);
g.x_names= idx_name.name(:)';
g.idx= idx_name.idx;
g.param= param;
[g.p_values, first]= acados_params(g.parameter_names, param);
for i= 1:numel(first)
    n= g.parameter_names{i};
    g.p_idx.(n)= first(i) + (0:numel(param.(n)) - 1);
end
parameter_names= g.parameter_names;
g.p_of= @(prm) acados_params(parameter_names, prm);
end

function [p_names, u_names]= read_names(model_dir)
parameter_names= {}; input_names= {};
run(fullfile(model_dir, 'model_parameters.m'))
run(fullfile(model_dir, 'model_indices.m'))
p_names= parameter_names(:); u_names= input_names(:)';
end
