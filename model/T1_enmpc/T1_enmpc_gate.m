function gate= T1_enmpc_gate(v_mean)
% Value of the parameter gate_revolution of the T1_enmpc controller at the mean wind speed v_mean (m/s): 0 up to 9.27 m/s,
% where the turbine reaches its rated speed, 1 from 11.27 m/s, smooth in between.
x= min(max((v_mean - 9.2734375)/2, 0), 1);
gate= x.^2.*(3 - 2*x);
end
