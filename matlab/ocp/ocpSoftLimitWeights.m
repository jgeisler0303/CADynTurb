function [w, gain]= ocpSoftLimitWeights(scaled_ocp, names, P, margin)
% Linear weights for soft limits (ocpLimit), large enough that a limit is not exceeded for profit: the largest gain from
% exceeding it in the steady-state optima of several operating points, times a margin for transients.
%
% scaled_ocp  OCP from ocpBuild in which the limits are hard
% names       cell of limited signals, e.g. {'phi_rot_d', 'P_gen'}
% P           parameter vectors, one column per operating point, e.g. wind speeds 4 to 22 m/s
% margin      factor, e.g. 100
%
% At rated power the limits of speed, power and torque can be active at once. Then only the sum of the gains is defined and
% its distribution depends on the path of the solver, so that the weights are not exactly reproducible with other solver
% settings. Any distribution gives sufficient weights.
%
% w           one weight per name, for the same limits and scales as in scaled_ocp
% gain        gain at each operating point (names x points) in units of the stage cost per violation relative to the scale
gain= zeros(numel(names), size(P, 2));
for k= 1:size(P, 2)
    so= ocpSteadyOptimum(scaled_ocp, P(:, k));
    for i= 1:numel(names)
        ix= strcmp(scaled_ocp.x_names, names{i}); ih= strcmp(scaled_ocp.h_names, names{i});
        if any(ih), gain(i, k)= abs(so.lam_h(ih));
        elseif any(ix), gain(i, k)= abs(so.lam_x(ix));
        else, error('ocpSoftLimitWeights: no limit of a state or output "%s"', names{i}), end
    end
end
w= margin*max(gain, [], 2);
if any(w <= 0), error('ocpSoftLimitWeights: the limit of %s is not reached at any operating point', strjoin(names(w <= 0), ', ')), end
end
