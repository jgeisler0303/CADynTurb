classdef solver_with_failure < handle
    % Solver for the tests of mpcController that reports a failure (status 4) at its n-th solution
    properties
        solver
        n
        i= 0
    end
    methods
        function o= solver_with_failure(solver, n), o.solver= solver; o.n= n; end
        function reset(o), o.solver.reset(); end
        function set(o, varargin), o.solver.set(varargin{:}); end
        function solve(o), o.i= o.i + 1; o.solver.solve(); end
        function v= get(o, name)
            v= o.solver.get(name);
            if strcmp(name, 'status') && o.i == o.n, v= 4; end
        end
    end
end
