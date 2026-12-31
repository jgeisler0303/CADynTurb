function f= newestFile(folder)
% Path of the file in folder (with subfolders) that was changed last. As dependency in recompile it stands for all files.
d= dir(fullfile(folder, '**', '*'));
d= d(~[d.isdir]);
if isempty(d), error('newestFile: no files in "%s"', folder), end
[~, i]= max([d.datenum]);
f= fullfile(d(i).folder, d(i).name);
end
