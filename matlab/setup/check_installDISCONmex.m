function check_installDISCONmex(CADynTurb_dir)
old_dir = pwd;
cd(fullfile(CADynTurb_dir, 'simulator'))
% compiled again if the source has changed
src = {'DISCON_sandbox_mex.cpp', 'discon_interface.h', 'discon_swap.h'};
if recompile(['DISCON_sandbox_mex.' mexext], src)
    clear DISCON_sandbox_mex
    if ispc
        mex -D_USE_MATH_DEFINES LINKLIBS="$LINKLIBS -lws2_32" DISCON_sandbox_mex.cpp
    else
        mex DISCON_sandbox_mex.cpp
    end
end
if ispc
    exeext = '.exe';
else
    exeext = '';
end
prog_name = ['DISCON_sandbox_worker' exeext];
if recompile(prog_name, src)
    if ispc
        compileProg('DISCON_sandbox_mex.cpp', prog_name, src, {'DISCON_SANDBOX_WORKER_MAIN'}, {}, {}, {'ws2_32'})
    else
        compileProg('DISCON_sandbox_mex.cpp', prog_name, src, {'DISCON_SANDBOX_WORKER_MAIN'})
    end
end

cd(old_dir)
