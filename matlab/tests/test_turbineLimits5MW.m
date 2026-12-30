% Unit tests for turbineLimits5MW and OcpSettings, run with runtests('matlab/tests/test_turbineLimits5MW.m')
root= fileparts(fileparts(fileparts(which('turbineLimits5MW'))));
s= turbineLimits5MW(fullfile(root, '5MW_Baseline', '5MW_Land_DLL_WTurb.fst'));

%% values
assert(s.get('GBRatio') == 97 && abs(s.get('GenEff') - 0.944) < 1e-12)
assert(abs(s.get('omega_rated')*30/pi - 12.1) < 1e-3)
assert(abs(s.get('Tgen_rated')*97*s.get('omega_rated') - s.get('P_gen_max')) < 1e-6)
assert(abs(s.get('P_gen_max')*s.get('GenEff') - 5e6) < 100 && s.get('Tgen_rated') < s.get('Tgen_max'))

%% list, replaced number, errors
T= s.table();
assert(height(T) == 11 && s.has('dpitch_max') && ~s.has('nothing'))
s2= s.add('GBRatio', 1, '-', 'spec', 'x');
assert(s2.get('GBRatio') == 1 && height(s2.table()) == 11)
for f= {@() s.get('nothing'), @() s.add('a', 1, '-', 'other', 'x'), @() s.add('a', 1, '-', 'spec', '')}
    failed= false; try, f{1}(); catch, failed= true; end
    assert(failed)
end
