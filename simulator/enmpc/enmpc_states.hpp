// MPC state names -> their source in the controller (EKF, actuators, inflow observer). The MPC takes the
// subset of the EKF's states that its own model has, by name: an MPC on a smaller model (no flap, edge or
// inflow states) runs on the same EKF. Any other state name is an error.
#ifndef ENMPC_STATES_HPP_
#define ENMPC_STATES_HPP_

#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace enmpc {

enum Src { S_TOW_FA, S_TOW_FA_D, S_FLP, S_FLP_D, S_EDG, S_EDG_D, S_OM, S_TGEN, S_THETA, S_DTGEN, S_DTHETA, S_VI_A, S_VI_B, N_SRC };

struct StateMap {
    std::vector<int> ix;                                          // MPC state -> source code
    int i_Tgen= -1, i_theta= -1, i_dTgen= -1, i_dtheta= -1;       // MPC indices of the actuator states

    // names: blank-separated, in the solver's state order; nx: the solver's number of states
    StateMap() {}
    StateMap(const std::string &names, int nx) {
        static const char *known[N_SRC]= {"tow_fa", "tow_fa_d", "bld_flp", "bld_flp_d", "bld_edg", "bld_edg_d", "phi_rot_d",
            "Tgen", "theta", "dTgen", "dtheta", "vi_a", "vi_b"};
        int at[N_SRC];
        for(int s= 0; s<N_SRC; ++s) at[s]= -1;
        std::istringstream xs(names);
        std::string nm;
        while(xs >> nm) {
            int s= 0;
            while(s<N_SRC && nm!=known[s]) ++s;
            if(s==N_SRC) throw std::runtime_error("enmpc: no measurement for MPC state " + nm);
            if(at[s]>=0) throw std::runtime_error("enmpc: MPC state " + nm + " appears twice");
            at[s]= (int)ix.size();
            ix.push_back(s);
        }
        i_Tgen= at[S_TGEN]; i_theta= at[S_THETA]; i_dTgen= at[S_DTGEN]; i_dtheta= at[S_DTHETA];
        if((int)ix.size()!=nx || i_Tgen<0 || i_theta<0 || i_dTgen<0 || i_dtheta<0)
            throw std::runtime_error("enmpc: mpc_x_names does not match the solver's states");
        if(at[S_OM]<0) throw std::runtime_error("enmpc: the MPC has no rotor speed state");
    }
    bool uses(int s) const { for(size_t i= 0; i<ix.size(); ++i) if(ix[i]==s) return true; return false; }
    // src[N_SRC]: the value of every source -> the MPC's initial state
    std::vector<double> select(const double *src) const {
        std::vector<double> x(ix.size());
        for(size_t i= 0; i<ix.size(); ++i) x[i]= src[ix[i]];
        return x;
    }
};

// Index of an optional EKF state in the estimator's states_idx, -1 if its model has none (rigid blades, no inflow states).
template <class I> auto idx_bld_flp(const I &s, int) -> decltype((int)s.bld_flp) { return (int)s.bld_flp; }
template <class I> int idx_bld_flp(const I &, long) { return -1; }
template <class I> auto idx_bld_edg(const I &s, int) -> decltype((int)s.bld_edg) { return (int)s.bld_edg; }
template <class I> int idx_bld_edg(const I &, long) { return -1; }

template <class I> auto idx_vi_a(const I &s, int) -> decltype((int)s.vi_a) { return (int)s.vi_a; }
template <class I> int idx_vi_a(const I &, long) { return -1; }
template <class I> auto idx_vi_b(const I &s, int) -> decltype((int)s.vi_b) { return (int)s.vi_b; }
template <class I> int idx_vi_b(const I &, long) { return -1; }

// The MPC must not have a blade state that the EKF does not estimate.
inline void check_blade_states(const StateMap &m, int i_flp, int i_edg) {
    if((i_flp<0 && (m.uses(S_FLP) || m.uses(S_FLP_D))) || (i_edg<0 && (m.uses(S_EDG) || m.uses(S_EDG_D))))
        throw std::runtime_error("enmpc: the MPC has a blade state that the EKF model lacks");
}

// Inflow states of the MPC or the EKF need the inflow observer, which is compiled in on request.
inline void check_inflow_states(const StateMap &m, int i_vi_a, bool has_observer) {
    if(!has_observer && (i_vi_a>=0 || m.uses(S_VI_A) || m.uses(S_VI_B)))
        throw std::runtime_error("enmpc: the MPC or the EKF has inflow states, but the DLL was built without inflow observer");
}

}  // namespace enmpc

#endif
