// Controller config file of the economic MPC DLL (DISCON_ENMPC): text in the format of writeModelParams.
// An entry starts with a name and its first row of values; each further line that starts with a number
// is a further row. A value that does not parse as a number makes the entry a string (rest of the line).
// Lines starting with '#' or '*' are comments. The generated CADyn parameter classes read the same file
// (setFromFile with skipUnknown), so model parameters and controller settings share one file.
#ifndef ENMPC_CONFIG_HPP_
#define ENMPC_CONFIG_HPP_

#include <cstdlib>
#include <fstream>
#include <map>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace enmpc {

struct Entry {
    int rows= 0, cols= 0;
    std::vector<double> v;   // row-major
    std::string s;
    bool is_string= false;
};

class Config {
public:
    explicit Config(const std::string &file) {
        std::ifstream in(file);
        if(!in.is_open()) throw std::runtime_error("enmpc: cannot open config file \"" + file + "\"");
        std::string line, cur;
        while(std::getline(in, line)) {
            std::istringstream iss(line);
            std::string tok;
            if(!(iss >> tok) || tok[0]=='#' || tok[0]=='*') continue;
            double x;
            if(is_number(tok, x)) {
                if(cur.empty() || map_[cur].is_string) throw std::runtime_error("enmpc: config row without a name: " + line);
                add_row(map_[cur], line, cur);
                continue;
            }
            cur= tok;
            if(map_.count(cur)) throw std::runtime_error("enmpc: duplicate config entry \"" + cur + "\"");
            Entry &e= map_[cur];
            std::string rest;
            std::getline(iss, rest);
            size_t b= rest.find_first_not_of(" \t\r");
            rest= b==std::string::npos ? "" : rest.substr(b, rest.find_last_not_of(" \t\r") - b + 1);
            std::istringstream r2(rest);
            std::string first;
            if(r2 >> first && !is_number(first, x)) { e.is_string= true; e.s= rest; continue; }
            add_row(e, rest, cur);
        }
    }

    bool has(const std::string &n) const { return map_.count(n) > 0; }
    const Entry &get(const std::string &n) const {
        auto it= map_.find(n);
        if(it==map_.end()) throw std::runtime_error("enmpc: config entry \"" + n + "\" missing");
        return it->second;
    }
    double scalar(const std::string &n) const {
        const Entry &e= get(n);
        if(e.is_string || e.v.size()!=1) throw std::runtime_error("enmpc: config entry \"" + n + "\" is not a scalar");
        return e.v[0];
    }
    double scalar(const std::string &n, double def) const { return has(n) ? scalar(n) : def; }
    std::vector<double> vec(const std::string &n, size_t len= 0) const {
        const Entry &e= get(n);
        if(e.is_string) throw std::runtime_error("enmpc: config entry \"" + n + "\" is a string");
        if(len && e.v.size()!=len)
            throw std::runtime_error("enmpc: config entry \"" + n + "\" has " + std::to_string(e.v.size()) + " values, expected " + std::to_string(len));
        return e.v;
    }
    // column-major copy of a rows x cols matrix
    std::vector<double> mat_colmajor(const std::string &n, int rows, int cols) const {
        const Entry &e= get(n);
        if(e.rows!=rows || e.cols!=cols)
            throw std::runtime_error("enmpc: config entry \"" + n + "\" is " + std::to_string(e.rows) + "x" + std::to_string(e.cols) +
                ", expected " + std::to_string(rows) + "x" + std::to_string(cols));
        std::vector<double> m(rows*cols);
        for(int r= 0; r<rows; ++r) for(int c= 0; c<cols; ++c) m[r + c*rows]= e.v[r*cols + c];
        return m;
    }
    std::string str(const std::string &n, const std::string &def) const {
        if(!has(n)) return def;
        const Entry &e= get(n);
        if(!e.is_string) throw std::runtime_error("enmpc: config entry \"" + n + "\" is not a string");
        return e.s;
    }

private:
    std::map<std::string, Entry> map_;

    static bool is_number(const std::string &t, double &x) {
        char *end= nullptr;
        x= std::strtod(t.c_str(), &end);
        return end!=t.c_str() && *end=='\0';
    }
    static void add_row(Entry &e, const std::string &line, const std::string &name) {
        std::istringstream iss(line);
        std::string tok;
        int n= 0;
        double x;
        while(iss >> tok) {
            if(!is_number(tok, x)) throw std::runtime_error("enmpc: config entry \"" + name + "\": not a number: " + tok);
            e.v.push_back(x);
            ++n;
        }
        if(e.rows==0) e.cols= n;
        else if(n!=e.cols) throw std::runtime_error("enmpc: config entry \"" + name + "\": rows of different length");
        e.rows++;
    }
};

}  // namespace enmpc

#endif
