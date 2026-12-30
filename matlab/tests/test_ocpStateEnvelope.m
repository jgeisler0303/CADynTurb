% Unit tests for ocpStateEnvelope, run with runtests('matlab/tests/test_ocpStateEnvelope.m')
names= {'phi_rot_d', 'theta', 'Tgen'};

%% quantiles and complete states
n= 10000; k= randperm(n);
x= [k; zeros(1, n); 2*n - k];   % theta does not vary
E= ocpStateEnvelope(x, names, 8*ones(1, n), {'phi_rot_d', 'theta'}, 7:9);
assert(numel(E) == 2 && all([E.v] == 8) && isequal({E.side}, {'low', 'high'}))
assert(E(1).x(1) == 14 && E(2).x(1) == 9987 && isequal(E(1).x, x(:, E(1).sample)))

%% equal values: highest rotor speed
x= [1 5 3 2 4; 0 0 0 1 2; 1 1 1 1 1];
E= ocpStateEnvelope(x, names, 8*ones(1, 5), {'theta'}, 8);
assert(E(1).sample == 2 && E(2).sample == 5)

%% bins and unknown state
E= ocpStateEnvelope([1 2 3 4; 0 0 0 0; 0 0 0 0], names, [7.5 8.49 8.5 9], {'phi_rot_d'}, [8 9]);
assert(isequal([E.sample], 1:4))
failed= false; try, ocpStateEnvelope(1, {'a'}, 8, {'b'}, 8); catch, failed= true; end
assert(failed)
