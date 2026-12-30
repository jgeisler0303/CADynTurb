// DISCON DLL of the economic MPC with EKF (enmpc::Controller). Built by compileENMPC_DISCON; the controller
// config file (collectENMPCParams, writeModelParams) is ServoDyn's DLL_InFile (accINFILE). All state lives in one Controller object,
// created at iStatus = 0 and destroyed at iStatus = -1, so a second simulation in the same process starts
// from scratch.
// Inputs used: time (avrSWAP 2), generator speed (20), tower-top fore-aft acceleration (53), and, by
// config, blade-1 pitch (4, pitch_meas), and as start values without act0 and ekf_v0 pitch, generator torque (23) and
// hub-height wind speed (27). Outputs: generator torque (47)
// and collective pitch (45, also 42-44), positions for the next step.
// Besides DISCON, the double-precision API enmpc_create/enmpc_step/enmpc_destroy drives the same
// controller without the float32 swap array (component tests).
#include <cstring>
#include <memory>
#include <string>

#include "discon_swap.h"
#include "enmpc/enmpc_controller.hpp"

#ifdef _WIN32
#define DLL_EXPORT __declspec(dllexport)
#else
#define DLL_EXPORT __attribute__((visibility("default")))
#endif

static std::unique_ptr<enmpc::Controller> g_ctrl;

static void set_msg(char *msg, int n, const std::string &s) {
    if(n<=0) return;
    strncpy(msg, s.c_str(), n - 1);
    msg[n-1]= '\0';
}

extern "C" DLL_EXPORT void DISCON(avrSwap_t *sw, int32_t *aviFail, char *accInfile, char *avcOutname, char *avcMsg) {
    (void)avcOutname;
    aviFail[0]= 0;
    int n_msg= (int)sw->max_msg_char;
    int status= (int)std::lround(sw->sim_status);
    try {
        if(status==0) {
            g_ctrl.reset();
            g_ctrl.reset(new enmpc::Controller(std::string(accInfile)));
        }
        if(status==-1) {
            g_ctrl.reset();
            return;
        }
        if(!g_ctrl) throw std::runtime_error("enmpc: DISCON called before initialization");
        double out[2];
        g_ctrl->step(sw->current_time, sw->gen_speed_meas, sw->f_a_acc, sw->blade1_pitch, sw->gen_torque_meas, sw->wind_speed_hub, out);
        sw->gen_torque_dem= (float)out[0];
        sw->pitch_coll_dem= (float)out[1];
        sw->blade1_dem= sw->blade2_dem= sw->blade3_dem= (float)out[1];
        sw->gen_contractor= 1;
        sw->pitch_override= 0;
        sw->torque_override= 0;
        sw->yaw_rate_dem= 0;
        sw->load_meas_request= 0;
    } catch(std::exception &e) {
        aviFail[0]= -1;
        set_msg(avcMsg, n_msg, e.what());
        g_ctrl.reset();
    }
}

extern "C" DLL_EXPORT void *enmpc_create(const char *cfg, char *msg, int n_msg) {
    try {
        return new enmpc::Controller(std::string(cfg));
    } catch(std::exception &e) {
        set_msg(msg, n_msg, e.what());
        return nullptr;
    }
}

// returns 0 on success; out = {Tgen, theta}; info = {status, iter, fallback, maxiter} of the last MPC step
extern "C" DLL_EXPORT int enmpc_step(void *h, double t, double gen_speed, double tow_acc, double theta_meas, double Tgen_meas, double wind_meas,
                                     double *out, double *info, char *msg, int n_msg) {
    try {
        enmpc::Controller *c= static_cast<enmpc::Controller*>(h);
        c->step(t, gen_speed, tow_acc, theta_meas, Tgen_meas, wind_meas, out);
        if(info) { info[0]= c->last.status; info[1]= c->last.iter; info[2]= c->last.fallback; info[3]= c->last.maxiter; }
        return 0;
    } catch(std::exception &e) {
        set_msg(msg, n_msg, e.what());
        return 1;
    }
}

extern "C" DLL_EXPORT void enmpc_destroy(void *h) {
    delete static_cast<enmpc::Controller*>(h);
}
