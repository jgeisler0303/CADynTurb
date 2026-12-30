function [tw_sid, bd_sid, ed]= FASTStructureSID(fst_file, tower_modes, blade_modes)
% Tower and blade SIDs (FEMBeam2SID) from the ElastoDyn input of an OpenFAST model, with
% ElastoDyn's adjustment factors (AdjBlMs, AdjTwMa, ...) applied to the distributed properties.
%
% fst_file                  OpenFAST main input file
% tower_modes, blade_modes  modes to keep, as in FAST2CADynTurb
%
% tw_sid, bd_sid   SIDs with structural damping; the blade SID refers to the rotor centre
% ed               the parsed ElastoDyn main, tower and blade inputs (FAST2Matlab structs)
fst_dir= fileparts(fst_file);

%% tower model
fstDataOut = FAST2Matlab(fst_file);

EDFile= strrep(GetFASTPar(fstDataOut, 'EDFile'), '"', '');
edDataOut = FAST2Matlab(fullfile(fst_dir, EDFile));
EDTwrFile= strrep(GetFASTPar(edDataOut, 'TwrFile'), '"', '');

edtwrDataOut = FAST2Matlab(fullfile(fst_dir, EDTwrFile));


Rz= getFASTTableColumn(edtwrDataOut.TowProp, 'HtFract') * GetFASTPar(edDataOut, 'TowerHt');
% ElastoDyn applies its adjustment factors to the distributed properties
mu= getFASTTableColumn(edtwrDataOut.TowProp, 'TMassDen') * GetFASTPar(edtwrDataOut, 'AdjTwMa');
EIy= getFASTTableColumn(edtwrDataOut.TowProp, 'TwFAStif') * GetFASTPar(edtwrDataOut, 'AdjFASt');
EIz= getFASTTableColumn(edtwrDataOut.TowProp, 'TwSSStif') * GetFASTPar(edtwrDataOut, 'AdjSSSt');

data= struct([]);
n= length(Rz);
for i= 1:n
    data(i).Rz= Rz(i);
    data(i).mu= mu(i);
    data(i).EIy= EIy(i);
    data(i).EIz= EIz(i);
    data(i).node_interpolation= 'linear';
end

tw_sid= FEMBeam2SID(data, 1, tower_modes, 1);
% TODO: allow more than 2 tower modes
if size(tw_sid.Ke.M0, 1)==2
    tw_sid.De.M0= diag(2*sqrt(diag(tw_sid.Me.M0*tw_sid.Ke.M0)) .* [GetFASTPar(edtwrDataOut, 'TwrFADmp(1)') GetFASTPar(edtwrDataOut, 'TwrSSDmp(1)')]'/100);
else
    tw_sid.De.M0= 2*sqrt(tw_sid.Me.M0*tw_sid.Ke.M0) .* GetFASTPar(edtwrDataOut, 'TwrFADmp(1)')/100;
end
tw_sid.De.structure= 1;

%% blade model
EDBldFile= strrep(GetFASTPar(edDataOut, 'BldFile(1)'), '"', '');
edbldDataOut = FAST2Matlab(fullfile(fst_dir, EDBldFile));

BldLen= GetFASTPar(edDataOut, 'TipRad') - GetFASTPar(edDataOut, 'HubRad');
Rz= getFASTTableColumn(edbldDataOut.BldProp, 'BlFract') * BldLen + GetFASTPar(edDataOut, 'HubRad');
mu= getFASTTableColumn(edbldDataOut.BldProp, 'BMassDen') * GetFASTPar(edbldDataOut, 'AdjBlMs');
EIy= getFASTTableColumn(edbldDataOut.BldProp, 'FlpStff') * GetFASTPar(edbldDataOut, 'AdjFlSt');
EIz= getFASTTableColumn(edbldDataOut.BldProp, 'EdgStff') * GetFASTPar(edbldDataOut, 'AdjEdSt');
phi_abs= -getFASTTableColumn(edbldDataOut.BldProp, 'StrcTwst')/180*pi;
phi= 1.3*[phi_abs(1); diff(phi_abs(:))]; % TODO: dirty hack to get 3D mode shapes right

data= struct([]);
n= length(Rz);
for i= 1:n
    data(i).Rz= Rz(i);
    data(i).mu= mu(i);
    data(i).EIy= EIy(i);
    data(i).EIz= EIz(i);
    data(i).phi= phi(i);
    data(i).node_interpolation= 'linear';
end

bd_sid= FEMBeam2SID(data, 1, blade_modes, 1);
% TODO: allow more than 2 blade modes
if size(bd_sid.Ke.M0, 1)==2
    bd_sid.De.M0= 2*real(sqrt(bd_sid.Me.M0*bd_sid.Ke.M0)) * diag([GetFASTPar(edbldDataOut, 'BldFlDmp(1)') GetFASTPar(edbldDataOut, 'BldEdDmp(1)')])/100;
else
    bd_sid.De.M0= 2*real(sqrt(bd_sid.Me.M0*bd_sid.Ke.M0)) * diag(GetFASTPar(edbldDataOut, 'BldFlDmp(1)'))/100;
end
bd_sid.De.structure= 2;

ed= struct('main', edDataOut, 'tower', edtwrDataOut, 'blade', edbldDataOut);
end
