function ekf_config= T1_enmpc_est_ekf_config
% States that the Kalman filter estimates, with their limits: tower deflection (m), wind speed (m/s), tower speed (m/s), rotor
% speed (rad/s)
model_indices
ekf_config.estimated_states= [tow_fa_idx; vwind_idx; tow_fa_d_idx; phi_rot_d_idx];
ekf_config.n_estimated_dofs= 2;
ekf_config.x_ul= [ 2; 40;  100; 50/30*pi];
ekf_config.x_ll= [-2;  2; -100; 0];
ekf_config.out_idx= [out_tow_fa_acc_idx, out_gen_speed_idx];
ekf_config.x_scaling= ones(4, 1);
end
