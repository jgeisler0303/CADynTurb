function [def, clean]= ocpTestIntegrator(name)
% OCP for the tests of the OCP functions: dz/dt = u with |u| <= 1 and the cost -z: z rises as fast and as far as the limits allow
import casadi.*
m= AcadosModel();
m.x= MX.sym('x'); m.xdot= MX.sym('xdot'); m.u= MX.sym('u'); m.p= MX.sym('p');
m.f_impl_expr= m.xdot - m.u;
g= struct('model', m, 'x_names', {{'z'}}, 'u_names', {{'u'}}, 'p_idx', struct('unused', 1), 'p_values', 0, 'param', struct(), 'info', struct());
s= OcpSettings();
v= {'P_scale', 1; 'T_horizon', 2; 'dt', 0.1; 'nlp_max_iter', 200; 'nlp_tol', 1e-7; 'qp_tol', 1e-10; 'reg_epsilon', 1e-6; 'scale_z', 1; 'scale_u', 1};
for i= 1:size(v, 1), s= s.add(v{i, 1}, v{i, 2}, '-', 'numerical', 'test'); end
code_dir= tempname; mkdir(code_dir)
clean= onCleanup(@() rmdir(code_dir, 's'));
def= ocpModelDef(g, s, ['tst_' name], code_dir);
def= ocpAddCost(def, 'minus z', -m.x);
def= ocpLimit(def, 'u', [-1 1]);
end
