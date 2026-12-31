function checkSimSetConfig(cfg_file)
% Error if a column of an AMPoWS configuration names a parameter that none of its template files contains. AMPoWS ignores such
% columns, e.g. keywords of another OpenFAST version. The paths in the configuration are relative to its folder.
C= readcell(cfg_file, 'Sheet', 'config');
H= readcell(cfg_file, 'Sheet', 'DLC_List', 'Range', '1:1');
H= H(cellfun(@ischar, H));
H= H(find(strcmp(H, 'Seperator'), 1)+1:end);   % AMPoWS spells it like this; its own columns are before it
d= fileparts(cfg_file);
txt= '';
for i= 1:size(C, 1)
    for f= C(i, cellfun(@ischar, C(i, :)))
        file= fullfile(d, f{1});
        if isfile(file) && ~endsWith(file, '.xlsx'), txt= [txt newline fileread(file)]; end %#ok<AGROW>
    end
end
for f= dir(fullfile(d, '*', '*.fst'))', txt= [txt newline fileread(fullfile(f.folder, f.name))]; end %#ok<AGROW>
words= lower(regexp(txt, '\S+', 'match'));
bad= H(~ismember(lower(H), words));
if ~isempty(bad)
    error('checkSimSetConfig:unknown', ['The columns %s of "%s" are not in the input files of the turbine and would have no effect. ' ...
        'CADynTurb needs keywords of OpenFAST 5.0, e.g. DBEMT_Mod for WakeMod and UA_Mod with AoA34 for AFAeroMod.'], strjoin(bad, ', '), cfg_file)
end
end
