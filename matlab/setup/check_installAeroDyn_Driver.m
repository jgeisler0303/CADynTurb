function check_installAeroDyn_Driver(CADynTurb_dir)

AD_driver= getenv('AD_DRIVER');
if ~isempty(AD_driver)
    if ~verifyAD_driver(AD_driver)
        fprintf('The environment variable "AD_DRIVER" doesn''t point to a valid AeroDyn standalone driver v5.0.1 executable.\n')
        AD_driver = '';
        % TODO: remove the faulty setenv
        setenv('AD_DRIVER', '')
    end
end
if isempty(AD_driver) && isunix
    % a build of OpenFAST contains the driver
    built = fullfile(CADynTurb_dir, '..', 'OpenFAST_v5.0.1', 'build', 'modules', 'aerodyn', 'aerodyn_driver');
    tf_built = isfile(built) && verifyAD_driver(built);
    if ~tf_built && ~askYesNo('You need to have the AeroDyn standalone driver v5.0.1. Do you want to download it? Otherwise you can compile OpenFAST, which contains it and which you need for reference simulations.', true)
        if askYesNo('Do you want to clone the OpenFAST repository and build it automatically? This takes several minutes.', true)
            tf_built = ~isempty(buildOpenFAST(CADynTurb_dir)) && verifyAD_driver(built);
            if ~tf_built, fprintf('OpenFAST was not built successfully.\n'), end
        end
        tf_install = false;
    else
        tf_install = ~tf_built;
    end
    if tf_built
        AD_driver = built;
        setenv('AD_DRIVER', AD_driver)
        writelines("setenv('AD_DRIVER', '" + AD_driver + "')", fullfile(CADynTurb_dir, 'matlab', 'my_configCADynTurb.m'), 'WriteMode', 'append');
    end
end
if isempty(AD_driver)
    if ispc, tf_install = askYesNo('You need to have the AeroDyn standalone driver v5.0.1. Do you want to download it automatically?', true); end
    if ~tf_install
        tf_choose = askYesNo('Do you want to choose the path to the AeroDyn standalone driver executable?', true);
    end
    if tf_install
        fprintf('Downloading AeroDyn standalone driver ... ')
        dl_dir = fullfile(CADynTurb_dir, 'downloads');
        if ~exist(dl_dir, 'dir'), mkdir(dl_dir); end
        if ispc
            AD_driver = fullfile(dl_dir, 'AeroDyn_Driver_v5.0.1.exe');
            websave(AD_driver, 'https://github.com/OpenFAST/openfast/releases/download/v5.0.1/AeroDyn_Driver.exe');
        else
            AD_driver = fullfile(dl_dir, 'aerodyn_driver_v5.0.1');
            websave(AD_driver, 'https://github.com/jgeisler0303/CADynTurb/releases/download/AeroDyn_v5.0.1/aerodyn_driver');
            system(['chmod a+x ' AD_driver]);
        end               
        fprintf('Done.\n')
    end
    if tf_install || tf_choose
        while true
            if ~isempty(AD_driver)
                if verifyAD_driver(AD_driver)
                    writelines("setenv('AD_DRIVER', '" + strrep(AD_driver, '\', '/') + "')", fullfile(CADynTurb_dir, 'matlab', 'my_configCADynTurb.m'), 'WriteMode', 'append');
                    break
                else
                    fprintf('The path "%s" doesn''t seem to be a valid AeroDyn driver executable.\n', AD_driver)
                end
            end
            if ispc
                [filename, pathname] = uigetfile('*.exe', 'Please choose the location of the "AeroDyn_Driver.exe" file.');
            else
                [filename, pathname] = uigetfile('', 'Please choose the location of the "aerodyn_driver" executable file.');
            end
            if isequal(filename, 0) || isequal(pathname, 0)
                tf_install = false;
                tf_choose = false;
                break
            else
                AD_driver = fullfile(pathname, filename);
            end
        end
    end
    if ~tf_install && ~tf_choose
        if ispc
            error(['Please download the AeroDyn standalone driver v5.0.1. Use of CADynTurb cannot continue before this requirement is met. For Windows you can download it from <a href = "matlab:web(''https://github.com/OpenFAST/openfast/releases/download/v5.0.1/AeroDyn_Driver.exe'')">here</a>. Additionally you need to install the Intel Fortran Compiler Runtime for Windows version 2023.2.4/2021.10.0 from <a href = "matlab:web(''https://www.intel.com/content/www/us/en/developer/articles/tool/compilers-redistributable-libraries-by-version.html'')">here</a>.' newline 'Then set the environment variable "AD_driver" to the full path of the AeroDyn driver executable. Do this by editing the script my_configCADynTurb accordingly.'])
        else
            error(['Please download the AeroDyn standalone driver v5.0.1. Use of CADynTurb cannot continue before this requirement is met. For Ubuntu you can download this program from <a href = "matlab:web(''https://github.com/jgeisler0303/CADynTurb/releases/download/AeroDyn_v5.0.1/aerodyn_driver'')">here</a>.' newline 'Then set the environment variable "AD_driver" to the full path of the AeroDyn driver executable. Do this by editing the script my_configCADynTurb accordingly.'])                   
        end
    end
end
