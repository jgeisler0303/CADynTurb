// Economic MPC with extended Kalman filter (EKF) as a sampled controller, for the DLL DISCON_ENMPC.cpp and its
// tests; the MPC part works like mpcController.m. One instance per simulation; no globals.
//
// Compile-time binding (defines): OCP_NAME (acados solver name, e.g. T1_mpc), OCP_HEADER (its
// acados_solver_<name>.h), EKF_HEADER (the generated <model>_ekf.hpp of the estimator model),
// optionally ENMPC_INFLOW_OBSERVER for models with inflow states: then the casadi-generated C functions
// enmpc_obs_targets and enmpc_inf_x0 are linked in.
// Everything else comes from the config file (collectENMPCParams).
//
// Timing: call k at t_k = k*dt gets the measurements at t_k and returns the actuator
// positions for t_{k+1}. Every MPC step (n_sub calls) the MPC solves at t_k and its command (positions and
// rates at OCP node 1) is reached by a cubic Hermite over the MPC interval.
#ifndef ENMPC_CONTROLLER_HPP_
#define ENMPC_CONTROLLER_HPP_

#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <deque>
#include <fstream>
#include <iomanip>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

#include "acados_c/ocp_nlp_interface.h"
#include "acados_c/external_function_interface.h"

#define ENMPC_STR_(X) #X
#define ENMPC_STR(X) ENMPC_STR_(X)
#define ENMPC_CAT_(A, B) A##B
#define ENMPC_CAT(A, B) ENMPC_CAT_(A, B)

#include ENMPC_STR(OCP_HEADER)
#include ENMPC_STR(EKF_HEADER)
#include "EKF_autotune.hpp"
#include "enmpc_config.hpp"
#include "enmpc_states.hpp"

#define OCP_FN(suffix) ENMPC_CAT(OCP_NAME, suffix)
typedef ENMPC_CAT(OCP_NAME, _solver_capsule) ocp_capsule_t;

#ifdef ENMPC_INFLOW_OBSERVER
extern "C" {
int enmpc_obs_targets(const double **arg, double **res, long long *iw, double *w, int mem);
int enmpc_inf_x0(const double **arg, double **res, long long *iw, double *w, int mem);
}
#endif

namespace enmpc {

typedef EKF_autotune<EKF_STATES, EKF_SYSTEM> Ekf;

// 3P notch for the MPC's measurements: Tustin, prewarped at w, coefficients per call
class Notch {
public:
    double zeta_p= 0.25, zeta_z= 0.025;
    // u: channels; om: the frequency input (also filtered as the last channel)
    void apply(double t, std::vector<double> &u) {
        int n= (int)u.size();
        double w= 3.0*u[n-1];
        if(!started) {
            double b[3], a[3];
            coef(w, 0.1, b, a);
            z1.resize(n); z2.resize(n);
            for(int i= 0; i<n; ++i) { z1[i]= (b[1] + b[2] - a[1] - a[2])*u[i]; z2[i]= (b[2] - a[2])*u[i]; }
            t_last= t; y_last= u; started= true;
            return;
        }
        double T= t - t_last;
        if(T<=0) { u= y_last; return; }
        double b[3], a[3];
        coef(w, T, b, a);
        std::vector<double> y(n);
        for(int i= 0; i<n; ++i) {
            y[i]= b[0]*u[i] + z1[i];
            double z1n= b[1]*u[i] - a[1]*y[i] + z2[i];
            z2[i]= b[2]*u[i] - a[2]*y[i];
            z1[i]= z1n;
        }
        t_last= t; y_last= y; u= y;
    }
private:
    bool started= false;
    double t_last= 0;
    std::vector<double> z1, z2, y_last;
    void coef(double w, double T, double *b, double *a) const {
        double K= w/std::tan(w*T/2);
        double a0= K*K + 2*zeta_p*w*K + w*w;
        b[0]= (K*K + 2*zeta_z*w*K + w*w)/a0; b[1]= (2*w*w - 2*K*K)/a0; b[2]= (K*K - 2*zeta_z*w*K + w*w)/a0;
        a[0]= 1; a[1]= (2*w*w - 2*K*K)/a0; a[2]= (K*K - 2*zeta_p*w*K + w*w)/a0;
    }
};

// linear interpolation on an increasing grid, x clamped by the caller
inline double interp_lin(const std::vector<double> &x, const double *y, double xq) {
    size_t n= x.size();
    if(xq<=x[0]) return y[0];
    if(xq>=x[n-1]) return y[n-1];
    size_t i= std::upper_bound(x.begin(), x.end(), xq) - x.begin() - 1;
    return y[i] + (y[i+1] - y[i])*(xq - x[i])/(x[i+1] - x[i]);
}

// lambda_E tables (as ocpStoredEnergyLookup): per mean wind vbar(i) a table lamE{i}(omega, v)
struct LamETables {
    std::vector<double> vbar, omega;
    std::vector<std::vector<double>> v;      // per table
    std::vector<std::vector<double>> lam;    // per table, n_omega x n_v column-major
    bool clamp= true;
    double one(int i, double om, double vq) const {
        const std::vector<double> &vg= v[i];
        double o= std::min(std::max(om, omega.front()), omega.back());
        double x= std::min(std::max(vq, vg.front()), vg.back());
        size_t no= omega.size(), nv= vg.size();
        size_t io= std::min<size_t>(std::upper_bound(omega.begin(), omega.end(), o) - omega.begin(), no - 1);
        if(io>0) io--;
        size_t iv= std::min<size_t>(std::upper_bound(vg.begin(), vg.end(), x) - vg.begin(), nv - 1);
        if(iv>0) iv--;
        if(io==no-1) io= no - 2;
        if(iv==nv-1) iv= nv - 2;
        double so= (o - omega[io])/(omega[io+1] - omega[io]);
        double sv= (x - vg[iv])/(vg[iv+1] - vg[iv]);
        const std::vector<double> &L= lam[i];
        auto at= [&](size_t a, size_t b) { return L[a + b*no]; };
        double l0= at(io, iv) + (at(io, iv+1) - at(io, iv))*sv;
        double l1= at(io+1, iv) + (at(io+1, iv+1) - at(io+1, iv))*sv;
        return l0 + (l1 - l0)*so;
    }
    double lookup(double om, double vq, double vb) const {
        double b= std::min(std::max(vb, vbar.front()), vbar.back());
        int i= 0;
        for(int k= 0; k<(int)vbar.size(); ++k) if(vbar[k]<=b) i= k;
        if(vbar.size()==1) { double l= one(0, om, vq); return clamp ? std::min(std::max(l, 0.0), 1.0) : l; }
        if(i==(int)vbar.size() - 1) i--;
        double w= (b - vbar[i])/(vbar[i+1] - vbar[i]);
        double l= (1 - w)*one(i, om, vq) + w*one(i+1, om, vq);
        if(clamp) l= std::min(std::max(l, 0.0), 1.0);
        return l;
    }
};

// EKF in batches: samples are buffered, update()
// steps a freshly constructed filter over the buffer (state, accelerations, P, Q, R carried), the first
// column being the last sample of the previous batch.
class EkfBatch {
public:
    typedef typename Ekf::real_type real_type;
    int nq= Ekf::nbrdof, nx= Ekf::nbrstates, ny= Ekf::nbrout, nu= Ekf::nbrin;
    std::unique_ptr<EKF_SYSTEM> proto;   // parameters (from the config file)
    std::vector<double> q, dq, ddq, P, Q, R, x_ul, x_ll, adapt_scale, fixed_Qxx, fixed_Rxx;
    bool have_ddq= false, have_P= false;
    double T_adapt= 30, ts= 0.01;
    double AbsTol= 1e6, RelTol= 1e6, StepTol= 1e6, hminmin= 1e-8;
    int jac_recalc_step= 10, max_steps= 2;
    int i_Tgen, i_theta, i_dvwind, o_gen_speed, o_tow_acc;
    struct Sample { double t, Tgen, theta, gen_speed, tow_acc; };
    std::vector<Sample> buf;
    double v= NAN;
    std::vector<double> ht, hc;   // wind history: time, cumulative integral
    double hv= NAN;
    int qx[Ekf::nbrdof], dqx[Ekf::nbrdof];

    EkfBatch() {
        int k= 0;
        for(int i= 0; i<Ekf::nbrdof; ++i) {
            qx[i]= -1;
            for(size_t j= 0; j<sizeof(estimated_q)/sizeof(estimated_q[0]); ++j) if(i==estimated_q[j]) { qx[i]= k++; break; }
        }
        for(int i= 0; i<Ekf::nbrdof; ++i) {
            dqx[i]= -1;
            for(size_t j= 0; j<sizeof(estimated_dq)/sizeof(estimated_dq[0]); ++j) if(i==estimated_dq[j]) { dqx[i]= k++; break; }
        }
        i_dvwind= EKF_SYSTEM::inputs_idx.dvwind; i_Tgen= EKF_SYSTEM::inputs_idx.Tgen; i_theta= EKF_SYSTEM::inputs_idx.theta;
        o_gen_speed= EKF_SYSTEM::outputs_idx.gen_speed; o_tow_acc= EKF_SYSTEM::outputs_idx.tow_fa_acc;
    }
    void init(double v0, double om, const double *vi0) {
        q.assign(nq, 0.0); dq.assign(nq, 0.0);
        q[EKF_SYSTEM::states_idx.vwind]= v0;
        const int ia= idx_vi_a(EKF_SYSTEM::states_idx, 0), ib= idx_vi_b(EKF_SYSTEM::states_idx, 0);
        if(ia>=0) q[ia]= vi0[0];
        if(ib>=0) q[ib]= vi0[1];
        dq[EKF_SYSTEM::states_idx.phi_rot]= om;
        v= v0;
    }
    void sample(double t, double Tgen, double theta, double gs, double acc) {
        buf.push_back({t, Tgen, theta, gs, acc});
        if(buf.size()==1) record(t);
    }
    void update() {
        size_t n= buf.size();
        if(n<2) return;
        std::unique_ptr<Ekf> e(new Ekf());
        e->system.param= proto->param;
        e->system.AbsTol= AbsTol; e->system.RelTol= RelTol; e->system.StepTol= StepTol;
        e->system.hminmin= hminmin; e->system.jac_recalc_step= jac_recalc_step; e->system.max_steps= max_steps;
        for(int i= 0; i<nq; ++i) { e->system.q(i)= q[i]; e->system.qd(i)= dq[i]; }
        if(have_ddq) for(int i= 0; i<nq; ++i) e->system.qdd(i)= ddq[i];
        for(int i= 0; i<nx; ++i) { e->x_ul(i)= x_ul[i]; e->x_ll(i)= x_ll[i]; }
        for(int i= 0; i<nx; ++i) for(int j= 0; j<nx; ++j) e->ekfQ(i, j)= Q[i + j*nx];
        for(int i= 0; i<ny; ++i) for(int j= 0; j<ny; ++j) e->ekfR(i, j)= R[i + j*ny];
        if(have_P) for(int i= 0; i<nx; ++i) for(int j= 0; j<nx; ++j) e->ekfSigma(i, j)= P[i + j*nx];
        e->T_adapt= T_adapt;
        for(int i= 0; i<ny; ++i) { e->adaptScale(i)= adapt_scale[i]; e->fixedRxx(i)= fixed_Rxx[i]; }
        for(int i= 0; i<nx; ++i) e->fixedQxx(i)= fixed_Qxx[i];
        for(int i= 0; i<nq; ++i) { e->qx_idx(i)= qx[i]; e->dqx_idx(i)= dqx[i]; }
        e->system.precalcConsts();
        typename Ekf::VecO y;
        for(size_t i= 1; i<n; ++i) {
            e->system.u.setZero();
            e->system.u(i_dvwind)= 0.0;
            e->system.u(i_Tgen)= buf[i-1].Tgen;
            e->system.u(i_theta)= -buf[i-1].theta;   // CADyn pitch sign
            y.setZero();
            y(o_gen_speed)= buf[i].gen_speed;
            y(o_tow_acc)= buf[i].tow_acc;
            e->next(ts, y);
            v= e->system.q(EKF_SYSTEM::states_idx.vwind);
            record(buf[i].t);
        }
        for(int i= 0; i<nq; ++i) { q[i]= e->system.q(i); dq[i]= e->system.qd(i); }
        ddq.assign(nq, 0.0);
        for(int i= 0; i<nq; ++i) ddq[i]= e->system.qdd(i);
        have_ddq= true;
        Q.assign(nx*nx, 0); R.assign(ny*ny, 0); P.assign(nx*nx, 0);
        for(int i= 0; i<nx; ++i) for(int j= 0; j<nx; ++j) { Q[i + j*nx]= e->ekfQ(i, j); P[i + j*nx]= e->ekfSigma(i, j); }
        for(int i= 0; i<ny; ++i) for(int j= 0; j<ny; ++j) R[i + j*ny]= e->ekfR(i, j);
        have_P= true;
        Sample last= buf.back();
        buf.clear(); buf.push_back(last);
    }
    // trailing mean of the estimated wind over Ta
    double mean_over(double t, double Ta) const {
        size_t n= ht.size();
        if(n<2 || t<=ht[0]) return v;
        double t0= std::max(t - Ta, ht[0]);
        auto c= [&](double tq) { return interp_lin(ht, hc.data(), std::min(tq, ht[n-1])); };
        return (c(t) - c(t0))/(std::min(t, ht[n-1]) - t0);
    }
private:
    void record(double t) {
        size_t n= ht.size();
        ht.push_back(t);
        hc.push_back(n>0 ? hc[n-1] + (t - ht[n-1])*(v + hv)/2 : 0.0);
        hv= v;
    }
};

// inflow observer: exponential relaxation to targets held from the previous call
class InflowObs {
public:
    double vi[2]= {0, 0};
    void update(double t, double v, double om, double theta, double tow_d) {
        if(started) for(int i= 0; i<2; ++i) vi[i]= tv[i] + std::exp(-k[i]*(t - t_last))*(vi[i] - tv[i]);
#ifdef ENMPC_INFLOW_OBSERVER
        double in[4]= {v, om, theta, tow_d}, out[4];
        const double *arg[4]= {in, in+1, in+2, in+3};
        double *res[2]= {out, out+2};
        long long iw[64]; double w[4096];
        if(enmpc_obs_targets(arg, res, iw, w, 0)) throw std::runtime_error("enmpc: observer target evaluation failed");
        tv[0]= out[0]; tv[1]= out[1]; k[0]= out[2]; k[1]= out[3];
        if(!started) { vi[0]= tv[0]; vi[1]= tv[1]; }
        t_last= t; started= true;
#else
        (void)t; (void)v; (void)om; (void)theta; (void)tow_d;
#endif
    }
private:
    bool started= false;
    double t_last= 0, tv[2]= {0, 0}, k[2]= {0, 0};
};

struct StepLog {
    double t= 0, time_tot= 0, wall= 0, v= 0, om= 0, vbar= 0, lamE= 0;
    int status= 0, iter= 0, fallback= 0, maxiter= 0;
    std::vector<double> x0, cmd, vnode;
};

class Controller {
public:
    explicit Controller(const std::string &cfg_file) : cfg_file_(cfg_file), C(cfg_file) {
        std::string tag= C.str("codegen_tag", "");
        if(tag!=ENMPC_STR(CODEGEN_TAG))
            throw std::runtime_error(std::string("enmpc: config codegen tag \"") + tag + "\" differs from the DLL's \"" ENMPC_STR(CODEGEN_TAG) "\"");
        dt= C.scalar("dt");
        dt_mpc= C.scalar("dt_mpc");
        n_sub= (int)std::lround(dt_mpc/dt);
        if(std::fabs(n_sub*dt - dt_mpc) > 1e-9*dt_mpc) throw std::runtime_error("enmpc: dt_mpc is not a multiple of dt");
        GB= C.scalar("GBRatio_ctrl");
        pitch_meas= (int)C.scalar("pitch_meas", 0);
        out_lead= (int)C.scalar("out_lead", 0);
        if(out_lead!=0 && out_lead!=1) throw std::runtime_error("enmpc: out_lead must be 0 or 1");
        // to test the robustness: the host gets each output cmd_delay (s) later, which the MPC does not know
        n_cmd_delay= (int)std::lround(C.scalar("cmd_delay", 0)/dt);
        if(n_cmd_delay<0) throw std::runtime_error("enmpc: cmd_delay must be >= 0");
        if(C.has("act0")) { std::vector<double> a= C.vec("act0", 2); act0_cfg= true; a0[0]= a[0]; a0[1]= a[1]; }
        // start torque as a function of the rotor speed: OpenFAST reports the torque 0 in the first step
        if(C.has("start_omega")) {
            start_omega= C.vec("start_omega"); start_Tgen= C.vec("start_Tgen");
            if(start_omega.size()<2 || start_omega.size()!=start_Tgen.size()) throw std::runtime_error("enmpc: start_omega and start_Tgen must have the same length, at least 2");
            for(size_t i= 1; i<start_omega.size(); ++i) if(!(start_omega[i]>start_omega[i-1])) throw std::runtime_error("enmpc: start_omega must increase");
        }
        setup_ekf();
        setup_mpc();
        notch_on= C.scalar("notch_on", 0)!=0;
        notch.zeta_p= C.scalar("notch_zeta_p", 0.25); notch.zeta_z= C.scalar("notch_zeta_z", 0.025);
        // value of stored energy: a table, or the number lambda_E; not needed if it is compiled into the MPC's cost
        has_table= C.has("lamE_v_mean");
        if(i_lam>=0 && !has_table) lambda_E= C.scalar("lambda_E");
        if(has_table) { lt.vbar= C.vec("lamE_v_mean"); lt.omega= C.vec("lamE_omega"); }
        for(size_t i= 0; i<lt.vbar.size(); ++i) {
            std::string s= std::to_string(i + 1);
            lt.v.push_back(C.vec("lamE_v_" + s));
            lt.lam.push_back(C.mat_colmajor("lamE_tab_" + s, (int)lt.omega.size(), (int)lt.v.back().size()));
        }
        lt.clamp= C.scalar("lamE_clamp", 1)!=0;
        lam_min= C.scalar("lamE_min", 0);
        T_avg= C.scalar("T_mean", 300);
        w2_on= C.has("wind_decay_time");   // prediction: the wind returns to its mean; otherwise constant wind
        if(w2_on) tau_w= C.scalar("wind_decay_time");
        if(w2_on && !(tau_w>0)) throw std::runtime_error("enmpc: wind_decay_time must be > 0");
        std::string lf= C.str("log_file", "");
        if(!lf.empty()) {
            log_calls.open(lf + ".calls.csv"); log_mpc.open(lf + ".mpc.csv");
            log_calls << std::setprecision(17); log_mpc << std::setprecision(17);
            log_calls << "k,t,Tgen_out,pitch_out,gen_speed,tow_acc,pitch_meas,Tgen_meas,wind_meas,wall_us,Tgen_undelayed,pitch_undelayed\n";
            log_mpc << "t,status,iterations,fallback,max_iter_reached,time,wall_time,vwind,rot_speed,vwind_mean,lambda_E";
            for(int i= 0; i<nx; ++i) log_mpc << ",x0_" << i;
            for(int i= 0; i<4; ++i) log_mpc << ",cmd_" << i;
            log_mpc << ",v_end";
            for(int i= 0; i<ekf.nq; ++i) log_mpc << ",ekf_q_" << i;
            for(int i= 0; i<ekf.nq; ++i) log_mpc << ",ekf_dq_" << i;
            log_mpc << '\n';
        }
    }
    ~Controller() {
        if(capsule) { OCP_FN(_acados_free)(capsule); OCP_FN(_acados_free_capsule)(capsule); capsule= nullptr; }
    }

    // call at time t (s); returns {Tgen (Nm), theta (rad)} for t + dt (config out_lead 1: the host applies
    // it from t + dt) or for t (out_lead 0: the host applies it from t, as OpenFAST's
    // ServoDyn). Either way the EKF's sample at t uses the position acting at t. Repeated calls at the same
    // sample return the cached output.
    void step(double t, double gen_speed, double tow_acc, double theta_meas, double Tgen_meas, double wind_meas, double out[2]) {
        auto w0= std::chrono::steady_clock::now();
        long k= std::lround(t/dt);
        if(started && k==k_last) { out[0]= y_out[0]; out[1]= y_out[1]; return; }
        if(!started) {
            if(k!=0) throw std::runtime_error("enmpc: the first call must be at t = 0");
            a[0]= act0_cfg ? a0[0] : Tgen_meas;
            if(!act0_cfg && !start_omega.empty())
                a[0]= interp_lin(start_omega, start_Tgen.data(), std::min(std::max(gen_speed/GB, start_omega.front()), start_omega.back()));
            a[1]= act0_cfg ? a0[1] : theta_meas;
            r[0]= r[1]= 0;
        } else if(k!=k_last + 1) throw std::runtime_error("enmpc: calls must come every dt (sample " + std::to_string(k) + " after " + std::to_string(k_last) + ")");
        int j= started ? (int)(k - k_mpc) : 0;   // sample index inside the MPC interval
        double tk= started ? t_mpc + j*dt : 0.0;
        double th_in= pitch_meas ? theta_meas : a[1];
        if(!started) {
            double om= gen_speed/GB, v0= C.has("ekf_v0") ? C.scalar("ekf_v0") : wind_meas, vi0[2]= {0, 0};
            if(!(v0>0)) throw std::runtime_error("enmpc: no start value for the wind (ekf_v0 or a measurement > 0)");
#ifdef ENMPC_INFLOW_OBSERVER
            double in[3]= {v0, om*Rrot/v0, th_in*180/M_PI};
            const double *arg[3]= {in, in+1, in+2};
            double *res[1]= {vi0};
            long long iw[64]; double w[4096];
            if(enmpc_inf_x0(arg, res, iw, w, 0)) throw std::runtime_error("enmpc: inf_x0 evaluation failed");
#endif
            ekf.init(v0, om, vi0);
        }
        // the position acting at t: with a command delay the one computed n_cmd_delay calls earlier
        double a_act[2]= {a[0], a[1]};
        if(n_cmd_delay>0) {
            if(!started) { hist_act.assign(n_cmd_delay, {a[0], a[1]}); hist_y= hist_act; }
            a_act[0]= hist_act.front()[0]; a_act[1]= hist_act.front()[1];
            if(!pitch_meas) th_in= a_act[1];
        }
        ekf.sample(tk, a_act[0], th_in, gen_speed, tow_acc);
        double a_now[2]= {a[0], a[1]};
        if(!started || j==n_sub) {
            kc= started ? kc + 1 : 0;
            t_mpc= kc*dt_mpc;
            k_mpc= k;
            mpc_step(t_mpc, th_in);
            j= 0;
        }
        started= true;
        k_last= k;
        // Hermite from (a_s, r_s) at t_mpc to the command at t_mpc + dt_mpc
        double tau= ((j + 1)*dt)/dt_mpc, T= dt_mpc;
        double tau2= tau*tau, tau3= tau2*tau;
        double h00= 2*tau3 - 3*tau2 + 1, h10= tau3 - 2*tau2 + tau, h01= -2*tau3 + 3*tau2, h11= tau3 - tau2;
        double dh00= (6*tau2 - 6*tau)/T, dh10= 3*tau2 - 4*tau + 1, dh01= (-6*tau2 + 6*tau)/T, dh11= 3*tau2 - 2*tau;
        for(int i= 0; i<2; ++i) {
            double A= as[i]*h00 + T*rs[i]*h10 + cmd[i]*h01 + T*cmd[2+i]*h11;
            double R= as[i]*dh00 + rs[i]*dh10 + cmd[i]*dh01 + cmd[2+i]*dh11;
            a[i]= A; r[i]= R;
        }
        const double *y= out_lead ? a : a_now;
        double yd[2]= {y[0], y[1]}, yd_in[2]= {y[0], y[1]};
        if(n_cmd_delay>0) {   // both histories hold the last n_cmd_delay calls, prefilled with the start position
            hist_act.push_back({a_now[0], a_now[1]}); hist_act.pop_front();
            hist_y.push_back({y[0], y[1]});
            yd[0]= hist_y.front()[0]; yd[1]= hist_y.front()[1]; hist_y.pop_front();
        }
        y= yd;
        y_out[0]= out[0]= y[0]; y_out[1]= out[1]= y[1];
        if(log_calls.is_open()) {
            double us= std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - w0).count();
            log_calls << k << ',' << tk << ',' << y[0] << ',' << y[1] << ',' << gen_speed << ',' << tow_acc << ',' << theta_meas << ',' << Tgen_meas << ',' << wind_meas << ',' << us << ',' << yd_in[0] << ',' << yd_in[1] << '\n';
        }
    }

    StepLog last;
    int n_steps= 0, n_failed= 0, n_maxiter= 0, n_fallback= 0;

private:
    std::string cfg_file_;
    Config C;
    double dt, dt_mpc, GB, Rrot;
    int n_sub;
    int pitch_meas, out_lead;
    int n_cmd_delay= 0;
    std::deque<std::array<double, 2>> hist_act, hist_y;
    bool act0_cfg= false;
    std::vector<double> start_omega, start_Tgen;
    double a0[2];
    // actuator state: position/rate at the current sample, at the MPC step start, command
    double a[2], r[2], as[2], rs[2], cmd[4], y_out[2];
    bool started= false;
    long k_last= -1, k_mpc= 0, kc= 0;
    double t_mpc= 0;
    EkfBatch ekf;
    InflowObs obs;
    Notch notch;
    bool notch_on= false, w2_on= false;
    double tau_w= 1, T_avg= 300, lam_min= 0;
    LamETables lt;
    std::ofstream log_calls, log_mpc;

    // MPC
    ocp_capsule_t *capsule= nullptr;
    ocp_nlp_config *cfg_; ocp_nlp_dims *dims_; ocp_nlp_in *in_; ocp_nlp_out *out_; ocp_nlp_solver *solver_; void *opts_;
    int N, nx, nu, np, max_iter;
    std::vector<double> Sx, Su, p_base, tnode, lbx_e, ubx_e;
    int i_vwind, i_lam= -1;   // positions in the parameter vector; i_lam -1: no parameter lambda_E
    bool has_table= false;
    double lambda_E= 0;
    const int i_flp= idx_bld_flp(EKF_SYSTEM::states_idx, 0), i_edg= idx_bld_edg(EKF_SYSTEM::states_idx, 0);   // -1: not in the EKF
    StateMap map;   // the MPC's states by name (a subset of the EKF's, actuators, observer)
    std::vector<double> prev_x, prev_u;   // last accepted solution, physical, column-major
    bool have_prev= false;
    int n_fail= 0;

    void setup_ekf() {
        ekf.proto.reset(new EKF_SYSTEM());
        ekf.proto->param.setFromFile(cfg_file_, true);
        if(ekf.proto->param.unsetParamsWithMsg()) throw std::runtime_error("enmpc: not all EKF model parameters are in the config file");
        Rrot= C.scalar("Rrot");
        int nx_= ekf.nx, ny_= ekf.ny;
        ekf.Q= C.mat_colmajor("ekf_Q0", nx_, nx_);
        ekf.R= C.mat_colmajor("ekf_R0", ny_, ny_);
        if(C.has("ekf_P0")) { ekf.P= C.mat_colmajor("ekf_P0", nx_, nx_); ekf.have_P= true; }
        ekf.x_ul= C.vec("ekf_x_ul", nx_); ekf.x_ll= C.vec("ekf_x_ll", nx_);
        ekf.adapt_scale= C.vec("ekf_adapt_scale", ny_);
        ekf.fixed_Rxx= C.vec("ekf_fixed_Rxx", ny_);
        ekf.fixed_Qxx= C.vec("ekf_fixed_Qxx", nx_);
        ekf.T_adapt= C.scalar("ekf_T_adapt");
        ekf.ts= C.scalar("dt");
        ekf.AbsTol= C.scalar("ekf_AbsTol"); ekf.RelTol= C.scalar("ekf_RelTol"); ekf.StepTol= C.scalar("ekf_StepTol");
        ekf.hminmin= C.scalar("ekf_hminmin"); ekf.jac_recalc_step= (int)C.scalar("ekf_jac_recalc_step");
        ekf.max_steps= (int)C.scalar("ekf_max_steps");
    }
    void setup_mpc() {
        capsule= OCP_FN(_acados_create_capsule)();
        int st= OCP_FN(_acados_create)(capsule);
        if(st) throw std::runtime_error("enmpc: acados_create returned " + std::to_string(st));
        cfg_= OCP_FN(_acados_get_nlp_config)(capsule);
        dims_= OCP_FN(_acados_get_nlp_dims)(capsule);
        in_= OCP_FN(_acados_get_nlp_in)(capsule);
        out_= OCP_FN(_acados_get_nlp_out)(capsule);
        solver_= OCP_FN(_acados_get_nlp_solver)(capsule);
        opts_= OCP_FN(_acados_get_nlp_opts)(capsule);
        N= dims_->N;
        nx= ocp_nlp_dims_get_from_attr(cfg_, dims_, out_, 0, "x");
        nu= ocp_nlp_dims_get_from_attr(cfg_, dims_, out_, 0, "u");
        Sx= C.vec("mpc_Sx", nx); Su= C.vec("mpc_Su", nu);
        tnode= C.vec("mpc_t", N + 1);
        // parameter vector: mpc_p, in which the entries with a name of their own (mpc_p_names, e.g. cost weights) replace
        // the values at the positions mpc_p_index
        p_base= C.vec("mpc_p");
        np= (int)p_base.size();
        std::istringstream pn(C.str("mpc_p_names", ""));
        std::string nm;
        std::vector<double> pi_;
        if(C.has("mpc_p_names")) pi_= C.vec("mpc_p_index");
        size_t n_named= 0;
        for(; pn >> nm; ++n_named) {
            if(n_named>=pi_.size() || pi_[n_named]<1 || pi_[n_named]>np) throw std::runtime_error("enmpc: mpc_p_index does not fit to mpc_p_names");
            p_base[(int)pi_[n_named] - 1]= C.scalar(nm);
        }
        if(n_named!=pi_.size()) throw std::runtime_error("enmpc: mpc_p_index does not fit to mpc_p_names");
        i_vwind= (int)C.scalar("mpc_i_vwind") - 1;
        i_lam= (int)C.scalar("mpc_i_lambda_E", 0) - 1;
        if(i_vwind<0 || i_vwind>=np || i_lam>=np) throw std::runtime_error("enmpc: mpc_i_vwind or mpc_i_lambda_E outside of mpc_p");
        max_iter= (int)C.scalar("nlp_max_iter");
        ocp_nlp_solver_opts_set(cfg_, opts_, "max_iter", &max_iter);
        if((int)C.scalar("mpc_N")!=N || (int)C.scalar("mpc_nx")!=nx || ocp_nlp_dims_get_from_attr(cfg_, dims_, out_, 0, "p")!=np)
            throw std::runtime_error("enmpc: config MPC dimensions differ from the generated solver");
        int nbx= ocp_nlp_dims_get_from_attr(cfg_, dims_, out_, N, "lbx");
        lbx_e.resize(nbx); ubx_e.resize(nbx);
        ocp_nlp_constraints_model_get(cfg_, dims_, in_, N, "lbx", lbx_e.data());
        ocp_nlp_constraints_model_get(cfg_, dims_, in_, N, "ubx", ubx_e.data());
        map= StateMap(C.str("mpc_x_names", ""), nx);
        check_blade_states(map, i_flp, i_edg);
#ifdef ENMPC_INFLOW_OBSERVER
        const bool has_obs= true;
#else
        const bool has_obs= false;
#endif
        check_inflow_states(map, idx_vi_a(EKF_SYSTEM::states_idx, 0), has_obs);
    }

    void mpc_step(double t0, double th_in) {
        auto w0= std::chrono::steady_clock::now();
        as[0]= a[0]; as[1]= a[1]; rs[0]= r[0]; rs[1]= r[1];
        // measurement chain: EKF -> notch -> observer
        ekf.update();
        typedef EKF_SYSTEM S;
        double m[7]= {ekf.dq[S::states_idx.phi_rot], ekf.q[S::states_idx.tow_fa], ekf.dq[S::states_idx.tow_fa],
            i_flp<0 ? 0.0 : ekf.q[i_flp], i_flp<0 ? 0.0 : ekf.dq[i_flp], i_edg<0 ? 0.0 : ekf.q[i_edg], i_edg<0 ? 0.0 : ekf.dq[i_edg]};
        double v= ekf.q[S::states_idx.vwind];
        double om= m[0];
        if(notch_on) {
            std::vector<double> u(m, m + 7);
            u.push_back(om);
            notch.apply(t0, u);
            for(int i= 0; i<7; ++i) m[i]= u[i];
            om= u[7];
        }
        obs.update(t0, v, om, th_in, m[2]);
        double src[N_SRC];
        src[S_OM]= m[0]; src[S_TOW_FA]= m[1]; src[S_TOW_FA_D]= m[2]; src[S_FLP]= m[3]; src[S_FLP_D]= m[4]; src[S_EDG]= m[5]; src[S_EDG_D]= m[6];
        src[S_TGEN]= as[0]; src[S_THETA]= -th_in; src[S_DTGEN]= rs[0]; src[S_DTHETA]= -rs[1];   // theta of the model is negative towards feather
        src[S_VI_A]= obs.vi[0]; src[S_VI_B]= obs.vi[1];
        std::vector<double> x0= map.select(src);
        double vbar= ekf.mean_over(t0, T_avg);
        double lam= has_table ? std::max(lt.lookup(om, v, vbar), lam_min) : lambda_E;
        // parameters per node: p_base with the predicted wind and lambda_E
        std::vector<double> P(np*(N + 1));
        std::vector<double> vnode(N + 1);
        for(int k= 0; k<=N; ++k) {
            double vk= w2_on ? vbar + (v - vbar)*std::exp(-tnode[k]/tau_w) : v;
            vnode[k]= vk;
            double *p= &P[k*np];
            for(int i= 0; i<(int)p_base.size(); ++i) p[i]= p_base[i];
            p[i_vwind]= vk;
            if(i_lam>=0) p[i_lam]= lam;
        }
        // ocpSolve
        OCP_FN(_acados_reset)(capsule, 1, 0, 0, 0);
        std::vector<double> xs(nx);
        for(int i= 0; i<nx; ++i) xs[i]= x0[i]/Sx[i];
        ocp_nlp_constraints_model_set(cfg_, dims_, in_, out_, 0, "lbx", xs.data());
        ocp_nlp_constraints_model_set(cfg_, dims_, in_, out_, 0, "ubx", xs.data());
        for(int k= 0; k<=N; ++k) {
            int st= OCP_FN(_acados_update_params)(capsule, k, &P[k*np], np);
            if(st) throw std::runtime_error("enmpc: update_params returned " + std::to_string(st));
        }
        std::vector<double> ix_(nx*(N + 1)), iu(nu*N), pi(nx*N, 0.0);
        if(have_prev) {
            for(int k= 0; k<=N; ++k) for(int i= 0; i<nx; ++i)
                ix_[i + k*nx]= (k==0 ? x0[i] : prev_x[i + std::min(k + 1, N)*nx])/Sx[i];
            for(int k= 0; k<N; ++k) for(int i= 0; i<nu; ++i)
                iu[i + k*nu]= prev_u[i + std::min(k + 1, N - 1)*nu]/Su[i];
        } else {
            for(int k= 0; k<=N; ++k) for(int i= 0; i<nx; ++i) ix_[i + k*nx]= x0[i]/Sx[i];
            for(int k= 0; k<N; ++k) for(int i= 0; i<nu; ++i) iu[i + k*nu]= 0.0/Su[i];
        }
        ocp_nlp_set_all(solver_, in_, out_, "x", ix_.data());
        ocp_nlp_set_all(solver_, in_, out_, "u", iu.data());
        ocp_nlp_set_all(solver_, in_, out_, "pi", pi.data());
        ocp_nlp_constraints_model_set(cfg_, dims_, in_, out_, N, "lbx", lbx_e.data());
        ocp_nlp_constraints_model_set(cfg_, dims_, in_, out_, N, "ubx", ubx_e.data());
        int status= OCP_FN(_acados_solve)(capsule);
        int iter= 0; double time_tot= 0;
        ocp_nlp_get(solver_, "sqp_iter", &iter);
        ocp_nlp_get(solver_, "time_tot", &time_tot);
        std::vector<double> X(nx*(N + 1)), U(nu*N);
        for(int k= 0; k<=N; ++k) ocp_nlp_out_get(cfg_, dims_, out_, k, "x", &X[k*nx]);
        for(int k= 0; k<N; ++k) ocp_nlp_out_get(cfg_, dims_, out_, k, "u", &U[k*nu]);
        bool finite= true;
        for(int k= 0; k<=N; ++k) for(int i= 0; i<nx; ++i) { X[i + k*nx]*= Sx[i]; finite= finite && std::isfinite(X[i + k*nx]); }
        for(int k= 0; k<N; ++k) for(int i= 0; i<nu; ++i) { U[i + k*nu]*= Su[i]; finite= finite && std::isfinite(U[i + k*nu]); }
        bool maxit= status==2 && finite;
        const double *xn;
        int fb= 0;
        if(status==0 || maxit || !have_prev) {
            prev_x= X; prev_u= U; have_prev= true; n_fail= 0;
            xn= &prev_x[nx];
        } else {
            fb= 1; n_fail++;
            xn= &prev_x[std::min(n_fail + 1, N)*nx];
        }
        cmd[0]= xn[map.i_Tgen]; cmd[1]= -xn[map.i_theta]; cmd[2]= xn[map.i_dTgen]; cmd[3]= -xn[map.i_dtheta];
        n_steps++; n_maxiter+= maxit; n_fallback+= fb; n_failed+= (status!=0 && !maxit);
        last.t= t0; last.status= status; last.iter= iter; last.time_tot= time_tot; last.fallback= fb; last.maxiter= maxit;
        last.v= v; last.om= om; last.vbar= vbar; last.lamE= lam; last.x0= x0;
        last.cmd.assign(cmd, cmd + 4); last.vnode= vnode;
        last.wall= std::chrono::duration<double>(std::chrono::steady_clock::now() - w0).count();
        if(log_mpc.is_open()) {
            log_mpc << t0 << ',' << status << ',' << iter << ',' << fb << ',' << maxit << ',' << time_tot << ',' << last.wall << ',' << v << ',' << om << ',' << vbar << ',' << lam;
            for(int i= 0; i<nx; ++i) log_mpc << ',' << x0[i];
            for(int i= 0; i<4; ++i) log_mpc << ',' << cmd[i];
            log_mpc << ',' << vnode[N];
            for(int i= 0; i<ekf.nq; ++i) log_mpc << ',' << ekf.q[i];
            for(int i= 0; i<ekf.nq; ++i) log_mpc << ',' << ekf.dq[i];
            log_mpc << '\n';
        }
    }
};

}  // namespace enmpc

#endif
