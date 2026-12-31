function s= T1_enmpc_settings(fst_file)
% All design numbers of the T1_enmpc controller, an economic MPC for the NREL 5 MW turbine, with unit and source. Change a
% number with s= s.add(name, value, ...) and pass s to T1_enmpc_ocp. Show all with disp(s.table()).
s= turbineLimits5MW(fst_file);
GB= s.get('GBRatio');

% time grid and solver
s= s.add('T_horizon', 10, 's', 'numerical', 'horizon: first command within 0.2 % of that with 60 s');
s= s.add('dt', 0.1, 's', 'requirement', 'time step of the MPC');
s= s.add('nlp_max_iter', 10, '-', 'numerical', 'iterations per time step; the controller DLL uses its own value, usually 1');
s= s.add('nlp_tol', 1e-6, '-', 'numerical', 'tolerances of the solution');
s= s.add('qp_tol', 1e-10, '-', 'numerical', 'tolerances of the QP solver, well below nlp_tol');
s= s.add('reg_epsilon', 1e-4, '-', 'numerical', 'acados default');

% limits
s= s.add('omega_max', 1206.7*pi/30/GB, 'rad/s', 'requirement', 'soft limit of the rotor speed: 1206.7 rpm at the generator, 2.8 % above rated');
s= s.add('soft_margin', 100, '-', 'numerical', 'soft limits: factor on the largest gain from exceeding them (ocpSoftLimitWeights)');
s= s.add('rate_steps', 5, '-', 'numerical', 'the rates of torque and pitch need at least this number of time steps to reach their limits');

% cost: 1 corresponds to the loss of rated power
s= s.add('P_scale', s.get('P_gen_max'), 'W', 'derived', 'P_gen_max');
s= s.add('w_power_rate', 1, '-', 'requirement', 'fast changes of the power: cost of a change by rated power in 1 s');
s= s.add('w_tower', 2.5, '1/s', 'requirement', 'tower motion: loss of w_tower times its kinetic energy per second');
s= s.add('w_torque_rate', 0.3, '-', 'requirement', 'torque travel below v_switch: cost of the largest torque rate');
s= s.add('w_pitch_rate', 18, '-', 'requirement', 'pitch travel above v_switch: cost of the largest pitch rate');
s= s.add('w_smooth', 1e-3, '-', 'numerical', 'cost of the largest torque and pitch rate at all wind speeds, makes the solution unique');
s= s.add('v_switch', 10.5, 'm/s', 'requirement', 'wind speed between the two rate costs');
s= s.add('dv_switch', 0.25, 'm/s', 'numerical', 'width of the transition at v_switch');
s= s.add('w_revolution', 0.1, '-', 'requirement', 'wear of blades and drivetrain per revolution (ocpRevolutionCost), at rated operation');
s= s.add('m_revolution', 6, '-', 'requirement', 'Woehler exponent of the drivetrain');
s= s.add('omega_opt', 122.90967/GB, 'rad/s', 'spec', 'rotor speed above rated: PC_RefSpd of the ROSCO controller for this turbine');

% wind model of the Kalman filter and of the prediction
s= s.add('wind_length', 340, 'm', 'spec', 'the wind returns to its mean with the time constant wind_length/wind speed; length scale of IEC 61400-1');
s= s.add('wind_noise_factor', 0.2, '1/s', 'requirement', 'Kalman filter: variance of the change of wind speed per second, relative to the variance of the wind');

% scales: typical sizes
pitch_max= min(s.get('pitch_max'), 45*pi/180);
s= s.add('pitch_max_ocp', pitch_max, 'rad', 'derived', 'pitch_max, but not above the aerodynamic tables (45 deg)');
s= s.add('scale_tow_fa', 0.4, 'm', 'numerical', 'mean deflection of the tower near rated wind speed');
s= s.add('scale_Tgen', s.get('Tgen_max'), 'Nm', 'derived', 'Tgen_max');
s= s.add('scale_theta', pitch_max, 'rad', 'derived', 'pitch_max_ocp');
s= s.add('scale_phi_rot_d', s.get('omega_rated'), 'rad/s', 'derived', 'omega_rated');
s= s.add('scale_dTgen', s.get('dTgen_max'), 'Nm/s', 'derived', 'dTgen_max');
s= s.add('scale_dtheta', s.get('dpitch_max'), 'rad/s', 'derived', 'dpitch_max');
end
