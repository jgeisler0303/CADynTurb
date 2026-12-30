function E= ocpStateEnvelope(x, x_names, v, vary, v_bins)
% Extreme but realistic initial states for an OCP, taken from simulations: for each wind speed and each state in vary the
% complete state at the instant when this state has its 0.135 % or 99.865 % quantile (+-3 standard deviations of a normal
% distribution).
%
% x        samples of the states (one row per state), e.g. from convertFAST_CADyn, of several simulations in a row
% x_names  names of the states
% v        wind speed averaged over the rotor for each sample (m/s)
% vary     states of which the extremes are searched, e.g. {'phi_rot_d', 'theta', 'Tgen', 'tow_fa', 'tow_fa_d'}
% v_bins   wind speeds (m/s), e.g. 4:22; samples within +-0.5 m/s belong to a wind speed
%
% E        struct array: .v, .state, .side ('low' or 'high'), .x (complete state), .sample (column of x)
%
% If several samples have the quantile's value (e.g. pitch at its lower limit), the one with the highest rotor speed is taken.
% A state that does not vary at a wind speed gives no points, a wind speed without samples neither.
i_om= find(strcmp(x_names, 'phi_rot_d'));
E= struct('v', {}, 'state', {}, 'side', {}, 'x', {}, 'sample', {});
q= [0.00135 0.99865]; side= {'low', 'high'};
for vb= v_bins(:)'
    in= find(v(:)' >= vb - 0.5 & v(:)' < vb + 0.5);
    if isempty(in), continue, end
    for s= vary(:)'
        i= find(strcmp(x_names, s{1}));
        if numel(i) ~= 1, error('ocpStateEnvelope: no state "%s"', s{1}), end
        xs= sort(x(i, in));
        if xs(1) == xs(end), continue, end
        for k= 1:2
            same= in(x(i, in) == xs(max(1, ceil(q(k)*numel(xs)))));
            if ~isempty(i_om), [~, j]= max(x(i_om, same)); same= same(j); end
            E(end+1)= struct('v', vb, 'state', s{1}, 'side', side{k}, 'x', x(:, same(1)), 'sample', same(1)); %#ok<AGROW>
        end
    end
end
end
