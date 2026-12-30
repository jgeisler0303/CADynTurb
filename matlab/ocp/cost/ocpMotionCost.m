function def= ocpMotionCost(def, state, m, w)
% Adds the kinetic energy of a motion, e.g. of the tower, to the stage cost of an OCP definition: w*(m/2*v^2)/P_scale.
% This is a simple measure for the load. The energy is available as def.outputs.E_<state>.
%
% state  position state, e.g. 'tow_fa'; v is the state '<state>_d'
% m      generalised mass (kg), see ocpModalProps
% w      weight (1/s), number or parameter (ocpAddParameter): the motion costs as much as a loss of w times its kinetic
%        energy per second
i= find(strcmp(def.x_names, [state '_d']));
if numel(i) ~= 1, error('ocpMotionCost: no state "%s_d"', state), end
if isnumeric(w) && w < 0, error('ocpMotionCost: negative weight'), end
E= m/2*def.model.x(i)^2;
def.outputs.(['E_' state])= E;
def= ocpAddCost(def, ['motion ' state], w*E/def.cost.P_scale);
end
