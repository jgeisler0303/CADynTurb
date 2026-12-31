function correct = verifyAcados(acados_dir)

if exist(acados_dir, 'dir')
    acados_fully_cloned = exist(fullfile(acados_dir, '.git'), 'file'); % a file in submodules, else a folder
    externals = {'blasfeo' 'catch'  'Clarabel.cpp' 'daqp'  'hpipm'  'hpmpc'  'jsonlab' 'osqp' 'qpdunes' 'qpoases'};
    for i = 1:length(externals)
        % Check if each external dependency exists
        if ~acados_fully_cloned || ~exist(fullfile(acados_dir, 'external', externals{i}, '.git'), 'file')
            error('The acados in "%s" is not complete, its submodules are missing. Please run there: git submodule update --init --recursive', acados_dir)
        end
    end

    sub = submoduleStatus(fileparts(fileparts(fileparts(mfilename('fullpath')))));
    sub = sub(strcmp({sub.path}, 'external/acados'));
    [~, commit] = systemGit(sprintf('-C "%s" rev-parse HEAD', acados_dir));
    if ~strcmp(strtrim(commit), sub.expected)
        warning('CADynTurb:submoduleVersion', ['The acados in "%s" is not the version that was tested with CADynTurb (commit %s). ' ...
            'To use that version, remove ACADOS_INSTALL_DIR from my_configCADynTurb.m, delete the folder external/acados/lib if it exists, and run the setup again.'], ...
            acados_dir, sub.expected(1:8))
    end
else
    correct = false;
    return
end

if isunix
    acadoslib= fullfile(acados_dir, 'lib/libacados.so');
else
    acadoslib= fullfile(acados_dir, 'lib/acados.lib');
end
acados_casadi= fullfile(acados_dir, ['external/casadi-matlab/casadiMEX.' mexext]);

correct = acados_fully_cloned && exist(acadoslib, 'file') && (exist(acados_casadi, 'file') || is_casadi_available());

end

function got_casadi = is_casadi_available()
    got_casadi = 1;
    try
    % check CasADi availibility
        import casadi.*
        test = SX.sym('test');
    catch e
        got_casadi = 0;
    end
end
