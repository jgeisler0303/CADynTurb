function [x, L, M]= ocpTestClosedLoop(c, g, wind, x0, T_end)
% Closed loop of a controller (as for simulateController) with the test turbine (ocpTestTurbine). wind: function of time.
% x: states, one column per time step, rows as in g.idx; L: struct array of the controller's log entries; M: struct array of the measurements
F= ocpExplicitDynamics(g.model); i= g.idx; i_cmd= [i.Tgen i.theta];
h= c.dt; n= round(T_end/h); x= zeros(numel(g.x_names), n + 1); x(:, 1)= x0; L= {}; M= cell(1, n); p= g.p_values;
clean= onCleanup(@() close_controller(c));
for k= 1:n
    t= (k-1)*h; xk= x(:, k); p(g.p_idx.vwind)= wind(t);
    f= @(x) full(F(x, zeros(numel(g.u_names), 1), p));
    k1= f(xk);
    M{k}= struct('t', t, 'vwind', wind(t), 'Tgen', xk(i.Tgen), 'pitch', -xk(i.theta), 'rot_speed', xk(i.phi_rot_d), 'gen_speed', xk(i.phi_rot_d)*g.param.GBRatio, ...
        'tow_fa', xk(i.tow_fa), 'tow_fa_d', xk(i.tow_fa_d), 'phi_rot_d', xk(i.phi_rot_d), 'tow_fa_acc', k1(i.tow_fa_d));
    if k == 1, s= c.init(M{k}); end
    [cmd, s, info]= c.step(s, M{k});
    if ~isempty(info), L{end+1}= info; end %#ok<AGROW>
    xk(i_cmd)= [cmd.Tgen; -cmd.pitch]; x(i_cmd, k)= xk(i_cmd);
    k1= f(xk); k2= f(xk + h/2*k1); k3= f(xk + h/2*k2); k4= f(xk + h*k3);
    x(:, k+1)= xk + h/6*(k1 + 2*k2 + 2*k3 + k4);
end
L= [L{:}]; M= [M{:}];
end

function close_controller(c)
if isfield(c, 'close'), c.close(); end
end
