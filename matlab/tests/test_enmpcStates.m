% Unit test for the assignment of the MPC's states in the controller DLL (simulator/enmpc/enmpc_states.hpp), run with
% runtests('matlab/tests/test_enmpcStates.m'). Needs g++.

%% names of full and reduced MPC models, lists of states that are rejected
exe= tempname; clean= onCleanup(@() delete(exe));
[st, txt]= system(sprintf('g++ -std=c++17 -O2 -Wall -o "%s" "%s"', exe, fullfile(getenv('CADYNTURB_DIR'), 'simulator', 'enmpc', 'test_enmpc_states.cpp')));
assert(st == 0, 'build failed: %s', txt)
[st, out]= system(['"' exe '"']);
assert(st == 0 && strcmp(strtrim(out), 'ok'), '%s', out)
