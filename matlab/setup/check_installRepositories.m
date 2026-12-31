function check_installRepositories(CADynTurb_dir)
% The repositories that CADynTurb uses are submodules in the folder external (acados: see check_installAcados).
% Fetches the missing ones and reports those with another version than the one that belongs to this CADynTurb.
s= submoduleStatus(CADynTurb_dir);
s= s(~strcmp({s.path}, 'external/acados'));

missing= s(cellfun(@isempty, {s.actual}));
if ~isempty(missing)
    fprintf('The following repositories are needed in the folder "external" of CADynTurb:\n')
    fprintf('  %s\n', missing.path);
    [~, names]= cellfun(@fileparts, {s.path}, 'UniformOutput', false);
    old= names(cellfun(@(n) isfolder(fullfile(CADynTurb_dir, '..', n)), names));
    if ~isempty(old)
        fprintf(['Earlier versions of CADynTurb used copies next to the folder of CADynTurb. You still have: %s.\n' ...
            'They are not used any more and stay unchanged. If you have no changes of your own in them, you can delete them.\n'], strjoin(old, ', '))
    end
    cmd= ['submodule update --init --recursive ' strjoin({missing.path}, ' ')];
    if ~askYesNo('Do you want to have them fetched automatically?', true)
        error('Please run "git %s" in the folder of CADynTurb. Use of CADynTurb cannot continue before this requirement is met.', cmd)
    end
    st= systemGit(sprintf('-C "%s" %s', CADynTurb_dir, cmd), true);
    if st, error('Fetching the repositories failed, see the messages of git above.'), end
end

other= s(~cellfun(@isempty, {s.actual}) & ~strcmp({s.actual}, {s.expected}));
for i= 1:numel(other)
    warning('CADynTurb:submoduleVersion', ['"%s" has the version %s, but %s belongs to this version of CADynTurb. ' ...
        'If this is not intended (e.g. after an update of CADynTurb), run in the folder of CADynTurb:\n  git submodule update --init --recursive %s'], ...
        other(i).path, other(i).actual(1:8), other(i).expected(1:8), other(i).path)
end
end
