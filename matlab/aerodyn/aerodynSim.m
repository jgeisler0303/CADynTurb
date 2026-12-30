% aerodynSim Simulate a single time series with the AeroDyn driver (v3.3)
%
% Calls the AeroDyn driver (env AD_DRIVER) in time-series mode (AnalysisType 2) for given
% sequences of uniform wind speed, rotor speed and pitch angle.
%
% Inputs:
%   t           time vector (s), equally spaced; its step is the driver's DT
%   WndSpeed    wind speed at t (m/s), uniform (no shear)
%   RotSpd      rotor speed at t (rpm)
%   Pitch       collective pitch at t (deg)
%   FST_file    OpenFAST main input file; AeroDyn and ElastoDyn files are taken from it and
%               only read
%   HubHt       hub height (m); default: TowerHt + Twr2Shft from ElastoDyn (with ideal: 100)
%   outputs     optional struct .normal, .all, .num_bld: replaces the AeroDyn OutList
%   opts        .set    struct, AeroDyn input key -> value (char), e.g. .WakeMod = '2'
%               .ideal  true: the rotor of the quasi-steady coefficient tables
%                       (aerodynAeroQSField): no tilt or precone, no tower influence; default false
%               .work_dir  directory for all files of the run; default: a new temporary one,
%                       deleted afterwards
%
% Output:
%   d           tscollection (loadFAST) of the AeroDyn outputs
%
% See also: aerodynAeroQSField, deriveFASTCase, loadFAST

function d= aerodynSim(t, WndSpeed, RotSpd, Pitch, FST_file, HubHt, outputs, opts)
if isempty(getenv('AD_DRIVER'))
    error('The environment variable AD_DRIVER must be set to the path of aerodyn_driver')
end
if nargin < 6, HubHt= []; end
if nargin < 7, outputs= []; end
if nargin < 8, opts= struct(); end
if ~isfield(opts, 'set'), opts.set= struct(); end
if ~isfield(opts, 'ideal'), opts.ideal= false; end
if ~isfield(opts, 'work_dir') || isempty(opts.work_dir)
    opts.work_dir= tempname;
    c_dir= onCleanup(@()rmdir(opts.work_dir, 's'));
end
dt= t(2)-t(1);
if any(abs(diff(t)-dt) > 1e-9*max(1, dt)), error('t must be equally spaced'), end

set= opts.set;
if opts.ideal
    set.TwrPotent= '0'; set.TwrShadow= '0'; set.TwrAero= 'False';
end
% deriveFASTCase copies the AeroDyn file with absolute paths into work_dir; the source stays untouched
C= deriveFASTCase(FST_file, opts.work_dir, struct('set', struct('AD', set)));
FST= FAST2Matlab(C.fst);
AD_file= strrep(GetFASTPar(FST, 'AeroFile'), '"', '');
ED_file= strrep(GetFASTPar(FST, 'EDFile'), '"', '');
if ~isempty(outputs)
    ad_out= fullfile(opts.work_dir, 'aerodynSim_AD.dat');
    writeADOutputs(AD_file, outputs, ad_out)
    AD_file= ad_out;
end
ED= FAST2Matlab(ED_file);

driver= FAST2Matlab(fullfile(fileparts(mfilename('fullpath')), 'ad_driver.inp'));
driver= SetFASTPar(driver, 'AnalysisType', 2);
% v3.3 skips the case table header but not its rows when AnalysisType ~= 3
driver= SetFASTPar(driver, 'NumCases', 0);
driver.Cases.Table= zeros(0, size(driver.Cases.Table, 2));
% the driver's last output is at TMax - DT
driver= SetFASTPar(driver, 'TMax', t(end)-t(1)+dt);
driver= SetFASTPar(driver, 'DT', dt);
driver= SetFASTPar(driver, 'AeroFile', ['"' AD_file '"']);
driver= SetFASTPar(driver, 'FldDens', GetFASTPar(FAST2Matlab(AD_file), 'AirDens'));
driver= SetFASTPar(driver, 'NumBlades(1)', GetFASTPar(ED, 'NumBl'));
driver= SetFASTPar(driver, 'HubRad(1)', GetFASTPar(ED, 'HubRad'));
driver= SetFASTPar(driver, 'Overhang(1)', GetFASTPar(ED, 'Overhang'));
driver= SetFASTPar(driver, 'Twr2Shft(1)', GetFASTPar(ED, 'Twr2Shft'));
if opts.ideal
    driver= SetFASTPar(driver, 'ShftTilt(1)', 0);
    driver= SetFASTPar(driver, 'Precone(1)', 0);
    if isempty(HubHt), HubHt= 100; end
else
    driver= SetFASTPar(driver, 'ShftTilt(1)', GetFASTPar(ED, 'ShftTilt'));
    driver= SetFASTPar(driver, 'Precone(1)', GetFASTPar(ED, 'PreCone(1)'));
    if isempty(HubHt), HubHt= GetFASTPar(ED, 'TowerHt') + GetFASTPar(ED, 'Twr2Shft'); end
end
driver= SetFASTPar(driver, 'HubHt(1)', HubHt);
driver= SetFASTPar(driver, 'RefHt', HubHt);
driver= SetFASTPar(driver, 'OutFmt', '"ES16.6"');
driver= SetFASTPar(driver, 'TimeAnalysisFileName', '"aerodynSim_timeseries.inp"');

ts_file= fullfile(opts.work_dir, 'aerodynSim_timeseries.inp');
fid= fopen(ts_file, 'w');
% v3.3 reads exactly one header line (v2 had two: names and units)
fprintf(fid, 'Time_[s] WndSpeed_[m/s] ShearExp_[-] RotSpd_[rpm] Pitch_[deg] Yaw_[deg]\n');
fprintf(fid, '%.6g\t%.10g\t0\t%.10g\t%.10g\t0\n', [t(:)-t(1) WndSpeed(:) RotSpd(:) Pitch(:)]');
fclose(fid);

drv_file= fullfile(opts.work_dir, 'aerodynSim.dvr');
Matlab2FAST(driver, fullfile(fileparts(mfilename('fullpath')), 'ad_driver.inp'), drv_file, 2)
old= cd(opts.work_dir);
c_cd= onCleanup(@()cd(old));
[res, str]= system(['"' getenv('AD_DRIVER') '" aerodynSim.dvr']);
if res, error('aerodyn_driver failed:\n%s', str), end
outb= dir(fullfile(opts.work_dir, 'aerodynSim*.outb'));
if numel(outb) ~= 1, error('expected one aerodynSim*.outb, found %d:\n%s', numel(outb), str), end
evalc('d= loadFAST(fullfile(outb.folder, outb.name));');
