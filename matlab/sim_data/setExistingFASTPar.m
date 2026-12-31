function data= setExistingFASTPar(data, label, value)
% SetFASTPar for parameters that must exist in the input file: SetFASTPar itself only prints a message and adds the parameter, so
% that a keyword of another OpenFAST version would have no effect.
if ~any(strcmpi(data.Label, label))
    error('setExistingFASTPar:unknown', 'The input file has no parameter "%s". CADynTurb needs input files for OpenFAST 5.0.', label)
end
data= SetFASTPar(data, label, value);
end
