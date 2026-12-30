function l= ocpStoredEnergyLookup(T, omega, v, v_mean, clamp)
% lambda_E from a table of ocpStoredEnergyTable at rotor speed omega (rad/s, may be a vector), wind speed v and mean wind
% speed v_mean (m/s). Linear interpolation; outside the table the value at its edge.
%
% clamp  true (default): limited to 0 ... 1. Above 1 the OCP would hold back power that it could sell.
%        false: value as calculated; it is negative near the speed limit if the table includes a cost for overspeed.
if nargin < 5, clamp= true; end
vm= min(max(v_mean, T.v_mean(1)), T.v_mean(end));
i= find(T.v_mean <= vm, 1, 'last');
l= one(T, i, omega, v);
if i < numel(T.v_mean)
    w= (vm - T.v_mean(i))/(T.v_mean(i+1) - T.v_mean(i));
    l= (1 - w)*l + w*one(T, i+1, omega, v);
end
if clamp, l= min(max(l, 0), 1); end
end

function l= one(T, i, omega, v)
om= min(max(omega, T.omega(1)), T.omega(end));
vv= repmat(min(max(v, T.v{i}(1)), T.v{i}(end)), size(om));
l= interp2(T.v{i}, T.omega, T.lamE{i}, vv, om);
end
