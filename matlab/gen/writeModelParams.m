function param_file = writeModelParams(param, target_dir, parameter_names, file_name)
% Writes model parameters or controller settings to a text file that the generated models, the standalone simulator and the
% controller DLLs read. Format: name and values; every further row of a matrix on a line of its own.
%
% param            struct with the values: numbers, logical values (written as 1 or 0) and text (one line). Others are left out
% target_dir       folder of the file
% parameter_names  names to be written, default: those of the model in target_dir (model_parameters.m)
% file_name        default params.txt. Only then the values are also saved in params_config.mat
if ~exist('parameter_names', 'var') || isempty(parameter_names)
    run(fullfile(target_dir, 'model_parameters.m'))
end
if ~exist('file_name', 'var'), file_name= 'params.txt'; end

param_file = fullfile(target_dir, file_name);
fid= fopen(param_file, 'w');
if fid < 0, error('writeModelParams: cannot write "%s"', param_file), end
closer= onCleanup(@() fclose(fid));
for i= 1:length(parameter_names)
    v= param.(parameter_names{i});
    if ischar(v) || isstring(v)
        v= char(v);
        if size(v, 1) ~= 1 || any(v == newline), error('writeModelParams: the text %s must be one line and not empty', parameter_names{i}), end
        fprintf(fid, '%s %s\n', parameter_names{i}, v);
        continue
    end
    if islogical(v), param.(parameter_names{i})= double(v); elseif ~isnumeric(v), continue; end
    fprintf(fid, '%s ', parameter_names{i});
    for row= 1:size(param.(parameter_names{i}), 1)
        for col= 1:size(param.(parameter_names{i}), 2)
            fprintf(fid, '%.16e ', param.(parameter_names{i})(row, col));
        end
        fprintf(fid, '\n');
    end
    p_.(parameter_names{i})= param.(parameter_names{i});
end

if strcmp(file_name, 'params.txt'), save(fullfile(target_dir, 'params_config.mat'), 'p_'); end
end