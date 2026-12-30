% Unit tests for the tower and blade SIDs of FASTStructureSID against the ElastoDyn input (distributed properties
% with ElastoDyn's adjustment factors) and against ElastoDyn's own mass summary (data/5MW_Land.ED.sum).
% Run with runtests('matlab/tests/test_FASTStructureSID.m').

repo= fileparts(fileparts(fileparts(mfilename('fullpath'))));
fst_file= fullfile(repo, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst');
[tw_sid, bd_sid, ed]= FASTStructureSID(fst_file, {[1 2]}, [1 2]);
p= struct();
for c= {{tw_sid, 'tower', 'last'}, {bd_sid, 'blade', 'all'}}
    tname= [tempname '.m'];
    write_sid_maxima(c{1}{1}, tname, c{1}{2}, c{1}{3}, 1e-5, 2);
    p= load2struct(tname, p);
    delete(tname)
end
HubRad= GetFASTPar(ed.main, 'HubRad');
r= getFASTTableColumn(ed.blade.BldProp, 'BlFract')*(GetFASTPar(ed.main, 'TipRad') - HubRad) + HubRad;
mu= getFASTTableColumn(ed.blade.BldProp, 'BMassDen')*GetFASTPar(ed.blade, 'AdjBlMs');

%% Blade mass and moments equal the integrals of the ElastoDyn distribution
assert(abs(p.blade_mass/trapz(r, mu) - 1) < 1e-3, 'blade mass %g vs %g', p.blade_mass, trapz(r, mu))
assert(abs(p.blade_md0_3_1/trapz(r, mu.*r) - 1) < 1e-3, 'blade first moment %g vs %g', p.blade_md0_3_1, trapz(r, mu.*r))
assert(abs(p.blade_I0_1_1/trapz(r, mu.*r.^2) - 1) < 2e-3, 'blade inertia about the rotor centre %g vs %g', p.blade_I0_1_1, trapz(r, mu.*r.^2))

%% Tower mass equals the integral of the ElastoDyn distribution
h= getFASTTableColumn(ed.tower.TowProp, 'HtFract')*GetFASTPar(ed.main, 'TowerHt');
mt= trapz(h, getFASTTableColumn(ed.tower.TowProp, 'TMassDen')*GetFASTPar(ed.tower, 'AdjTwMa'));
assert(abs(p.tower_mass/mt - 1) < 1e-3, 'tower mass %g vs %g', p.tower_mass, mt)

%% Rotor inertia and blade mass agree with ElastoDyn's summary
s= readEDSummary(fullfile(repo, 'matlab', 'tests', 'data', '5MW_Land.ED.sum'));
J= GetFASTPar(ed.main, 'HubIner') + 3*p.blade_I0_1_1*cosd(GetFASTPar(ed.main, 'PreCone(1)'))^2;
assert(abs(J/s.rotor_inertia - 1) < 5e-3, 'rotor inertia %g vs ElastoDyn %g', J, s.rotor_inertia)
assert(abs(p.blade_mass/s.blade_mass - 1) < 5e-3, 'blade mass %g vs ElastoDyn %g', p.blade_mass, s.blade_mass)
