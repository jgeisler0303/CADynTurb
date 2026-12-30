function def= ocpLimit(def, name, lim, w)
% Adds a limit for a state, an input or a calculated output (def.outputs) to an OCP definition (ocpModelDef).
%
% name  name of the state, input or output
% lim   [lower upper] in physical units; -inf or inf for no limit on that side
% w     without w the limit is hard. With w it is soft: exceeding it costs w(1)*e + w(2)*e^2 per second in units of the stage
%       cost; a single number is the linear weight. e is the violation divided by the scale of the signal: for states and
%       inputs their scale in the definition, for outputs the largest finite absolute value of lim.
%
% A signal may have one hard and one soft limit. ocpBuild selects the type of constraint in acados. Limits also hold at the
% end of the horizon, except those that depend on an input. There the cost of a soft limit is added once, without
% multiplication by the time step.
if nargin < 4, w= []; end
if ~any(strcmp(name, [def.x_names(:)' def.u_names(:)' fieldnames(def.outputs)']))
    error('ocpLimit: "%s" is not a state, input or output of the model', name)
end
if numel(lim) ~= 2 || any(isnan(lim)) || lim(1) > lim(2), error('ocpLimit: %s needs [lower upper]', name), end
if ~isempty(w)
    if numel(w) == 1, w= [w 0]; end
    if numel(w) ~= 2 || any(w < 0) || all(w == 0), error('ocpLimit: the weights of %s must be positive', name), end
end
old= def.limits(strcmp({def.limits.name}, name));
if any(cellfun(@isempty, {old.w}) == isempty(w)), error('ocpLimit: %s already has a limit of this kind', name), end
def.limits(end+1)= struct('name', name, 'lb', lim(1), 'ub', lim(2), 'w', w(:)');
end
