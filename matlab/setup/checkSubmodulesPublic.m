function checkSubmodulesPublic(CADynTurb_dir)
% To be run before CADynTurb is published: error if the commit of a submodule cannot be fetched from its public address.
% Needs internet access.
if nargin < 1, CADynTurb_dir= fileparts(fileparts(fileparts(mfilename('fullpath')))); end
s= submoduleStatus(CADynTurb_dir);
tmp= tempname; mkdir(tmp); c= onCleanup(@() rmdir(tmp, 's'));
systemGit(sprintf('init -q --bare "%s"', tmp));
bad= {};
for i= 1:numel(s)
    [~, url]= systemGit(sprintf('config -f "%s" submodule.%s.url', fullfile(CADynTurb_dir, '.gitmodules'), s(i).path));
    st= systemGit(sprintf('-C "%s" fetch -q --depth 1 --filter=tree:0 "%s" %s', tmp, strtrim(url), s(i).expected));
    if st, bad{end+1}= sprintf('%s %s', s(i).path, s(i).expected); end %#ok<AGROW>
end
if ~isempty(bad), error('Not public, push these commits first:\n%s', strjoin(bad, newline)), end
fprintf('All %d submodule commits are public.\n', numel(s))
end
