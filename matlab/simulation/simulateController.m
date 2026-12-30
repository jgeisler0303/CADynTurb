function [d_out, ctrl_log]= simulateController(model, controller, d_in, param, opts)
% Closed-loop simulation of a controller with a mex model (<model>_mex, as in run_simulation).
%
% model       model name, e.g. 'T1'; the generated model must be on the path. Models with torque and pitch inputs only
% controller  struct with
%     .dt                                  time step (s), must be the time step of d_in
%     .init(meas) -> state                 called once with the first measurements
%     .step(state, meas) -> [cmd, state, info]   called before every step; cmd.Tgen (Nm) and cmd.pitch (rad, positive
%                                          to feather; one value or one per blade) are held during the step
%     .close()                             optional, called at the end, also after an error
%   meas: t (s), vwind (rotor average, m/s), Tgen (Nm) and pitch (rad) of the last step, rot_speed and gen_speed (rad/s),
%   and all states and outputs of the model by name
%   info: struct for the log, e.g. status, iterations, time, predicted trajectory; [] = no entry in this step
% d_in        tscollection with OpenFAST channels (loadData): wind for the whole run, torque, pitch and states for the
%             start; its later torque and pitch values are not used
% param       model parameters; with param.GenEff (-) the result also has the electrical power GenPwr
% opts        integrator options, see run_simulation
%
% d_out       tscollection with OpenFAST channels
% ctrl_log    .t and one field per field of info: row vector for numbers, cell for everything else
if nargin < 5, opts= []; end
[d_out, ~, ~, ~, ~, ~, ~, ~, ~, ~, ctrl_log]= run_simulation(model, d_in, param, opts, [], 0, [], [], [], [], [], controller);
end
