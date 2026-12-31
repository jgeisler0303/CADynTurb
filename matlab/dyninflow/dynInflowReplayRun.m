function Y= dynInflowReplayRun(D, defs, ladder, fst_ad)
% Replay of one OpenFAST run through dynamic-inflow models and an AeroDyn-driver ladder.
%
% D       dynInflowReplayData result (inputs and OpenFAST reference)
% defs    cell of dynInflowSim model structs (defs{1} should be the quasi-steady model)
% ladder  cell of aerodynSim option structs (e.g. BEMT, +DBEMT, +UA, +geometry); may be empty
% fst_ad  OpenFAST main input whose AeroDyn/ElastoDyn files the ladder uses (only read)
%
% Y       .t, .Q_of, .F_of, .Q/.F (one column per model), .Q_ad/.F_ad (one column per entry of ladder)
R_tip= defs{1}.Q.R;
pq= 0.5*D.rho*pi*R_tip^3*D.V.^2; pt= 0.5*D.rho*pi*R_tip^2*D.V.^2;
Y= struct('t', D.t, 'Q_of', D.Q, 'F_of', D.F);
Y.Q= zeros(numel(D.t), numel(defs)); Y.F= Y.Q;
for j= 1:numel(defs)
    [cq, ct]= dynInflowSim(defs{j}, D.t, D.V, D.om, D.th);
    Y.Q(:, j)= cq.*pq; Y.F(:, j)= ct.*pt;
end
outs.normal= {'RtAeroMxh', 'RtAeroFxh'}; outs.all= {};
Y.Q_ad= zeros(numel(D.t), numel(ladder)); Y.F_ad= Y.Q_ad;
for e= 1:numel(ladder)
    a= aerodynSim(D.t, D.V, D.om*30/pi, D.th, fst_ad, [], outs, ladder{e});
    Y.Q_ad(:, e)= a.RtAeroMxh.Data(:); Y.F_ad(:, e)= a.RtAeroFxh.Data(:);
end
