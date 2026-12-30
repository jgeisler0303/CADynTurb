// Unit test of enmpc_states.hpp (built and run by test_enmpcStates.m): full, reduced and permuted MPC
// state lists take the right sources; unknown, duplicate and missing states are rejected.
#include <cstdio>
#include "enmpc_states.hpp"

struct IdxElastic { int bld_flp= 1, bld_edg= 2; };
struct IdxRigid { int tow_fa= 0; };

static int n_bad= 0;
static void check(bool ok, const char *what) { if(!ok) { ++n_bad; std::printf("FAIL %s\n", what); } }

static bool rejects(const char *names, int nx, const char *msg) {
    try { enmpc::StateMap m(names, nx); } catch(const std::exception &e) { return std::string(e.what()).find(msg)!=std::string::npos; }
    return false;
}

int main() {
    using namespace enmpc;
    double src[N_SRC];
    for(int s= 0; s<N_SRC; ++s) src[s]= 10 + s;
    auto is= [&](const char *names, std::vector<double> want) {
        StateMap m(names, (int)want.size());
        std::vector<double> x= m.select(src);
        return x==want && x[m.i_Tgen]==src[S_TGEN] && x[m.i_theta]==src[S_THETA] && x[m.i_dTgen]==src[S_DTGEN] && x[m.i_dtheta]==src[S_DTHETA];
    };
    check(is("tow_fa bld_flp bld_edg Tgen theta vi_a vi_b tow_fa_d bld_flp_d bld_edg_d phi_rot_d dTgen dtheta",
        {10, 12, 14, 17, 18, 21, 22, 11, 13, 15, 16, 19, 20}), "tower, blades, inflow");
    check(is("tow_fa Tgen theta vi_a vi_b tow_fa_d phi_rot_d dTgen dtheta", {10, 17, 18, 21, 22, 11, 16, 19, 20}), "tower, inflow");
    check(is("tow_fa Tgen theta tow_fa_d phi_rot_d dTgen dtheta", {10, 17, 18, 11, 16, 19, 20}), "tower");
    check(is("dtheta phi_rot_d dTgen theta Tgen", {20, 16, 19, 18, 17}), "permuted, rotor only");
    check(rejects("tow_fa Tgen theta phi_rot_d dTgen dtheta gen", 7, "no measurement for MPC state gen"), "unknown name");
    check(rejects("tow_fa tow_fa Tgen theta phi_rot_d dTgen dtheta", 7, "appears twice"), "duplicate name");
    check(rejects("Tgen theta phi_rot_d dTgen dtheta", 6, "does not match"), "wrong number of states");
    check(rejects("tow_fa Tgen theta phi_rot_d dTgen", 5, "does not match"), "missing actuator rate");
    check(rejects("tow_fa Tgen theta dTgen dtheta", 5, "no rotor speed"), "missing rotor speed");
    IdxElastic el; IdxRigid ri;
    check(idx_bld_flp(el, 0)==1 && idx_bld_edg(el, 0)==2 && idx_bld_flp(ri, 0)==-1 && idx_bld_edg(ri, 0)==-1, "optional blade states");
    StateMap mf("bld_flp Tgen theta phi_rot_d dTgen dtheta", 6), mr("tow_fa Tgen theta phi_rot_d dTgen dtheta", 6);
    auto throws= [](const StateMap &m, int a, int b) { try { check_blade_states(m, a, b); } catch(const std::exception &) { return true; } return false; };
    check(throws(mf, -1, -1) && !throws(mf, 1, -1) && !throws(mr, -1, -1), "MPC blade state without EKF state");
    StateMap mi("tow_fa Tgen theta vi_a vi_b phi_rot_d dTgen dtheta", 8);
    auto thr_i= [](const StateMap &m, int i, bool obs) { try { check_inflow_states(m, i, obs); } catch(const std::exception &) { return true; } return false; };
    check(thr_i(mi, -1, false) && thr_i(mr, 3, false) && !thr_i(mi, 3, true) && !thr_i(mr, -1, false), "inflow states without observer");
    if(!n_bad) std::printf("ok\n");
    return n_bad ? 1 : 0;
}
