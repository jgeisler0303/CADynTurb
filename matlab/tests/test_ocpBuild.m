% Unit tests for ocpModelDef, ocpInputsToStates, ocpAddFilterState, ocpAddParameter, ocpBuild, ocpSolve and
% ocpPlotTrajectories, run with runtests('matlab/tests/test_ocpBuild.m')

%% inputs as states: rate limited, limits of the former input still valid
[def, clean]= ocpTestIntegrator('rates');
def= ocpInputsToStates(def, 2);
assert(isequal(def.x_names, {'z', 'u'}) && isequal(def.u_names, {'d_u'}))
tr= run_ocp(def, [0; 0]);
assert(tr.status == 0 && all(abs(diff(tr.x(2, :))) <= 2*0.1 + 1e-6) && abs(max(tr.x(2, :)) - 1) < 1e-5)

%% filter state: step response
[def, clean]= ocpTestIntegrator('filter');
def= ocpAddFilterState(def, 'uf', def.model.u, 0.5, 1);
tr= run_ocp(def, [0; 0]);
i= 1:20;   % the last input has nearly no effect on the cost
assert(tr.status == 0 && all(abs(tr.x(2, i) - (1 - exp(-tr.t(i)/0.5))) < 1e-4))

%% a parameter changes the solution without a new build
[def, clean]= ocpTestIntegrator('param');
[def, w]= ocpAddParameter(def, 'w', 1);
def= ocpAddCost(def, 'effort', w*def.model.u^2);
[solver, sc]= ocpBuild(def);
p= def.p_values; p(def.p_idx.w)= 10;
tr1= ocpSolve(solver, sc, 0, def.p_values); tr2= ocpSolve(solver, sc, 0, p);
assert(tr1.status == 0 && tr2.status == 0)
% -z + w*u^2: u = (time left)/(2*w)
assert(abs(tr2.u(1) - 2/(2*10)) < 0.01 && tr1.u(1) > 0.9)

%% build again under the same name while the previous solver still exists
[def, clean]= ocpTestIntegrator('again');
[solver, sc]= ocpBuild(def);
tr1= ocpSolve(solver, sc, 0, def.p_values);
def= ocpLimit(def, 'z', [-inf 1]);
[solver2, sc]= ocpBuild(def);
tr2= ocpSolve(solver2, sc, 0, def.p_values);
i= 16;   % 1.5 s; the last input has nearly no effect on the cost
assert(tr1.status == 0 && tr2.status == 0 && abs(tr1.x(i) - 1.5) < 1e-4 && abs(tr2.x(i) - 1) < 1e-4, '%g %g', tr1.x(i), tr2.x(i))
if ispc, assert(~isvalid(solver) && isvalid(solver2)), end
clear solver   % must not harm the new solver
tr2= ocpSolve(solver2, sc, 0, def.p_values);
assert(tr2.status == 0)
[~, sc]= ocpBuild(def);   % solver deleted at once, its DLL still loaded
[~, sc]= ocpBuild(def);

%% errors: missing or zero scale, unknown name, wrong weight, second limit of the same kind
[def, clean]= ocpTestIntegrator('err');
d= def; d.scale.x= NaN; assert(strcmp(error_of(@() ocpBuild(d)), 'ocpBuild:scale'))
d= def; d.scale.u= 0; assert(strcmp(error_of(@() ocpBuild(d)), 'ocpBuild:scale'))
d= def; d.outputs.o= d.model.x; d= ocpLimit(d, 'o', [-inf 0]); assert(strcmp(error_of(@() ocpBuild(d)), 'ocpBuild:scale'))
for f= {@() ocpLimit(def, 'nothing', [0 1]), @() ocpLimit(def, 'z', [1 0]), @() ocpLimit(def, 'z', [0 1], -1), @() ocpLimit(def, 'u', [0 1])}
    failed= false; try, f{1}(); catch, failed= true; end
    assert(failed)
end

%% missing scale of a turbine state is reported with its name
[g, s, code_dir]= ocpTestTurbine();
clean= onCleanup(@() rmdir(code_dir, 's'));
s2= OcpSettings();
for n= {'P_scale', 'T_horizon', 'dt', 'nlp_max_iter', 'nlp_tol', 'qp_tol', 'reg_epsilon'}, s2= s2.add(n{1}, s.get(n{1}), '-', 'numerical', 'test'); end
def= ocpModelDef(g, s2, 'noscale', code_dir);
try, ocpBuild(def); msg= ''; catch e, msg= e.message; end
assert(contains(msg, 'phi_rot_d') && contains(msg, 'dtheta'))
assert(isfield(def.outputs, 'P_gen') && isfield(def.outputs, 'P_aero') && ~isfield(def.outputs, 'tow_acc'))

%% plot
t= struct('t', 0:3, 'x', [0:3; 3:-1:0], 'u', 1:3, 'y', 2:5, 'x_names', {{'a', 'b'}}, 'u_names', {{'u'}}, 'y_names', {{'y'}});
fig= ocpPlotTrajectories({t, t}, {'one', 'two'}, struct('name', {'a', 'u', 'y'}, 'factor', 1, 'label', {'a', 'u', 'y'}), [], 'Visible', 'off');
n= numel(findobj(fig, 'Type', 'axes'));
close(fig)
assert(n == 3)

%% help functions
function tr= run_ocp(def, x0)
[solver, sc]= ocpBuild(def);
tr= ocpSolve(solver, sc, x0, def.p_values);
end

function id= error_of(f)
id= '';
try, f(); catch e, id= e.identifier; end
end
