function set_dir = refSimSetDir(set_name)
% Directory of a reference simulation set: ref_sim/sets/<set_name> in the CADynTurb folder or, if the environment
% variable CADYNTURB_RESULTS_DIR is set, <CADYNTURB_RESULTS_DIR>/ref_sim/<set_name>. The set need not exist.
root = getenv('CADYNTURB_RESULTS_DIR');
if ~isempty(root)
    set_dir = fullfile(root, 'ref_sim', set_name);
else
    cdt_dir = getenv('CADYNTURB_DIR');
    if isempty(cdt_dir), error('CADYNTURB_DIR is not set; run setupCADynTurb first'), end
    set_dir = fullfile(cdt_dir, 'ref_sim', 'sets', set_name);
end
end
