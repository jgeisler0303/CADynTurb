function [st, out]= systemGit(args, echo)
% Runs git with the given arguments; with echo= true its output is also shown.
cmd= ['git ' args];
if ~ispc, cmd= ['env -u LD_LIBRARY_PATH ' cmd]; end   % MATLAB's own libraries break the https access of the system's git
if nargin > 1 && echo
    [st, out]= system(cmd, '-echo');
else
    [st, out]= system(cmd);
end
end
