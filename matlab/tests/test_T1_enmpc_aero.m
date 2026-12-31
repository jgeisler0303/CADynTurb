% Unit tests for T1_enmpc_aero, run with runtests('matlab/tests/test_T1_enmpc_aero.m'). AeroDyn is replaced by a function that
% returns the number of its calls as coefficient.
root= fileparts(fileparts(fileparts(which('genAcadosModel'))));
d= tempname; mkdir(d)
old_path= addpath(fullfile(root, 'model', 'T1_enmpc'));
clean= onCleanup(@() cellfun(@feval, {@() path(old_path), @() rmdir(d, 's')}));
f= fopen(fullfile(d, 'dynInflowQS.m'), 'w');
fprintf(f, 'function Q= dynInflowQS(~, LAM, TH, ~)\npersistent n\nif isempty(n), n= 0; end\nn= n + 1;\n');
fprintf(f, 'Q= struct(''LAM'', LAM, ''TH'', TH, ''cq'', n./LAM(:).*ones(1, numel(TH)), ''ct'', n*ones(numel(LAM), numel(TH)));\nend\n');
fclose(f);
addpath(d), clear dynInflowQS
copyfile(fullfile(root, '5MW_Baseline'), fullfile(d, '5MW_Baseline'))
fst= fullfile(d, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst');
calls= @() round(T1_enmpc_aero(struct(), fst, d).aero_ct.value(end));

%% the stored coefficients are used until the turbine or the grid changes
assert(calls() == 1 && calls() == 1)
p= T1_enmpc_aero(struct('rho', 1), fst, d);
assert(p.rho == 1 && max(abs(p.aero_cp.value(:) - 1)) < 1e-12)

ad= fullfile(d, '5MW_Baseline', 'NRELOffshrBsline5MW_Onshore_AeroDyn15.dat');
txt= fileread(ad); new= regexprep(txt, '[\d.]+(\s+AirDens)', '1.1$1');
assert(~strcmp(txt, new))
f= fopen(ad, 'w'); fwrite(f, new); fclose(f);
assert(calls() == 2 && calls() == 2)

file= fullfile(d, 'aero.mat');
s= load(file); s.pitch_deg= s.pitch_deg(1:end-1); save(file, '-struct', 's')
assert(calls() == 3 && calls() == 3)

s= rmfield(load(file), 'turbine'); save(file, '-struct', 's')   % not known for which turbine
assert(calls() == 4)
