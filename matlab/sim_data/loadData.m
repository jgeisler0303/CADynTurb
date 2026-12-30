function d_in= loadData(file_path, wind_dir, filter_369p, param)
if exist('param', 'var')
    R = param.Rrot;
    x_rot = -param.OverHang * cos(param.tilt);
else
    R = [];
    x_rot = [];
end

[~, file, ext]= fileparts(file_path);
if ext==".fst"
    % read configuration
    fst_dir= fileparts(file_path);
    fstConfig = FAST2Matlab(file_path);
    inflowConfig = GetFASTPar_Subfile(fstConfig, 'InflowFile', fst_dir);
    % OpenFAST resolves the wind file relative to the InflowWind file, which need not sit next to
    % the main file (e.g. deriveFASTCase copies only changed modules)
    ifw_dir = fileparts(GetFullFileName(GetFASTPar(fstConfig, 'InflowFile'), fst_dir));
    WindType = GetFASTPar(inflowConfig, 'WindType');
    switch WindType
        case 2
            uniform_wind_file = GetFASTPar(inflowConfig, 'Filename_Uni');
            uniform_wind_file = GetFullFileName(uniform_wind_file, ifw_dir);
        case 3
            turb_wind_file = GetFASTPar(inflowConfig, 'FileName_BTS');
            wind_dir = GetFullFileName(turb_wind_file, ifw_dir);
        case 4
            turb_wind_file = GetFASTPar(inflowConfig, 'FileNameRoot');
            wind_dir = [GetFullFileName(turb_wind_file, ifw_dir) '.wnd'];
        otherwise
            error('Currently only WindType 2, 3 and 4 supported.')
    end

    elastodynConfig = GetFASTPar_Subfile(fstConfig, 'EDFile', fst_dir);
    R = GetFASTPar(elastodynConfig, 'TipRad');
    OverHang = GetFASTPar(elastodynConfig, 'OverHang');
    tilt = GetFASTPar(elastodynConfig, 'ShftTilt')/180*pi;
    x_rot = -OverHang * cos(tilt);
    file_path = strrep(file_path, '.fst', '.outb');
    % OpenFAST with external control (COMPILE_SIMULINK, e.g. the library plant) names it .SFunc.outb
    if ~exist(file_path, 'file') && exist(strrep(file_path, '.outb', '.SFunc.outb'), 'file')
        file_path = strrep(file_path, '.outb', '.SFunc.outb');
    end
end

if ~exist(file_path, 'file')
    error('The OpenFAST simulation result file "%s" does not exist. Did you forget to run the simulation?', file_path)
end
d_in= collectBlades(loadFAST(file_path));
% load rotor average wind speed
if strncmp(file, 'impuls', 6) || strncmp(file, 'ramp', 4) || strncmp(file, 'stairs', 6) || exist('uniform_wind_file', 'var')
    if ~exist('uniform_wind_file', 'var')
        uniform_wind_file = strrep(file_path, '_maininput.outb', '_uni_wind.wnd');
    end
    d_in = add_uniform_wind(d_in, uniform_wind_file);
else
    d_in= add_average_wind(d_in, wind_dir, file, R, x_rot);
end

if exist('filter_369p', 'var') && filter_369p
    d_in.GenTq.Data= notch_369p(d_in.GenTq.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.BlPitchC.Data= notch_369p(d_in.BlPitchC.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMyb.Data= notch_369p(d_in.RootMyb.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMxb.Data= notch_369p(d_in.RootMxb.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.HSShftV.Data= notch_369p(d_in.HSShftV.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.YawBrTAxp.Data= notch_369p(d_in.YawBrTAxp.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.YawBrTAyp.Data= notch_369p(d_in.YawBrTAyp.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMyb1.Data= notch_369p(d_in.RootMyb1.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMxb1.Data= notch_369p(d_in.RootMxb1.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMyb2.Data= notch_369p(d_in.RootMyb2.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMxb2.Data= notch_369p(d_in.RootMxb2.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMyb3.Data= notch_369p(d_in.RootMyb3.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
    d_in.RootMxb3.Data= notch_369p(d_in.RootMxb3.Data, d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
end

% F= tf(1, [Tm_avg 1]);
% RootMyb_filt= timeseries('RootMyb_filt');
% RootMyb_filt.Time= d_in.Time;
% RootMyb_filt.Data= notch_369p(d_in.RootMyb.Data-lsim(F, d_in.RootMyb.Data, d_in.Time, 0), d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));
% RootMyb_filt.DataInfo.Units= d_in.RootMyb.DataInfo.Units;
% RootMyb_filt.TimeInfo.Units= 's';
% d_in= d_in.addts(RootMyb_filt);    
% 
% RootMxb_filt= timeseries('RootMxb_filt');
% RootMxb_filt.Time= d_in.Time;
% RootMxb_filt.Data= notch_369p(d_in.RootMxb.Data-lsim(F, d_in.RootMxb.Data, d_in.Time, 0), d_in.LSSTipVxa.Data/30*pi, d_in.Time(2)-d_in.Time(1));;
% RootMxb_filt.DataInfo.Units= d_in.RootMxb.DataInfo.Units;
% RootMxb_filt.TimeInfo.Units= 's';
% d_in= d_in.addts(RootMxb_filt);    
end