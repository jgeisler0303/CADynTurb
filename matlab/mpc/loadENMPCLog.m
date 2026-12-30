function [ctrl_log, calls]= loadENMPCLog(log_file)
% Reads the log of the controller DLL from compileENMPC_DISCON (entry log_file of collectENMPCParams).
%
% ctrl_log  one value per MPC solution, in the form of simulateController's log: .t, .status, .iterations, .fallback,
%           .max_iter_reached, .time, .wall_time (with filter, s), .vwind, .rot_speed, .vwind_mean, .lambda_E, .v_end (predicted
%           wind at the end of the horizon) as rows and .x0 (start of the MPC, one column per solution), .cmd (torque, pitch and
%           their rates one step later), .ekf_q, .ekf_dq (states of the filter)
% calls     one value per call of the DLL: .t, commands, measurements and computing time .wall_us
%
% A last line that is not complete (simulation aborted) is left out with a warning.
ctrl_log= group(read([log_file '.mpc.csv']));
if nargout > 1, calls= read([log_file '.calls.csv']); end
end

function s= read(f)
if ~isfile(f), error('loadENMPCLog:noFile', 'loadENMPCLog: no file "%s"', f), end
txt= fileread(f);
if isempty(txt) || ~contains(txt, newline), error('loadENMPCLog:empty', 'loadENMPCLog: "%s" is empty', f), end
L= splitlines(txt);
names= strsplit(L{1}, ',');
complete= numel(txt) > 0 && txt(end) == newline;
L= L(2:end-1);   % after the last line break: nothing or an incomplete line
if ~complete, warning('loadENMPCLog:incomplete', 'loadENMPCLog: last line of "%s" is not complete', f), end
if isempty(L), error('loadENMPCLog:empty', 'loadENMPCLog: no entries in "%s"', f), end
x= sscanf(strjoin(L, ','), '%f,');
if numel(x) ~= numel(names)*numel(L), error('loadENMPCLog:format', 'loadENMPCLog: "%s" does not have %d values per line', f, numel(names)), end
x= reshape(x, numel(names), []);
s= cell2struct(num2cell(x, 2), names(:), 1);
end

function g= group(s)
% numbered columns become one matrix
g= struct();
for f= fieldnames(s)'
    t= regexp(f{1}, '^(x0|cmd|ekf_q|ekf_dq)_(\d+)$', 'tokens', 'once');
    if isempty(t), g.(f{1})= s.(f{1}); else, g.(t{1})(str2double(t{2}) + 1, :)= s.(f{1}); end
end
end
