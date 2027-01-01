% Test of the MPC controller DLL (compileENMPC_DISCON, collectENMPCParams, loadENMPCLog, simulator/DISCON_ENMPC.cpp) with a small
% MPC and the Kalman filter of the model T1_est, both generated in a temporary folder. Run with
% runtests('matlab/tests/test_compileENMPC_DISCON.m'). Needs Maxima and a C++ compiler.
repo= getenv('CADYNTURB_DIR');
d= tempname; mkdir(d)
old_dir= pwd;
cleaner= onCleanup(@() cellfun(@feval, {@() cd(old_dir), @() rmdir(d, 's')}));
ekf_dir= fullfile(d, 'T1_est');
[param, ~, tw_sid, bd_sid]= FAST2CADynTurb(fullfile(repo, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst'), {[1 -2]}, 1);
genCode(fullfile(repo, 'model', 'T1_est', 'T1_est.mac'), ekf_dir, {'_direct.hpp', '_param.hpp', 'model_indices.m', 'model_parameters.m'}, param, tw_sid, bd_sid, [0 1])
copyfile(fullfile(repo, 'model', 'T1_est', 'T1_est_ekf_config.m'), ekf_dir)
cd(ekf_dir), makeEKFMexSource('T1_est'), cd(old_dir)
[def, ~, g]= ocpTestMPC('mpcdll', fullfile(d, 'ocp'));
[solver, sc]= ocpBuild(def);
B= compileENMPC_DISCON(fullfile(d, 'dll'), def.code_dir, def.name, ekf_dir, 'T1_est');
ekf= struct('dir', ekf_dir, 'name', 'T1_est', 'param', param, 'Q0', diag([1e-6 1e-3 1e-6 1e-6]), 'R0', diag([1e-3 1e-3]), 'q_wind', 1e-3);
set= struct('nlp_max_iter', 50, 'lambda_E', 0);
write= @(P, name) writeModelParams(P, d, fieldnames(P), name);
x0= [0.2; 42000; -0.12; 0; 1.2];

% closed loop for 20 s, its measurements for the tests without closed loop
P= collectENMPCParams(B, sc, ekf, setfield(set, 'log_file', fullfile(d, 'run')));
[x, ~, M]= ocpTestClosedLoop(disconController(B.dll, 0.01, write(P, 'enmpc.txt')), g, @(t) 15, x0, 20);
[L, calls]= loadENMPCLog(fullfile(d, 'run'));
csv= fullfile(d, 'in.csv');
writelines(["t,gen_speed,tow_acc,pitch_meas,Tgen_meas,wind_meas"; compose('%.17g,%.17g,%.17g,%.17g,%.17g,%.17g', ...
    [[M.t]; [M.gen_speed]; [M.tow_fa_acc]; [M.pitch]; [M.Tgen]; [M.vwind]]')], csv)
exe= fullfile(d, 'test_enmpc_dll');
if ispc, exe= [exe '.exe']; call= 'call '; lib= '-static'; else, call= ''; lib= '-ldl'; end   % call: cmd removes the first and last quotation mark
[st, txt]= system(sprintf('g++ -std=c++17 -O1 -I"%s" -o "%s" "%s" %s', fullfile(repo, 'simulator'), exe, fullfile(repo, 'simulator', 'enmpc', 'test_enmpc_dll.cpp'), lib));
assert(st == 0, '%s', txt)
replay= @(cfg, out, n) system(sprintf('%s"%s" replay "%s" "%s" "%s" "%s" %d 2>&1', call, exe, B.dll, cfg, csv, fullfile(d, out), n));
n= 300;   % 3 s
result= @(out) readmatrix(fullfile(d, out));
[st, txt]= replay(write(rmfield(P, 'log_file'), 'a.txt'), 'a.csv', n); assert(st == 0, '%s', txt)
A= result('a.csv');

%% closed loop: all solutions converged, speed and power near rated
assert(numel(L.t) == 200 && all(L.status == 0 & ~L.fallback) && numel(calls.t) == 2000, 'status %s', mat2str(unique(L.status)))
om= x(g.idx.phi_rot_d, end); Tgen= x(g.idx.Tgen, end);
assert(abs(om - 1.25) < 0.05 && abs(97*Tgen*om/5.3e6 - 1) < 0.05, 'end: %g rad/s, %g Nm', om, Tgen)
assert(all(L.vwind > 5 & L.vwind < 25) && L.vwind(1) == 15, 'the filter starts with the measured wind')
assert(max(abs(L.x0(g.idx.phi_rot_d, :) - x(g.idx.phi_rot_d, 1:10:2000))) < 0.02, 'rotor speed of the filter')

%% mpcController gives the same commands with the same states
est= struct('init', @(m) 0, 'step', @(s, m) logged(s, m, L, g.idx));
c= mpcController(solver, sc, struct('lambda_E', 0, 'estimator', est));
s= c.init(M(1)); cmd= zeros(2, 500);
for k= 1:500, [u, s]= c.step(s, M(k)); cmd(:, k)= [u.Tgen; u.pitch]; end
e= max(abs(cmd - [calls.Tgen_out(1:500); calls.pitch_out(1:500)]), [], 2);
assert(e(1) < 0.1 && e(2) < 1e-6, 'difference %g Nm, %g rad', e)

%% start values, delay and time shift of the commands
assert(max(abs(A(1, 2:3) - [42000 0.12])) < 1e-9)
Q= rmfield(P, 'log_file'); Q.out_lead= 1; replay(write(Q, 'b.txt'), 'b.csv', n);
D= result('b.csv'); assert(max(abs(D(1:end-1, 2:3) - A(2:end, 2:3)), [], 'all') < 1e-9, 'one time step earlier')
Q= rmfield(P, 'log_file'); Q.act0= [40000 0.1]; replay(write(Q, 'b.txt'), 'b.csv', 5);
D= result('b.csv'); assert(max(abs(D(1, 2:3) - [40000 0.1])) < 1e-9)
om0= M(1).gen_speed/97; Q.start_omega= om0*[0.8 1.2]; Q.start_Tgen= [20000 30000]; replay(write(Q, 'b.txt'), 'b.csv', 5);
D= result('b.csv'); assert(abs(D(1, 2) - 40000) < 1e-9, 'act0 has priority')
Q= rmfield(Q, 'act0'); replay(write(Q, 'b.txt'), 'b.csv', 5);
D= result('b.csv'); assert(max(abs(D(1, 2:3) - [25000 0.12])) < 1e-6, 'start torque from the rotor speed')
Q.start_omega= om0*[0.5 0.9]; replay(write(Q, 'b.txt'), 'b.csv', 5);
D= result('b.csv'); assert(abs(D(1, 2) - 30000) < 1e-9, 'limited to the curve')
Q= rmfield(P, 'log_file'); Q.cmd_delay= 0.05; replay(write(Q, 'b.txt'), 'b.csv', n);
D= result('b.csv'); assert(max(abs(D(1:6, 2:3) - [42000 0.12]), [], 'all') < 1e-9 && ~isequal(D(7:20, 2:3), A(7:20, 2:3)))

%% a changed weight, wind prediction and table act without compiling again
f= {'w_pitch_rate', 100; 'wind_decay_time', 5};
for i= 1:2
    Q= rmfield(P, 'log_file'); Q.(f{i, 1})= f{i, 2};
    if i == 2, Q.log_file= fullfile(d, 'pred'); end
    [st, txt]= replay(write(Q, 'b.txt'), 'b.csv', n); assert(st == 0, '%s', txt)
    D= result('b.csv'); assert(max(abs(D(:, 3) - A(:, 3))) > 1e-5, '%s has no effect', f{i, 1})
end
L1= loadENMPCLog(fullfile(d, 'pred')); t_N= sc.t(end);
assert(max(abs(L1.v_end - (L1.vwind_mean + (L1.vwind - L1.vwind_mean)*exp(-t_N/5)))) < 1e-9)
T= struct('omega', [0.5; 1.5], 'v_mean', [5 25], 'v', {{[0 40], [0 40]}}, 'lamE', {{[1 1; 1 1]*0.8, [1 1; 1 1]*0.2}});
Q= collectENMPCParams(B, sc, ekf, struct('nlp_max_iter', 50, 'lambda_E', T, 'log_file', fullfile(d, 'table')));
[st, txt]= replay(write(Q, 'b.txt'), 'b.csv', n); assert(st == 0, '%s', txt)
L1= loadENMPCLog(fullfile(d, 'table'));
assert(max(abs(L1.lambda_E - (0.8 - 0.6*(L1.vwind_mean - 5)/20))) < 1e-9)

%% a second simulation in the same process gives the same result
[st, txt]= system(sprintf('%s"%s" reload "%s" "%s" "%s" 500 2>&1', call, exe, B.dll, write(rmfield(P, 'log_file'), 'a.txt'), csv));
assert(st == 0, '%s', txt)

%% the DLL does not accept a file that does not fit
Q= {setfield(P, 'codegen_tag', 't0'), 'codegen tag'; setfield(P, 'mpc_p', P.mpc_p(1:end-1)), 'mpc_p'; rmfield(P, 'ekf_Q0'), 'ekf_Q0'; rmfield(P, 'lambda_E'), 'lambda_E'
    setfield(P, 'mpc_x_names', strrep(P.mpc_x_names, 'tow_fa_d', 'x')), 'state'; rmfield(P, 'Rrot'), 'EKF model parameters'};
for i= 1:size(Q, 1)
    [st, txt]= replay(write(Q{i, 1}, 'b.txt'), 'b.csv', 5);
    assert(st == 1 && contains(txt, Q{i, 2}), '%s: %s', Q{i, 2}, txt)
end

%% missing, unknown and duplicate parameters
ids= {};
for h= {@() collectENMPCParams(B, sc, ekf, struct('nlp_max_iter', 1)), @() collectENMPCParams(B, sc, setfield(ekf, 'param', rmfield(param, 'Rrot')), set), ...
        @() collectENMPCParams(B, sc, ekf, setfield(set, 'nothing', 1)), @() collectENMPCParams(B, sc, setfield(ekf, 'Q0', NaN(4)), set), ...
        @() collectENMPCParams(B, setfield(sc, 'p_added', [sc.p_added {'Rrot'}]), ekf, set)}
    try, h{1}(); ids{end+1}= ''; catch e, ids{end+1}= extractAfter(e.identifier, ':'); end %#ok<SAGROW>
end
assert(isequal(ids, {'missing', 'missing', 'unknown', 'missing', 'twice'}), '%s', strjoin(ids, ' '))

%% DLL with inflow observer; without its functions, inflow states are not accepted
v= casadi.SX.sym('v'); om= casadi.SX.sym('om'); th= casadi.SX.sym('th'); vt= casadi.SX.sym('vt');
o.targets= casadi.Function('enmpc_obs_targets', {v, om, th, vt}, {[v; om]/10, [1; 2]});
o.inf_x0= casadi.Function('enmpc_inf_x0', {v, om, th}, {[v; om]/10});
B2= compileENMPC_DISCON(fullfile(d, 'dll_obs'), def.code_dir, def.name, ekf_dir, 'T1_est', struct('observer', o, 'native', false));
assert(isfile(B2.dll) && ~strcmp(B2.tag, B.tag) && B2.tag(1) == 't')
[st, txt]= system(sprintf('%s"%s" replay "%s" "%s" "%s" "%s" 50 2>&1', call, exe, B2.dll, write(setfield(rmfield(P, 'log_file'), 'codegen_tag', B2.tag), 'b.txt'), csv, fullfile(d, 'b.csv')));
assert(st == 0, '%s', txt)

%% help function
function [m, s]= logged(s, m, L, idx)
% the states of the DLL's filter
i= round(m.t/0.1) + 1;
if abs(m.t - L.t(min(i, end))) < 1e-6
    for n= {'tow_fa', 'tow_fa_d', 'phi_rot_d'}, m.(n{1})= L.x0(idx.(n{1}), i); end
    m.vwind= L.vwind(i);
end
end
