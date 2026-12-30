% Unit tests for ocpLimit with ocpBuild and ocpSolve, run with runtests('matlab/tests/test_ocpLimit.m')

%% a hard limit is kept
[def, clean]= ocpTestIntegrator('hard');
def= ocpLimit(def, 'z', [-1 0.5]);
tr= run_ocp(def, 0);
assert(tr.status == 0 && abs(max(tr.x) - 0.5) < 1e-5)

%% a linear soft limit is kept if its weight exceeds the gain, and exceeded otherwise
% the cost is -z per second, so exceeding the limit of a state with scale 1 gains 1 per second and unit
[def, clean]= ocpTestIntegrator('soft1');
tr= run_ocp(ocpLimit(def, 'z', [-1 0.5], 3), 0);
assert(tr.status == 0 && abs(max(tr.x) - 0.5) < 1e-4)
[def, clean2]= ocpTestIntegrator('soft2');
tr= run_ocp(ocpLimit(def, 'z', [-1 0.5], 0.3), 0);
assert(tr.status == 0 && abs(max(tr.x) - 1.5) < 1e-4)   % then back, because of the cost at the last node

%% a quadratic soft limit is exceeded by gain/(2*weight)
[def, clean]= ocpTestIntegrator('soft3');
def= ocpLimit(def, 'z', [-1 0.5], [0 4]);
tr= run_ocp(def, 0.5);
assert(tr.status == 0 && abs(tr.x(10) - (0.5 + 1/(2*4))) < 1e-3)

%% a hard and a soft limit on one signal
[def, clean]= ocpTestIntegrator('both');
def= ocpLimit(ocpLimit(def, 'z', [-1 0.5], 0.3), 'z', [-1 0.8]);
tr= run_ocp(def, 0);
assert(tr.status == 0 && abs(max(tr.x) - 0.8) < 1e-5)

%% limit of an output, one side open
[def, clean]= ocpTestIntegrator('output');
def.outputs.twice= 2*def.model.x;
tr= run_ocp(ocpLimit(def, 'twice', [-inf 0.8]), 0);
assert(tr.status == 0 && abs(max(tr.x) - 0.4) < 1e-5)

%% soft limit of an input
[def, clean]= ocpTestIntegrator('input');
def.limits= def.limits([]);
def= ocpLimit(ocpLimit(def, 'u', [-1 1]), 'u', [-0.2 0.2], 100);
tr= run_ocp(def, 0);
assert(tr.status == 0 && abs(max(tr.u) - 0.2) < 1e-4)   % also in the first step

%% positions and scales of the limits
[def, clean]= ocpTestIntegrator('pos');
def.outputs.a= def.model.x + def.model.u; def.outputs.b= 3*def.model.x;
def.scale.x= 2;
def= ocpLimit(ocpLimit(def, 'a', [-inf 4]), 'z', [-1 0.8], 1);
def= ocpLimit(ocpLimit(def, 'b', [-6 5], 1), 'z', [-1 0.6]);
[~, sc]= ocpBuild(def);
L= sc.limits;
assert(isequal({L.name}, {'u', 'a', 'z', 'b', 'z'}) && isequal({L.type}, {'u', 'h', 'h', 'h', 'x'}) && isequal([L.soft], logical([0 0 1 1 0])))
assert(isequal([L.index], [1 1 2 3 1]) && isequal({L.index_e}, {[], [], 1, 2, 1}) && isequal([L.scale], [1 4 2 6 2]))
b= sc.bounds_s;
assert(b.uh(1)*4 == 4 && b.uh(2)*2 == 0.8 && b.lh(3)*6 == -6 && b.ubx(1)*2 == 0.6)

%% help function
function tr= run_ocp(def, x0)
[solver, sc]= ocpBuild(def);
tr= ocpSolve(solver, sc, x0, def.p_values);
end
