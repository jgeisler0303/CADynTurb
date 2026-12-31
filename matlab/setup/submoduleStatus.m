function s= submoduleStatus(CADynTurb_dir)
% State of the submodules of CADynTurb.
% s(i).path       path relative to CADynTurb, e.g. external/CADyn
% s(i).expected   commit that belongs to this version of CADynTurb
% s(i).actual     commit that is checked out, '' if the submodule was not fetched yet
[st, out]= systemGit(sprintf('-C "%s" ls-files -s external', CADynTurb_dir));
if st
    error(['"%s" is not a git repository. CADynTurb needs git to fetch the repositories in the folder "external". ' ...
        'Please do not use the zip file but\n  git clone --recurse-submodules https://github.com/jgeisler0303/CADynTurb.git'], CADynTurb_dir)
end
t= regexp(out, '160000 (\w+) \d\s+(\S+)', 'tokens');
s= struct('path', {}, 'expected', {}, 'actual', {});
for i= 1:numel(t)
    s(i).expected= t{i}{1}; s(i).path= t{i}{2}; s(i).actual= '';
    d= fullfile(CADynTurb_dir, s(i).path);
    % without its own .git, git would answer for CADynTurb
    if exist(fullfile(d, '.git'), 'file')
        [st, h]= systemGit(sprintf('-C "%s" rev-parse HEAD', d));
        if ~st, s(i).actual= strtrim(h); end
    end
end
end
