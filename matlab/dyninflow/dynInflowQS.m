function Q= dynInflowQS(fst_file, LAM, TH, ua)
% Quasi-steady rotor fields of the ideal rotor (as T1's tables: aerodynAeroQSField, no tilt,
% precone or tower, BEMT) on a lambda x theta grid, with radial induction.
%
% fst_file  OpenFAST main input file; aerodynAeroQSField writes temporary copies next to it, so do
%           not pass a pinned reference case (use e.g. the repo's 5MW_Baseline)
% LAM, TH   grid vectors (TSR, deg)
% ua        false (default): steady airfoils (T1's tables); true: Beddoes-Leishman UA in its steady
%           state (AFAeroMod 2, 5 s at 0.01 s per point), as the OpenFAST plant settles
%
% Q         .LAM, .TH, .cq, .ct (nLAM x nTH), .ax, .tn (nLAM x nTH x nNode, blade 1),
%           .a_bar (annulus-area weighted mean axial induction), .data (loadAeroData), .R (tip), .ua
if nargin < 4, ua= false; end
out.normal= {'RtAeroCq', 'RtAeroCt'};
out.all= {'AxInd', 'TnInd'};
if ua
    f= aerodynAeroQSField(LAM, TH, fst_file, out, struct('AFAeroMod', 2, 'dT', 0.01, 'Tmax', 5));
else
    f= aerodynAeroQSField(LAM, TH, fst_file, out);
end
Q.ua= ua;
Q.LAM= LAM(:)'; Q.TH= TH(:)';
Q.cq= f.RtAeroCq; Q.ct= f.RtAeroCt;
Q.ax= f.AxInd(:, :, :, 1); Q.tn= f.TnInd(:, :, :, 1);
Q.data= loadAeroData(fst_file);
r= Q.data.R(:);
w= r.*gradient(r); w= w/sum(w);
Q.a_bar= sum(Q.ax.*reshape(w, 1, 1, []), 3);
ed= FAST2Matlab(fullfile(fileparts(fst_file), strrep(GetFASTPar(FAST2Matlab(fst_file), 'EDFile'), '"', '')));
Q.R= GetFASTPar(ed, 'TipRad');
