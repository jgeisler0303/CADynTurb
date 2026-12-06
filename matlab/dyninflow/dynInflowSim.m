function [cq, ct, x]= dynInflowSim(M, t, V, om, th)
% Replay of a rotor-effective dynamic-inflow model over given time series (exact exponential update
% of the inflow states, inputs held over each step).
%
% M    model struct:
%      .out   'qs' | 'A' | 'B'   output map
%      .dyn   'formula' | 'fit1' | 'fit2'   inflow dynamics (ignored for 'qs')
%      .Q     dynInflowQS result (quasi-steady tables, a_bar, R)
%      .A     dynInflowFitA result (out 'A'); .B dynInflowTablesB result (out 'B')
%      .TV    struct of tables over (Q.LAM, Q.TH) in m: TV1 (fit1); TVa, TVb, w (fit2)
% t, V, om, th   time (s), rotor-effective wind (m/s), rotor speed (rad/s), pitch (deg)
%
% cq, ct  rotor coefficients; x  inflow states (induced velocity, m/s; one column per state)
Q= M.Q; R= Q.R;
t= t(:); V= V(:); om= om(:); th= th(:);
lam= min(max(om*R./V, Q.LAM(1)), Q.LAM(end));
thc= min(max(th, Q.TH(1)), Q.TH(end));
gi= @(T) griddedInterpolant({Q.LAM, Q.TH}, T, 'spline');
cq_qs= gi(Q.cq); ct_qs= gi(Q.ct);
cq= cq_qs(lam, thc); ct= ct_qs(lam, thc);
x= zeros(numel(t), 0);
if strcmp(M.out, 'qs'), return, end

switch M.out
    case 'A', a_t= gi(M.A.a);
    case 'B', a_t= gi(Q.a_bar);
end
a_qs= a_t(lam, thc);
v_qs= V.*a_qs;
switch M.dyn
    case 'formula'
        ns= 1; w= ones(size(t));
    case 'fit1'
        ns= 1; w= ones(size(t)); T1= gi(M.TV.TV1); TV= T1(lam, thc);
    case 'fit2'
        ns= 2; Ta= gi(M.TV.TVa); Tb= gi(M.TV.TVb); Tw= gi(M.TV.w);
        TVa= Ta(lam, thc); TVb= Tb(lam, thc); w= Tw(lam, thc);
end
x= zeros(numel(t), ns);
if ns == 1
    x(1)= v_qs(1);
else
    x(1, :)= [w(1) 1-w(1)]*v_qs(1);
end
for k= 2:numel(t)
    dt= t(k) - t(k-1);
    switch M.dyn
        case 'formula'
            % DBEMT_Mod 2 time-dependent tau1 with the current rotor-averaged induction
            a_now= min(max(x(k-1)/V(k), 0), 0.5);
            tau= 1.1/(1 - 1.3*a_now)*R/V(k);
            x(k)= v_qs(k) + exp(-dt/tau)*(x(k-1) - v_qs(k));
        case 'fit1'
            tau= TV(k)/V(k);
            x(k)= v_qs(k) + exp(-dt/tau)*(x(k-1) - v_qs(k));
        case 'fit2'
            ea= exp(-dt*V(k)/TVa(k)); eb= exp(-dt*V(k)/TVb(k));
            x(k, 1)= w(k)*v_qs(k) + ea*(x(k-1, 1) - w(k)*v_qs(k));
            x(k, 2)= (1-w(k))*v_qs(k) + eb*(x(k-1, 2) - (1-w(k))*v_qs(k));
    end
end
v= sum(x, 2);
switch M.out
    case 'A'
        Dq= gi(M.A.Dq); Dt= gi(M.A.Dt);
        g= (1 - v./V).^2 - (1 - a_qs).^2;
        cq= cq + Dq(lam, thc).*g;
        ct= ct + Dt(lam, thc).*g;
    case 'B'
        s= min(max(v./(V.*a_qs), M.B.S(1)), M.B.S(end));
        Bq= griddedInterpolant({M.B.LAM, M.B.TH, M.B.S}, M.B.cq, 'spline');
        Bt= griddedInterpolant({M.B.LAM, M.B.TH, M.B.S}, M.B.ct, 'spline');
        cq= Bq(lam, thc, s); ct= Bt(lam, thc, s);
end
