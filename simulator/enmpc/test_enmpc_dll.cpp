// Standalone tests of a DISCON_ENMPC DLL, one process per invocation (the DLL is never loaded into MATLAB).
//   test_enmpc_dll replay <dll> <cfg> <in.csv> <out.csv> [n]
//       open-loop replay through the double-precision API: in.csv rows t,gen_speed,tow_acc,pitch_meas,Tgen_meas,wind_meas
//       (header line skipped); out.csv rows t,Tgen,theta,status,iter,fallback,maxiter
//   test_enmpc_dll reload <dll> <cfg> <in.csv> [n]
//       second-use reproducer: runs the DISCON entry (iStatus 0, 1..., -1, float32 swap) over n samples
//       twice in one process, then dlclose, dlopen and a third run; the three output sequences must be
//       bitwise equal. Exit code 0: no crash and equal outputs.
#include <cstdio>
#ifdef _WIN32
#include <windows.h>
#define RTLD_NOW 0
#define RTLD_LOCAL 0
static void *dlopen(const char *f, int) { return (void*)LoadLibraryA(f); }
static void *dlsym(void *h, const char *n) { return (void*)GetProcAddress((HMODULE)h, n); }
static int dlclose(void *h) { return FreeLibrary((HMODULE)h) ? 0 : 1; }
static const char *dlerror() { static char s[40]; snprintf(s, sizeof(s), "error %lu", GetLastError()); return s; }
#else
#include <dlfcn.h>
#endif
#include <cmath>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

#include "discon_swap.h"

typedef void (*discon_t)(avrSwap_t*, int32_t*, char*, char*, char*);
typedef void *(*create_t)(const char*, char*, int);
typedef int (*step_t)(void*, double, double, double, double, double, double, double*, double*, char*, int);
typedef void (*destroy_t)(void*);

static std::vector<std::vector<double>> read_csv(const std::string &f, size_t n_max) {
    std::ifstream in(f);
    if(!in.is_open()) { fprintf(stderr, "cannot open %s\n", f.c_str()); exit(2); }
    std::vector<std::vector<double>> rows;
    std::string line;
    std::getline(in, line);
    while(rows.size()<n_max && std::getline(in, line)) {
        std::vector<double> r;
        std::stringstream ss(line);
        std::string tok;
        while(std::getline(ss, tok, ',')) r.push_back(strtod(tok.c_str(), nullptr));
        if(r.size()<6) { fprintf(stderr, "short row in %s\n", f.c_str()); exit(2); }
        rows.push_back(r);
    }
    return rows;
}

static void *open_dll(const char *dll) {
    void *h= dlopen(dll, RTLD_NOW | RTLD_LOCAL);
    if(!h) { fprintf(stderr, "dlopen: %s\n", dlerror()); exit(2); }
    return h;
}

static int replay(int argc, char **argv) {
    size_t n= argc>6 ? (size_t)atol(argv[6]) : (size_t)-1;
    auto rows= read_csv(argv[4], n);
    void *h= open_dll(argv[2]);
    create_t create= (create_t)dlsym(h, "enmpc_create");
    step_t step= (step_t)dlsym(h, "enmpc_step");
    destroy_t destroy= (destroy_t)dlsym(h, "enmpc_destroy");
    char msg[1024]= "";
    void *c= create(argv[3], msg, sizeof(msg));
    if(!c) { fprintf(stderr, "enmpc_create: %s\n", msg); return 1; }
    FILE *fo= fopen(argv[5], "w");
    fprintf(fo, "t,Tgen,theta,status,iter,fallback,maxiter\n");
    for(auto &r : rows) {
        double out[2], info[4];
        if(step(c, r[0], r[1], r[2], r[3], r[4], r[5], out, info, msg, sizeof(msg))) {
            fprintf(stderr, "enmpc_step at t = %g: %s\n", r[0], msg);
            fclose(fo); destroy(c); return 1;
        }
        fprintf(fo, "%.17g,%.17g,%.17g,%g,%g,%g,%g\n", r[0], out[0], out[1], info[0], info[1], info[2], info[3]);
    }
    fclose(fo);
    destroy(c);
    dlclose(h);
    printf("replay: %zu samples done\n", rows.size());
    return 0;
}

static bool run_discon(discon_t discon, const char *cfg, const std::vector<std::vector<double>> &rows, std::vector<float> &out) {
    avrSwap_t sw;
    memset(&sw, 0, sizeof(sw));
    char infile[1024], outname[1024]= "", msg[1024]= "";
    strncpy(infile, cfg, sizeof(infile) - 1);
    sw.max_msg_char= sizeof(msg);
    sw.infile_len= strlen(infile);
    int32_t fail= 0;
    out.clear();
    for(size_t i= 0; i<rows.size(); ++i) {
        const auto &r= rows[i];
        sw.current_time= r[0]; sw.gen_speed_meas= r[1]; sw.f_a_acc= r[2]; sw.blade1_pitch= r[3]; sw.gen_torque_meas= r[4]; sw.wind_speed_hub= r[5];
        sw.comm_interval= 0.01;
        if(i==0) {
            sw.sim_status= 0;
            discon(&sw, &fail, infile, outname, msg);
            if(fail<0) { fprintf(stderr, "init: %s\n", msg); return false; }
        }
        sw.sim_status= 1;
        discon(&sw, &fail, infile, outname, msg);
        if(fail<0) { fprintf(stderr, "step t = %g: %s\n", r[0], msg); return false; }
        out.push_back(sw.gen_torque_dem); out.push_back(sw.pitch_coll_dem);
    }
    sw.sim_status= -1;
    discon(&sw, &fail, infile, outname, msg);
    return fail>=0;
}

static int reload(int argc, char **argv) {
    size_t n= argc>5 ? (size_t)atol(argv[5]) : 3000;
    auto rows= read_csv(argv[4], n);
    std::vector<float> o1, o2, o3;
    void *h= open_dll(argv[2]);
    discon_t discon= (discon_t)dlsym(h, "DISCON");
    if(!run_discon(discon, argv[3], rows, o1)) return 1;
    printf("reload: run 1 done (%zu samples)\n", rows.size()); fflush(stdout);
    if(!run_discon(discon, argv[3], rows, o2)) return 1;
    printf("reload: run 2 (same process, same handle) done\n"); fflush(stdout);
    if(dlclose(h)) { fprintf(stderr, "dlclose: %s\n", dlerror()); return 1; }
    h= open_dll(argv[2]);
    discon= (discon_t)dlsym(h, "DISCON");
    if(!run_discon(discon, argv[3], rows, o3)) return 1;
    printf("reload: run 3 (after dlclose/dlopen) done\n");
    dlclose(h);
    bool eq12= o1==o2, eq13= o1==o3;
    printf("reload: outputs run1==run2 %s, run1==run3 %s\n", eq12 ? "yes" : "NO", eq13 ? "yes" : "NO");
    return (eq12 && eq13) ? 0 : 3;
}

int main(int argc, char **argv) {
    if(argc>=6 && !strcmp(argv[1], "replay")) return replay(argc, argv);
    if(argc>=5 && !strcmp(argv[1], "reload")) return reload(argc, argv);
    fprintf(stderr, "usage: test_enmpc_dll replay <dll> <cfg> <in.csv> <out.csv> [n] | reload <dll> <cfg> <in.csv> [n]\n");
    return 2;
}
