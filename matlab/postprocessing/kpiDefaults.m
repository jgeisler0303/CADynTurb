function c = kpiDefaults()
% Default KPI definition of computeKPIs: a table with KPI name, signal name (as loadData returns it), operations and
% Wöhler exponent (for 'del'). '#' in a signal name stands for the blades 1 to 3. To change it, edit the returned table.
% Velocity-squared terms (ms of QD_*, msrate) are the simple load proxies
% intended for OCP cost functions; they sit next to the DELs for comparison.
rows = {
    'P',        'GenPwr',    'mean,std',                  NaN
    'GenTq',    'GenTq',     'mean,std,travel,msrate',    NaN
    'RotSpd',   'LSSTipVxa', 'mean,std,max',              NaN
    'Pitch',    'BlPitch',   'mean,std,travel,msrate',    NaN
    'TwrBsFA',  'TwrBsMyt',  'mean,absmax,del',           4
    'TwrBsSS',  'TwrBsMxt',  'mean,absmax,del',           4
    'Flap',     'RootMyb#',  'mean,absmax,del',           10
    'Edge',     'RootMxb#',  'absmax,del',                10
    'LSSTq',    'LSShftMxa', 'mean,absmax,del',           4
    'TwrTopFA', 'YawBrTDxp', 'std,absmax',                NaN
    'vTFA',     'QD_TFA1',   'ms',                        NaN
    'vTSS',     'QD_TSS1',   'ms',                        NaN
    'vFlap',    'QD_B#F1',   'ms',                        NaN
    'vDrTr',    'QD_DrTr',   'ms',                        NaN
    'RAWS',     'RAWS',      'mean,std,ti',               NaN
    'Whub',     'Wind1VelX', 'mean,ti',                   NaN
    };
c = cell2table(rows, 'VariableNames', {'name', 'signal', 'ops', 'm'});
c.name = string(c.name);
c.signal = string(c.signal);
c.ops = string(c.ops);
end
