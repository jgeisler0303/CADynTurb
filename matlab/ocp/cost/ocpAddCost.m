function def= ocpAddCost(def, name, l, l_e)
% Adds the term l (expression, per second) to the stage cost of an OCP definition and records its name for the list that
% ocpBuild prints. l_e (optional) is added to the cost at the end of the horizon, which is not multiplied by the time step.
def.cost.l= def.cost.l + l;
if nargin > 3, def.cost.l_e= def.cost.l_e + l_e; end
def.cost.terms{end+1}= name;
end
