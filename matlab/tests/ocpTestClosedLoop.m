function [x, L, M]= ocpTestClosedLoop(c, g, wind, x0, T_end)
% Closed loop of a controller (as for simulateController) with the test turbine (ocpTestTurbine). wind: function of time.
% x: states, one column per time step; L: struct array of the controller's log entries; M: struct array of the measurements
F= ocpExplicitDynamics(g.model);
h= c.dt; n= round(T_end/h); x= zeros(5, n + 1); x(:, 1)= x0; L= {}; M= cell(1, n); p= g.p_values;
clean= onCleanup(@() close_controller(c));
for k= 1:n
    t= (k-1)*h; xk= x(:, k); p(1)= wind(t);
    f= @(x) full(F(x, [0; 0], p));
    k1= f(xk);
    M{k}= struct('t', t, 'vwind', wind(t), 'Tgen', xk(2), 'pitch', -xk(3), 'rot_speed', xk(5), 'gen_speed', xk(5)*g.param.GBRatio, ...
        'tow_fa', xk(1), 'tow_fa_d', xk(4), 'phi_rot_d', xk(5), 'tow_fa_acc', k1(4));
    if k == 1, s= c.init(M{k}); end
    [cmd, s, info]= c.step(s, M{k});
    if ~isempty(info), L{end+1}= info; end %#ok<AGROW>
    xk(2:3)= [cmd.Tgen; -cmd.pitch]; x(2:3, k)= xk(2:3);
    k1= f(xk); k2= f(xk + h/2*k1); k3= f(xk + h/2*k2); k4= f(xk + h*k3);
    x(:, k+1)= xk + h/6*(k1 + 2*k2 + 2*k3 + k4);
end
L= [L{:}]; M= [M{:}];
end

function close_controller(c)
if isfield(c, 'close'), c.close(); end
end
