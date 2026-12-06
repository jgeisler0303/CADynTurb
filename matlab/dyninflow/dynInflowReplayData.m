function D= dynInflowReplayData(fst_file, dt)
% Replay inputs and reference outputs from an OpenFAST run (read only): what the MPC model sees as
% inputs, and AeroDyn's rotor torque and thrust as reference.
%
% fst_file  main input file of a finished run (its .outb and wind file are read via loadData)
% dt        resampling step (s), default 0.05
%
% D   .t, .V (RAWS minus tower-top FA velocity, m/s), .om (rad/s, LSSTipVxa), .th (deg, BlPitch1),
%     .Q (rotor aero torque RtAeroMxh, N m), .F (rotor thrust, N, from RtAeroCt with AeroDyn's own
%     normalisation 1/2 rho RtArea RtVAvgxh^2), .V_ad (RtVAvgxh), .RAWS, .xd_tow,
%     .norm_check (RtAeroCq normalisation reproduces RtAeroMxh: rel. rms deviation)
if nargin < 2, dt= 0.05; end
d= loadData(fst_file);
t0= d.Time;
rho= loadAeroData(fst_file).rho;
tw= d.YawBrTDxp.Data(:);
xd= gradient(tw, t0);
t= (t0(1):dt:t0(end))';
ip= @(y) interp1(t0, y(:), t);
D.t= t;
D.RAWS= ip(d.RAWS.Data); D.xd_tow= ip(xd);
D.V= D.RAWS - D.xd_tow;
D.om= ip(d.LSSTipVxa.Data)*pi/30;
D.th= ip(d.BlPitch1.Data);
D.Q= ip(d.RtAeroMxh.Data);
D.V_ad= ip(d.RtVAvgxh.Data);
area= ip(d.RtArea.Data);
D.F= ip(d.RtAeroCt.Data).*0.5*rho.*area.*D.V_ad.^2;
R_eff= sqrt(area/pi);
Q_cq= ip(d.RtAeroCq.Data).*0.5*rho.*area.*R_eff.*D.V_ad.^2;
ok= abs(D.Q) > 0.05*max(abs(D.Q));
D.norm_check= rms(Q_cq(ok) - D.Q(ok))/rms(D.Q(ok));
D.rho= rho;
