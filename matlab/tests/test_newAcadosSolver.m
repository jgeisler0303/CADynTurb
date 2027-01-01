% Unit test for newAcadosSolver with an integrator (solvers for OCPs: test_ocpBuild); run with
% runtests('matlab/tests/test_newAcadosSolver.m')
old_dir= pwd; d= tempname; mkdir(d)
cleaner= onCleanup(@() cellfun(@feval, {@() cd(old_dir), @() rmdir(d, 's')}));
cd(d)

%% build again under the same name while the previous integrator still exists: dx/dt = gain*u
s1= build(1);
assert(abs(s1.simulate(0, 1) - 0.1) < 1e-9)
s2= build(2);
assert(abs(s2.simulate(0, 1) - 0.2) < 1e-9)
if ispc, assert(~isvalid(s1) && isvalid(s2)), end
clear s1   % must not harm the new one
assert(abs(s2.simulate(0, 1) - 0.2) < 1e-9)
clear s2   % deleted, its DLL still loaded
s3= build(3);
assert(abs(s3.simulate(0, 1) - 0.3) < 1e-9)

%% help function
function solver= build(gain)
m= AcadosModel(); m.name= 'tst_sim';
m.x= casadi.SX.sym('x'); m.xdot= casadi.SX.sym('xdot'); m.u= casadi.SX.sym('u');
m.f_impl_expr= m.xdot - gain*m.u;
sim= AcadosSim(); sim.model= m; sim.name= m.name;
sim.solver_options.Tsim= 0.1; sim.solver_options.integrator_type= 'IRK';
solver= newAcadosSolver(sim);
end
