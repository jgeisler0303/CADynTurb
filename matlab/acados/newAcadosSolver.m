function solver= newAcadosSolver(problem, varargin)
% Builds an acados solver, also again under the same name in the same MATLAB session. Use it instead of AcadosOcpSolver and
% AcadosSimSolver.
%
% problem   AcadosOcp, AcadosMultiphaseOcp or AcadosSim with a name (problem.name)
% varargin  optional struct with creation options of acados
%
% Windows cannot overwrite the DLL of a solver while it is loaded, and MATLAB keeps it loaded with the mex functions, even after
% the solver is deleted. So the previous solver of this name is deleted here, also if it is still in a variable, and its mex
% functions are cleared. The order matters: clear mex alone leaves a solver whose DLL is gone.
persistent built
if isa(problem, 'AcadosSim')
    create= @AcadosSimSolver; kind= 'sim'; mex_names= strcat('acados_sim_', {'create', 'free', 'set'});
else
    create= @AcadosOcpSolver; kind= 'ocp'; mex_names= strcat('acados_mex_', {'create', 'free', 'solve', 'set', 'custom_update', 'get_zoRO_Pk'});
end
key= [kind '_' problem.name];
if ispc
    if isfield(built, key)
        old= built.(key).Handle;
        if ~isempty(old) && isvalid(old), delete(old), end
    end
    mex_names= strcat(mex_names, '_', problem.name);
    clear(mex_names{:})
end
solver= create(problem, varargin{:});
if ispc, built.(key)= matlab.lang.WeakReference(solver); end
end
