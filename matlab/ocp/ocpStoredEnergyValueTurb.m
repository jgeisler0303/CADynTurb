function D= ocpStoredEnergyValueTurb(tm, wind, grid)
% Value of the energy stored in the rotor relative to energy sold (lambda_E of ocpEnergyCost) in turbulent wind, as a function
% of rotor speed and wind speed at one mean wind speed. ocpStoredEnergyTable calculates it for several mean wind speeds.
%
% Method: dynamic programming for the energy sold in the long run. In every time step the best torque and pitch angle
% are selected; the wind changes at random. V(omega, v) is the energy (J) that can still be sold from a state, and
% lambda_E = dV/dE_kin with E_kin = J/2*omega^2. Near the speed limit lambda_E falls below 0 if exceeding it has a cost.
%
% tm     turbine: .J (kg m^2, rotor side), .GB (gearbox ratio), .Tgen_max (Nm), .P_max (W), .omega_min, .omega_max (rad/s),
%        .pitch (pitch angles, rad, positive to feather), .Paero(omega, pitch, v) (W, for arrays)
%        .omega_allow (optional, rad/s): above it a cost of grid.mu*P_max*((omega/omega_allow - 1)/grid.os_ref)^2 per second
% wind   wind speed averaged over the rotor as a random process with exponential correlation (Ornstein-Uhlenbeck):
%        .v_mean, .sigma (standard deviation, m/s), .tau (correlation time, s)
% grid   .n_omega, .n_v, .n_sd: number of speeds and wind speeds, range of the wind in standard deviations
%        .n_T: number of torque values; .dt: time step (s); .T_disc: time constant with which later energy loses value (s)
%        .tol: end of the iteration (J, spread of the change of V); .max_iter
%        .n_eval (optional): iterations with a fixed control between two searches for the best control; saves time
%        .pitch_rate (optional, rad/s): the pitch angle becomes a third state with this maximum rate; otherwise it changes
%        at once. .V0 (optional): start value. .mu, .os_ref: see omega_allow
%
% D      .omega, .v, .pitch, .lamE (speeds x wind speeds [x pitch angles]), .V, .policy (.pitch, .Tgen), .Pv (probabilities of
%        the change of wind), .iter, .n_sweep, .dV (last change), .converged

om= linspace(tm.omega_min, tm.omega_max, grid.n_omega)';
v= wind.v_mean + wind.sigma*linspace(-grid.n_sd, grid.n_sd, grid.n_v);
v= max(v, 0.5);
th= tm.pitch(:)';
dt= grid.dt;
gam= exp(-dt/grid.T_disc);
no= grid.n_omega; nv= grid.n_v; nth= numel(th); nT= grid.n_T;
n_eval= 0; if isfield(grid, 'n_eval') && ~isempty(grid.n_eval), n_eval= grid.n_eval; end

% wind transition matrix (rows: from, cols: to), OU process discretised on the grid by bins
a= exp(-dt/wind.tau);
s= wind.sigma*sqrt(1 - a^2);
edges= [-inf (v(1:end-1) + v(2:end))/2 inf];
mu= wind.v_mean + (v(:) - wind.v_mean)*a;
cdf= @(z) erfc(-z/sqrt(2))/2;   % normal distribution
Pv= cdf((edges(2:end) - mu)/s) - cdf((edges(1:end-1) - mu)/s);
Pv= Pv./sum(Pv, 2);

% pitch: state index s (1 without pitch state), action slot a -> next pitch A(s, a), next state As(s, a)
if isfield(grid, 'pitch_rate') && ~isempty(grid.pitch_rate)
    reach= abs(th' - th) <= grid.pitch_rate*dt*(1 + 1e-9);
    na= max(sum(reach, 2));
    A= zeros(nth, na); valid= false(nth, na);
    for k= 1:nth
        r= find(reach(k, :));
        A(k, :)= r([1:numel(r) repmat(numel(r), 1, na - numel(r))]);   % padded slots repeat, masked below
        valid(k, 1:numel(r))= true;
    end
    ns= nth; As= A;
    thm= (th(:) + th(A))/2;
else
    ns= 1; na= nth; A= 1:nth; As= ones(1, nth); valid= true(1, nth); thm= th;
end

% per (omega, v, s, a): aero torque; per torque level: next omega and reward
[Og, Vg, Kg]= ndgrid(om, v, 1:ns*na);
Ta= reshape(tm.Paero(Og, thm(Kg), Vg)./Og, no, nv, ns, na);
clear Og Vg Kg
Tg_cap= min(tm.Tgen_max, tm.P_max./(tm.GB*om));   % n_omega x 1
fr= reshape(linspace(0, 1, grid.n_T), 1, 1, 1, 1, []);
Tg= Tg_cap.*fr;                                   % n_omega x 1 x 1 x 1 x n_T
On= om + dt*(Ta - tm.GB*Tg)/tm.J;                 % n_omega x n_v x ns x na x n_T
clear Ta
over= On > tm.omega_max | On < tm.omega_min;
On= min(max(On, tm.omega_min), tm.omega_max);
h= om(2) - om(1);
fi= (On - om(1))/h;
clear On
i0= min(floor(fi), no - 2);
w1= fi - i0;
clear fi
lin0= int32(i0 + 1) + int32(no*(0:nv - 1)) + int32(no*nv*(reshape(As, 1, 1, ns, na) - 1));
clear i0
RP= tm.GB*Tg.*om*dt - 1e3*tm.P_max*dt*over;      % sold energy over the step - range penalty
clear over
if isfield(tm, 'omega_allow') && ~isempty(tm.omega_allow)
    os= max(om - tm.omega_allow, 0)/(grid.os_ref*tm.omega_allow);
    RP= RP - grid.mu*tm.P_max*dt*os.^2;
end
mask= reshape(log(double(valid)), 1, 1, ns, na);  % -inf on padded pitch slots
nS= no*nv*ns;
lin0= reshape(lin0, nS, []); w1= reshape(w1, nS, []); RP= reshape(RP, nS, []);

if isfield(grid, 'V0') && ~isempty(grid.V0), Vf= reshape(grid.V0, no, nv, ns); else, Vf= zeros(no, nv, ns); end
n_sweep= 0;
for it= 1:grid.max_iter
    EV= ev(Vf);
    Q= RP + gam*((1 - w1).*EV(lin0) + w1.*EV(lin0 + 1));
    Q= reshape(reshape(Q, no, nv, ns, na, nT) + mask, nS, []);
    [Qm, k]= max(Q, [], 2);
    clear Q
    d= Qm - Vf(:);
    dV= max(d) - min(d);   % span: a uniform drift of V (average reward) does not change lambda_E
    Vf= reshape(Qm, no, nv, ns);
    if dV < grid.tol, break, end
    if n_eval > 0
        % modified policy iteration: evaluate the greedy policy with cheap sweeps (no maximisation)
        sel= (1:nS)' + nS*(k - 1);
        l0= lin0(sel); ww= w1(sel); rp= RP(sel);
        for e= 1:n_eval
            EV= ev(Vf);
            Vn= rp + gam*((1 - ww).*EV(l0) + ww.*EV(l0 + 1));
            de= Vn - Vf(:);
            Vf= reshape(Vn, no, nv, ns);
            n_sweep= n_sweep + 1;
            if max(de) - min(de) < grid.tol/10, break, end
        end
    end
end
[ka, kT]= ind2sub([na nT], reshape(k, no, nv, ns));
si= repmat(reshape(1:ns, 1, 1, []), no, nv, 1);
D.omega= om; D.v= v; D.pitch= th; D.V= Vf; D.iter= it; D.n_sweep= n_sweep; D.dV= dV;
dVdo= zeros(size(Vf));
dVdo(2:end-1, :, :)= (Vf(3:end, :, :) - Vf(1:end-2, :, :))/(2*h);
dVdo([1 end], :, :)= [Vf(2, :, :) - Vf(1, :, :); Vf(end, :, :) - Vf(end-1, :, :)]/h;
D.lamE= dVdo./(tm.J*om);
D.converged= dV < grid.tol;
if ~D.converged
    warning('ocpStoredEnergyValueTurb:notConverged', 'ocpStoredEnergyValueTurb: not converged at %g m/s, last change %g J', wind.v_mean, dV)
end
D.policy.pitch= th(A(sub2ind(size(A), si, ka)));
D.policy.Tgen= Tg_cap.*reshape(fr(kT), size(kT));
D.Pv= Pv;

    function E= ev(V)
        % E(omega', v, s') = sum_v' P(v'|v) V(omega', v', s')
        E= reshape(permute(reshape(reshape(permute(V, [1 3 2]), no*ns, nv)*Pv', no, ns, nv), [1 3 2]), [], 1);
    end
end
