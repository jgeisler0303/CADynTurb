% Unit tests for disconController with the 5 MW baseline controller, run with runtests('matlab/tests/test_disconController.m').
% The closed loop with a model is in test_simulateController.
dll= fullfile(getenv('CADYNTURB_DIR'), '5MW_Baseline', 'DISCON.dll');
meas= @(t, om_gen, pitch) struct('t', t, 'vwind', 8, 'Tgen', 20e3, 'pitch', pitch, 'rot_speed', om_gen/97, 'gen_speed', om_gen);

%% below rated: torque proportional to the square of the generator speed, pitch 0
c= disconController(dll, 0.01);
[cmd, info]= run_steps(c, meas, 100, 0, 300);
assert(abs(cmd.Tgen/(2.332287*100^2) - 1) < 1e-3 && cmd.pitch == 0 && info.status == 1)

%% the controller starts with the measured pitch angle
c= disconController(dll, 0.01);
cmd= run_steps(c, meas, 122.9, [0.2 0.2 0.2], 1);
assert(abs(cmd.pitch - 0.2) < 0.01, 'pitch %g', cmd.pitch)

%% a second controller replaces the first, closing twice is no error
c= disconController(dll, 0.01); c.init(meas(0, 100, 0)); c.init(meas(0, 100, 0)); c.close(); c.close()

%% files that do not exist
for f= {@() disconController('nothing.dll', 0.01), @() disconController(dll, 0.01, 'nothing.in')}
    failed= false; try, f{1}(); catch, failed= true; end
    assert(failed)
end

%% help function
function [cmd, info]= run_steps(c, meas, om, pitch, n)
clean= onCleanup(c.close);
s= c.init(meas(0, om, pitch));
for i= 1:n, [cmd, s, info]= c.step(s, meas((i-1)*0.01, om, pitch)); end
end
