function aero= aeroExtendPitch(aero, n_rows)
% Extends a coefficient table (see aeroCoeff) by n_rows rows below its first pitch angle. Each column is continued
% linearly with the slope of the first table interval, so the interpolation has no kink at the original edge.
%
% n_rows   at least the degree of the interpolation (3 for 'bspline'), so that its boundary lies outside the original table
d_pitch= aero.pitch_deg(2) - aero.pitch_deg(1);
slope= (aero.value(2, :) - aero.value(1, :))/d_pitch;
k= (n_rows:-1:1)';
aero.pitch_deg= [aero.pitch_deg(1) - k*d_pitch; aero.pitch_deg(:)]';
aero.value= [aero.value(1, :) - k*d_pitch*slope; aero.value];
end
