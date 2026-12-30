function ref = getRefSimSet(set_name, file_pattern)
% Find the simulations of a reference set made by makeRefSimSet (location: refSimSetDir).
%
% set_name      name of the set
% file_pattern  files to list, e.g. '1p2*_maininput.fst'
%
% ref.set_dir, ref.sim_dir     directories of the set and of its simulations
% ref.files, ref.vv, ref.yaw   files with wind speed and yaw angle, as get_ref_sims
arguments
    set_name (1,:) char
    file_pattern (1,:) char = '*_maininput.outb'
end

ref.set_dir = refSimSetDir(set_name);
if ~exist(ref.set_dir, 'dir')
    error('Reference set "%s" not found; create it with makeRefSimSet', ref.set_dir);
end
sim_rel = readcell(fullfile(ref.set_dir, 'openFAST_config.xlsx'), 'Sheet', 'config', 'Range', 'B10');
ref.sim_dir = fullfile(ref.set_dir, sim_rel{1});

s = get_ref_sims(ref.sim_dir, file_pattern);
ref.files = s.files;
ref.vv = s.vv;
ref.yaw = s.yaw;
end
