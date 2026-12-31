function S= dynInflowSteps(fst_file, P, opts)
% Step responses of the rotor-effective aerodynamics with the AeroDyn driver (aerodynSim), from
% the steady state at an origin (lam0, th0, v0) to a target (lam1, th1, v1).
%
% fst_file  OpenFAST main input file (AeroDyn/ElastoDyn files are only read)
% P         table with variables lam0, th0, v0, lam1, th1, v1 (TSR, deg, m/s), one row per step
% opts      .t_step  step time (s), default 10; .t_end default 50; .dt default 0.05
%           .set     AeroDyn overrides (aerodynSim), default DBEMT_Mod 2, UA_Mod 0, AoA34 False
%           .ideal   default true (rotor of the quasi-steady tables)
%           .dt_out  sampling of the stored series (s), default 0.1
%
% S         struct array per row: t (s, from the step), Cq, Ct, a (rotor-averaged axial induction,
%           annulus-area weighted over blade 1), a_prof0/a_prof1 (axial induction along the span
%           before the step and at the end), and the row's lam0..v1
%
% Runs in parallel only on an already open pool (the caller sizes it); serially otherwise.
if nargin < 3, opts= struct(); end
o= struct('t_step', 10, 't_end', 50, 'dt', 0.05, 'set', struct('DBEMT_Mod', '2', 'UA_Mod', '0', 'AoA34', 'False'), ...
    'ideal', true, 'dt_out', 0.1);
for f= fieldnames(opts)', o.(f{1})= opts.(f{1}); end

data= loadAeroData(fst_file);
R= data.R(:);
w= R.*gradient(R);          % annulus area weights of the blade nodes
w= w/sum(w);
outputs.normal= {'RtVAvgxh', 'RtTSR', 'RtAeroCq', 'RtAeroCt'};
outputs.all= {'AxInd'};
t= 0:o.dt:o.t_end;
i_out= 1:round(o.dt_out/o.dt):numel(t);
n= height(P);
S= repmat(struct('t', [], 'Cq', [], 'Ct', [], 'a', [], 'a_prof0', [], 'a_prof1', [], ...
    'lam0', [], 'th0', [], 'v0', [], 'lam1', [], 'th1', [], 'v1', []), n, 1);
lam0= P.lam0; th0= P.th0; v0= P.v0; lam1= P.lam1; th1= P.th1; v1= P.v1;
ad_opts= struct('set', o.set, 'ideal', o.ideal);
% never let parfor auto-create a pool: its default size is the core count, not the CPU quota
pool= gcp('nocreate');
if isempty(pool), n_w= 0; else, n_w= pool.NumWorkers; end
parfor (i= 1:n, n_w)
    pre= t <= o.t_step;
    V= v1(i)*ones(size(t)); V(pre)= v0(i);
    th= th1(i)*ones(size(t)); th(pre)= th0(i);
    rpm= lam1(i)*v1(i)/R(end)*30/pi*ones(size(t)); rpm(pre)= lam0(i)*v0(i)/R(end)*30/pi;
    d= aerodynSim(t, V, rpm, th, fst_file, [], outputs, ad_opts);
    A= d.B1AxInd.Data;
    if size(A, 2) ~= numel(R), A= A.'; end
    s= struct();
    s.t= t(i_out) - o.t_step;
    s.Cq= d.RtAeroCq.Data(i_out).';
    s.Ct= d.RtAeroCt.Data(i_out).';
    s.a= (A(i_out, :)*w).';
    s.a_prof0= A(find(pre, 1, 'last'), :);
    s.a_prof1= A(end, :);
    s.lam0= lam0(i); s.th0= th0(i); s.v0= v0(i); s.lam1= lam1(i); s.th1= th1(i); s.v1= v1(i);
    S(i)= s;
end
