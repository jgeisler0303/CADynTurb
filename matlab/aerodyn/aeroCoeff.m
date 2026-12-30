function c= aeroCoeff(aero, lambda, pitch_deg)
% Aerodynamic coefficient (e.g. cp or ct) as a function of tip speed ratio and pitch angle. Works with numeric arrays
% and with CasADi expressions, so an optimal control problem and its evaluation use the same function.
%
% aero.type    'bilinear' or 'bspline' (interpolation in a table) or 'poly' (polynomial, see aeroFitPoly)
% aero.lambda, aero.pitch_deg   grid of the table; for 'poly' the range of the fit [min max]
% aero.value   table, one row per pitch angle, one column per lambda
% aero.coeff, aero.exp   polynomial: sum of coeff(i)*lambda^exp(i,1)*pitch_deg^exp(i,2)
% pitch_deg    pitch angle (deg), positive to feather
%
% Both inputs are limited to the range of the table or of the fit. The limit causes a kink at the edge of the range;
% if an optimum may lie there (often at 0 deg), extend the table with aeroExtendPitch.
lambda= min(max(lambda, aero.lambda(1)), aero.lambda(end));
pitch_deg= min(max(pitch_deg, aero.pitch_deg(1)), aero.pitch_deg(end));

switch aero.type
    case {'bilinear', 'bspline'}
        method= struct('bilinear', 'linear', 'bspline', 'bspline');
        f= casadi.interpolant('coeff', method.(aero.type), {aero.lambda(:)', aero.pitch_deg(:)'}, reshape(aero.value.', [], 1));
        if isnumeric(lambda) && isnumeric(pitch_deg)
            [lambda, pitch_deg]= deal(lambda + 0*pitch_deg, pitch_deg + 0*lambda);   % same size, also if one is a scalar
            c= reshape(full(f([lambda(:)'; pitch_deg(:)'])), size(lambda));
        else
            c= f([lambda; pitch_deg]);
        end
    case 'poly'
        c= 0;
        for i= 1:numel(aero.coeff)
            c= c + aero.coeff(i)*lambda.^aero.exp(i, 1).*pitch_deg.^aero.exp(i, 2);
        end
    otherwise
        error('aeroCoeff: unknown type "%s"', aero.type)
end
end
