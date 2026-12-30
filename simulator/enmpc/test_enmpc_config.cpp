// Prints config entries as read by enmpc_config.hpp, for test_collectENMPCParams.
// usage: test_enmpc_config <cfg> <name>:<s|v|m<rows>x<cols>|t> ...   (scalar, vector, matrix column-major, text)
#include <cstdio>
#include <cstring>
#include <string>
#include "enmpc_config.hpp"

int main(int argc, char **argv) {
    try {
        enmpc::Config C(argv[1]);
        for(int i= 2; i<argc; ++i) {
            std::string a(argv[i]);
            size_t k= a.find(':');
            std::string n= a.substr(0, k), t= a.substr(k + 1);
            std::vector<double> v;
            if(t=="s") v= {C.scalar(n)};
            else if(t=="v") v= C.vec(n);
            else if(t[0]=='m') { int r, c; std::sscanf(t.c_str(), "m%dx%d", &r, &c); v= C.mat_colmajor(n, r, c); }
            else { std::printf("%s|%s|\n", n.c_str(), C.str(n, "").c_str()); continue; }
            std::printf("%s", n.c_str());
            for(double x : v) std::printf(" %a", x);
            std::printf("\n");
        }
    } catch(const std::exception &e) { std::printf("error: %s\n", e.what()); return 2; }
    return 0;
}
