% Test of mpcStartTorque with numbers similar to those of the NREL 5 MW turbine. Run with runtests('matlab/tests/test_mpcStartTorque.m')
lambda= 1:0.5:13; pitch= -1.5:0.5:45; [T, L]= ndgrid(pitch, lambda);
cp= 0.48 - 0.01*(L - 7.5).^2 - 0.005*(T - 0).^2;   % best value 0.48 at 7.5 and 0 deg
g= struct('param', struct('rho', 1.225, 'Rrot', 63, 'aero_cp', struct('lambda', lambda, 'pitch_deg', pitch, 'value', cp)));
v= struct('omega_min', 670*pi/30/97, 'omega_rated', 1173.7*pi/30/97, 'P_gen_max', 5.2966e6, 'Tgen_max', 47402.9, 'GBRatio', 97);
s= struct('get', @(n) v.(n));
[om, Tg]= mpcStartTorque(g, s);

%% torque at the corners and for the best power coefficient in between
assert(om(1) == v.omega_min && Tg(1) == 0 && om(end) == v.omega_rated && abs(Tg(end)*97*om(end)/v.P_gen_max - 1) < 1e-12)
assert(all(diff(om) > 0) && all(diff(Tg) > 0))
wind= om(5)*63/7.5; assert(abs(97*Tg(5)*om(5)/(1.225/2*pi*63^2*wind^3*0.48) - 1) < 1e-12)
