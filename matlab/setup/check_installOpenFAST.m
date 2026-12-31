function openfast_path = check_installOpenFAST(CADynTurb_dir)
openfast_path = '';
if ~isempty(getenv('OPENFAST'))
    openfast_path = getenv('OPENFAST');
    if ~verifyOpenFAST(openfast_path)
        fprintf('The environment variable "OPENFAST" doesn''t point to a valid OpenFAST v5.0.1 executable.\n')
        % TODO: remove the faulty setenv
        setenv('OPENFAST', '')
    end
end
if isempty(getenv('OPENFAST')) && isunix
    % maybe already built for the AeroDyn driver
    built = fullfile(CADynTurb_dir, '..', 'OpenFAST_v5.0.1', 'build', 'glue-codes', 'openfast', 'openfast');
    if isfile(built) && verifyOpenFAST(built)
        openfast_path = built;
        setenv('OPENFAST', openfast_path)
        writelines("setenv('OPENFAST', '" + openfast_path + "')", fullfile(CADynTurb_dir, 'matlab', 'my_configCADynTurb.m'), 'WriteMode', 'append');
    end
end
if isempty(getenv('OPENFAST'))
    if ispc
        tf_install = askYesNo('You need to have OpenFAST v5.0.1 on your system. Do you want to download that automatically?', true);
    else
        tf_install = askYesNo('You need to have OpenFAST v5.0.1 on your system. Do you want to clone the repository and build it automatically?', true);
    end
    if ~tf_install
        tf_choose = askYesNo('Do you want to choose the path to the OpenFAST version 5.0.1 executable?', true);
    end
    if tf_install
        if ispc
            fprintf('Downloading OpenFAST v5.0.1 ... ')
            openfast_path = fullfile(CADynTurb_dir, 'ref_sim', 'OpenFAST_Double_Release.exe');
            websave(openfast_path, 'https://github.com/OpenFAST/openfast/releases/download/v5.0.1/OpenFAST_Double_Release.exe');
            fprintf('Done.\n')
        else
            build_dir = buildOpenFAST(CADynTurb_dir);
            if ~isempty(build_dir), openfast_path = fullfile(build_dir, 'glue-codes', 'openfast', 'openfast'); end
        end
    end
    if tf_install || tf_choose
        while true
            if ~isempty(openfast_path)
                if verifyOpenFAST(openfast_path)
                    writelines("setenv('OPENFAST', '" + strrep(openfast_path, '\', '/') + "')", fullfile(CADynTurb_dir, 'matlab', 'my_configCADynTurb.m'), 'WriteMode', 'append');
                    break
                else
                    fprintf('The path "%s" doesn''t seem to be a valid OpenFAST v5.0.1 executable.\n', openfast_path)
                end
            end
            if ispc
                [filename, pathname] = uigetfile('*.exe', 'Please choose the location of the "OpenFAST_Double_Release.exe" file.');
            else
                [filename, pathname] = uigetfile('', 'Please choose the location of the openfast v5.0.1 executable file.');
            end
            if isequal(filename, 0) || isequal(pathname, 0)
                tf_install = false;
                tf_choose = false;
                break
            else
                openfast_path = fullfile(pathname, filename);
            end
        end
    end
    if ~tf_install && ~tf_choose
        if ispc
            error(['Please download OpenFAST v5.0.1 from <a href = "matlab:web(''https://github.com/OpenFAST/openfast/releases/download/v5.0.1/OpenFAST_Double_Release.exe'')">here</a>. ' newline ...
                % 'Additionally, you need to install the Intel Fortran redistributable package version 2023.2.4/2021.10.0 which you can download from <a href = "matlab:web(''https://www.intel.com/content/www/us/en/developer/articles/tool/compilers-redistributable-libraries-by-version.html'')">here</a>.' newline ...
                'Finally set the environment variable "OPENFAST" to the full path of the OpenFAST executable. Do this by editing the script my_configCADynTurb accordingly.' newline ...
                'Use of CADynTurb cannot continue before this requirement is met.'])
        else
            error(['Please build the openfast v5.0.1 program by following <a href = "matlab:web(''https://openfast.readthedocs.io/en/main/source/install/index.html#cmake-unix'')">these</a> instructions. ' newline ...
                'Make sure you checkout the v5.0.1 version from the repo ("git checkout v5.0.1").' newline ...
                'Finally set the environment variable "OPENFAST" to the full path of the OpenFAST executable. Do this by editing the script my_configCADynTurb accordingly.' newline ...
                'Use of CADynTurb cannot continue before this requirement is met.'])
        end
    end
end
