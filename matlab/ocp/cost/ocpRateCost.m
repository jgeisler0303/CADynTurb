function def= ocpRateCost(def, name, w, ref, gate, last_step)
% Adds w*gate*(x/ref)^2 to the stage cost of an OCP definition, x being a state or an input, usually the rate of an
% actuator. It limits the travel of the actuator or makes the solution unique.
%
% w          weight, number or parameter (ocpAddParameter)
% ref        value of x at which the term is w*gate, usually the rate limit
% gate       optional factor to restrict the term to an operating range, an expression of parameters such as the wind speed.
%            It should not depend on states: the optimizer would move them to switch the term off. Default 1
% last_step  true: also at the last node of the horizon, with the length of the last time step (states only). Otherwise a
%            rate state has no cost there and the last input is not determined. Default false
if nargin < 5 || isempty(gate), gate= 1; end
if nargin < 6, last_step= false; end
v= [def.model.x; def.model.u];
i= find(strcmp([def.x_names(:)' def.u_names(:)'], name));
if numel(i) ~= 1, error('ocpRateCost: no state or input "%s"', name), end
if isnumeric(w) && w < 0 || ref <= 0, error('ocpRateCost: the weight must not be negative and ref must be positive'), end
l= w*gate*(v(i)/ref)^2;
if last_step
    if i > numel(def.x_names), error('ocpRateCost: last_step is only possible for states, "%s" is an input', name), end
    def= ocpAddCost(def, ['rate ' name], l, def.grid.time_steps(end)*l);
else
    def= ocpAddCost(def, ['rate ' name], l);
end
end
