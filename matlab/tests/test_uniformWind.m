% Unit tests for readUniformWind and add_uniform_wind; run with runtests('matlab/tests/test_uniformWind.m').
f = [tempname '.wnd']; c = onCleanup(@() delete(f));
rows = ["0 8 0 0 0 0 0 0"; "10 8 0 0 0 0 0 0"; "20 10 0 0 0 0 0 2"];
w = @(n_head) writelines([repmat("! header", n_head, 1); replace(rows, " ", sprintf("\t"))], f);

%% Any number of header lines
for n = [1 3 5]
    w(n); T = readUniformWind(f);
    assert(height(T) == 3 && isequal(T.Time', [0 10 20]) && isequal(T.Gust', [0 0 2]), '%d header lines', n)
end

%% Wind speed includes the gust and keeps its last value after the end of the table
w(3); t = (0:5:40)';
d = add_uniform_wind(tscollection(t), f);
assert(max(abs(d.RAWS.Data(:)' - [8 8 8 10 12 12 12 12 12])) < 1e-12, '%s', mat2str(d.RAWS.Data(:)', 4))
