# CADynTurb – Architecture (agent orientation)

CADynTurb generates **reduced-order wind-turbine models** (multibody + modal tower/blades + LUT aerodynamics) whose parameters are derived automatically from an **OpenFAST** model (`*.fst`). Models are described symbolically (Maxima `.mac`, or MATLAB `model*.m` for CADynM), turned into C++/MATLAB/acados code, and compiled into standalone co-simulators (with DISCON controller DLL), MATLAB mex simulators, EKF state estimators, and acados MPC controllers packaged as DISCON DLLs.

Language mix: MATLAB (orchestration), Maxima (symbolic EOM), C++17 + Eigen (solvers/simulators), acados/CasADi (OCP). Everything is driven from MATLAB scripts; there is no build system (no CMake/Makefile) for this repo itself.

## Top-level layout

| Path | Role |
|---|---|
| `matlab/setupCADynTurb.m` | Entry point for every script. Installs/locates deps, sets env vars, calls `set_path`. |
| `matlab/externalDir.m` | Paths into the repositories in `external/`. |
| `external/` | CADyn, CADynM, MAMaS, FEMBeam, AMPoWS, matlab-toolbox and acados as git submodules (see below). |
| `matlab/set_path.m` | All `addpath` calls (own subdirs + repositories in `external/`). |
| `matlab/configCADynTurb.m` | Template for user config; real one is `matlab/my_configCADynTurb.m` (gitignored, auto-appended by setup with `setenv(...)` lines). |
| `matlab/setup/` | `check_install*` / `verify*` per dependency (`check_installROSCO` only on demand), `setMexCompiler`, `askYesNo`. |
| `matlab/gen/` | Parameter extraction + code generation + compilation (core pipeline). |
| `matlab/sim_data/` | Loading OpenFAST/sim outputs (paths resolved as OpenFAST does, also in `deriveFASTCase` copies; external-control output `.SFunc.outb` as fallback), conversion between OpenFAST channels and model vectors. `deriveFASTCase(fst, out_dir, opts)`: copies an OpenFAST case without touching the source (only changed modules are copied, every quoted path naming an existing file becomes absolute); `opts.set.<module>.<key>` overrides module inputs (`FST`: main file; `{key, value}` cell for keys like `PreCone(1)`), `opts.add_out` appends OutList channels, `opts.TMax`, `opts.external` (ServoDyn PCMode = VSContrl = 4). `deriveROSCOConfig(src, dir, name, params)`: copy of a ROSCO `DISCON.IN` with changed parameters. |
| `matlab/simulation/` | Running simulations: our models as mex, standalone or acados simulation (`run_simulation`, `sim_standalone`, `run_acados_simulation`); sets of OpenFAST reference simulations with AMPoWS (`makeRefSimSet`; without make on Windows), the same cases and wind with another controller DLL (`deriveSimSet`), several sets at once with one limit on the parallel processes (`runSimSets`). On Windows `runSimSets` starts OpenFAST without make. `runParallelMatlab` runs a function for many cases in separate MATLAB processes (for acados solvers and controller DLLs, which exist once per process). |
| `matlab/observer/` | EKF auto-tuning, estimator evaluation, notch filters. |
| `matlab/acados/` | Helpers for acados sim/OCP (param vectors, LUT pitch refs, sim JSON/templates). `newAcadosSolver`: always use it instead of `AcadosOcpSolver` and `AcadosSimSolver`, it releases the previous solver of the same name, whose DLL Windows could not overwrite. |
| `matlab/aerodyn/` | AeroDyn utilities (from SimpleDynInflow, merged with history 2026-12-04): aero data from AeroDyn inputs (`loadAeroData`), quasi-steady BEM coefficient fields via the AeroDyn driver (`aerodynAeroQSField`, `aerodynAeroQSFieldmodal` with modal shapes, `aerodynAeroField`, `calcMeanField`), time-series runs of the driver with uniform wind, rotor speed and pitch series (`aerodynSim`; module overrides via `deriveFASTCase`, `ideal` option = the rotor of the quasi-steady tables without tilt, precone or tower; env `AD_DRIVER`), older driver wrappers `aerodynSimFAST[qs]`, output-list editing (`writeADOutputs`). `aeroCoeff`: coefficient from a table or polynomial, numeric or as CasADi expression; `aeroExtendPitch`, `aeroFitPoly` prepare its data. |
| `matlab/dyninflow/` | Simplified dynamic inflow for rotor-effective coefficients (from SimpleDynInflow, extended): quasi-steady fields of the ideal rotor with radial induction, optionally with Beddoes-Leishman UA in its steady state (`dynInflowQS`); DBEMT step responses via the AeroDyn driver (`dynInflowSteps`); models: fitted correction c = c_qs + D·((1 − v/V)² − (1 − ã)²) with lagged induced velocity (`dynInflowFitA`), frozen-induction blade-element tables (`dynInflowTablesB`), smooth time-constant tables from scattered fits (`dynInflowFitTau`), replay of a model over time series with one or two inflow states (`dynInflowSim`); replay against OpenFAST runs (`dynInflowReplayData`, `dynInflowReplayRun` incl. an AeroDyn-driver ladder) and band-limited error ratio against the quasi-steady model (`dynInflowReplayKPI`). Older SimpleDynInflow scripts: `stepFromNeighboursAD`, `allStepsFromNeighboursAD`, `calcNonlinearity`, `optDynInflowModel` (script), `simDynInflow[FAST]`, `beyond_cp` (needs a `clcd` polar lookup that is not in the repo). |
| `matlab/ocp/` | Definition and solution of optimal control problems (OCPs) for MPC with acados. Order of use: `genAcadosModel` (in `matlab/acados`: generated model with names and parameters), `turbineLimits5MW` and `OcpSettings` (numbers with unit and source), `ocpModelDef`, `ocpLimit`, `ocpInputsToStates`, `ocpAddFilterState`, `ocpAddParameter`, the cost terms in `matlab/ocp/cost` (`ocpEnergyCost`, `ocpRateCost`, `ocpMotionCost`, `ocpPowerRateCost`, `ocpRevolutionCost`), `ocpBuild` (scaling, solver, list of limits and cost terms), `ocpSolve`, `ocpPlotTrajectories`. Definitions are in physical units and refer to signals by name. Design values: `ocpSteadyOptimum`, `ocpStoredEnergyValue` (constant wind), `ocpStoredEnergyTable`/`Lookup`/`ValueTurb` (turbulent wind, dynamic programming), `ocpSoftLimitWeights`, `ocpModalProps`, `ocpRotorInertia`, `ocpExplicitDynamics`, `ocpStateEnvelope` (initial states from simulations). |
| `matlab/mpc/` | The MPC in closed loop. `mpcStartTorque`: start torque of the DLL as a function of the rotor speed. `mpcController`: solver from `ocpBuild` as controller for `simulateController` (in `matlab/simulation`), solves every OCP time step and interpolates in between. Controller DLL for OpenFAST with the same logic and a Kalman filter: `compileENMPC_DISCON` (from the code of `ocpBuild` and `makeEKFMexSource`), `collectENMPCParams` and `writeModelParams` (parameter file; weights, filter and start values can be changed without compiling), `loadENMPCLog`. |
| `matlab/postprocessing/` | Scalar KPIs of simulations: loads and basic statistics (`computeKPIs`, KPI table `kpiDefaults`), control behaviour (`computeControlKPIs`: energy, power ramps, generator speed, pitch and torque activity), solver and wind estimate of an MPC (`computeMPCKPIs`); Weibull weights of wind-speed bins (`kpiWindWeights`); paired comparison of two controllers on the same wind seeds with bootstrap intervals (`kpiPairedCompare`). |
| `matlab/tests/` | Unit tests; run all with `runtests('matlab/tests')` after `setupCADynTurb(true)`. `test_FASTStructureSID` and `test_modelInertia` compare masses and inertia with ElastoDyn's summary (`data/5MW_Land.ED.sum`, read with `readEDSummary`). Model tests stay in `model/<NAME>/`. |
| `matlab/lin_model/` | Linearized turbine evaluation, aero derivatives, Bode. |
| `matlab/plot/` | `plot_timeseries[_cmp|_multi]` – compare timeseries collections by OpenFAST channel name. |
| `model/<NAME>/` | One directory per model variant: `.mac`/`model<NAME>.m` definition, `_Externals.hpp`, optional `_ekf_config.m`, `_acados_external.m`, and `testFAST2CADynTurb*_<NAME>.m` demo/test scripts. Outputs go to `model/<NAME>/generated*/` (gitignored) plus `params.mat` cache. |
| `model/run_all_tests.m` | Runs every `model/*/test*.m` (skips `untested`), logs to diary + saves figs. |
| `model/untested/`, `model/*/untested/` | Experimental / stale; ignore unless asked. |
| `simulator/` | Hand-written C++ runtime shared by all models (see below). |
| `5MW_Baseline/` | NREL 5MW OpenFAST input deck; `5MW_Land_DLL_WTurb.fst` is the default parameter source. `DISCON.dll` is placed here by setup (not in git). |
| `ref_sim/` | `openFAST_config_standard.xlsx`: configuration of the set `5MW-standard`, which the setup creates and which all examples and the scripts in `model/` use: turbulent wind (`1p2_URef-<v>`, IEC Kaimal class A, another seed for each wind speed, unsteady airfoils) and steady wind with a step of 1 m/s (`impulse_URef-<v>`, steady airfoils, no tower influence), each at 8, 13 and 18 m/s, with dynamic inflow. |
| `ref_sim/sets/<set>/` | Reference sets made by `makeRefSimSet(xlsx, set)` (gitignored); with the optional env `CADYNTURB_RESULTS_DIR` they are in `$CADYNTURB_RESULTS_DIR/ref_sim/<set>/` instead (`refSimSetDir`). Never changed after creation. Content: configuration, copy of the turbine files incl. `DISCON.dll`, output list, `provenance.txt` (commits, tool versions, DLL hash), `sim/`, `wind/`. Several wind seeds per wind speed: one DLC row per seed (`1p2k<k>` with Wind-Type `NTM:k<k>`), so the wind files `NTM_k<k>_URef-<v>` stay apart. |

## Model naming convention (`model/`)

`T<n>` tower DOFs (1 = fore-aft, 2 = +side-side) · `B<n>` blade modes (`c` collective, `i` individual per blade) · `G` generator/drivetrain torsion DOF (`phi_gen` or `Dphi_gen`) · suffix:
- *(none)* – simulation model, inputs `[vwind, Tgen, theta]`.
- `_est` – estimator model: `vwind` becomes a state driven by input `dvwind` (random walk); compiled additionally into an EKF mex. Needs `<NAME>_ekf_config.m` (estimated states, bounds, output idx).
- `_opt` – OCP model for acados MPC: `Tgen`, `theta` become states, inputs are their rates.

Current variants: `T0_est, T1, T1_est, T1_opt, T1B1cG, T1B1cG_est, T1B1i, T1B1i_est, T2B1i1cG, T2B2cG, T2B2cG_est`. Start with `T1`. `T1_enmpc` is different: a model predictive controller built from the general functions in `matlab/ocp` and `matlab/mpc` (`T1_enmpc_settings` all design numbers, `T1_enmpc_ocp` the optimal control problem, `T1_enmpc_aero` aerodynamic coefficients, `T1_enmpc_ekf` the Kalman filter with the model `T1_enmpc_est`, `T1_enmpc_dll` the complete controller DLL, `T1_enmpc_gate` one parameter that depends on the mean wind speed). Finished data in the same folder, read and recalculated by the function of the same name: `T1_enmpc_energy_table.mat` (value of stored energy, checked against turbine and limits), `T1_enmpc_envelope.csv` (initial states to test the OCP). Examples: `example_T1_enmpc_ocp`, `example_T1_enmpc_mpc`, `example_T1_enmpc_dll`; the last two use the set `5MW-standard` (`ref_sim/openFAST_config_standard.xlsx`: 8, 13 and 18 m/s) and create it if it is missing.

## Core pipeline

```
OpenFAST .fst ──FAST2CADynTurb──► param struct + tw_sid/bd_sid (SID modal data)   [cached: model/<NAME>/params.mat]
                                       │
<NAME>.mac ──genCode──► (copies .mac, _Externals.hpp, _acados_external.m, writes tw_sid.mac/bd_sid.mac into gen_dir)
                        └► makeCAGEM (CADyn, runs Maxima) ──► gen_dir/<NAME>{_direct.hpp,_ode1.hpp,_descriptor_form.hpp,_param.hpp,_acados.m}, model_indices*.m, model_parameters.m
model<NAME>.m ─genCodeM─► makeCADynM (CADynM, alt. MATLAB-symbolic front-end, gen_dir = generated_M)
                                       │
writeModelParams ──► gen_dir/params.txt (runtime parameters for standalone sim)
                                       │
compileModel ──► sim_<NAME>[_RK1] (exe), <NAME>[_RK1|_descriptor]_mex, <NAME>[_RK1]_ekf_mex (if *_est)
```

`buildModel(model_name, model_dir, gen_dir, files_to_generate, fst_file)` wraps params→genCode→writeModelParams→compileModel (used by `_opt` scripts to ensure dependent sim/EKF models exist). `prepareModel` is an older variant.

### `files_to_generate` tokens → artifacts
| Token | Generated | Compiled into (by `compileModel`) |
|---|---|---|
| `_direct.hpp` | Newmark-beta 2nd-order form | `sim_<NAME>` (from `simulator/standalone_simulator.cpp` + `CADyn/src/NewmarkBeta.hpp`), `<NAME>_mex` (`CADyn/src/CADyn_mex.cpp`), `<NAME>_ekf_mex` (via `makeEKFMexSource` → `<NAME>_ekf_mex.cpp`, `CADyn/src/CADynEKF_mex.hpp`/`EKF_autotune.hpp`) |
| `_ode1.hpp` | condensed 1st-order/RK1 form | `sim_<NAME>_RK1` (`standalone_simulator_RK1.cpp`), `<NAME>_RK1_mex`, `<NAME>_RK1_ekf_mex` (`CADyn/src/CADynEKF_RK1_mex.cpp`) |
| `_descriptor_form.hpp` | descriptor form | `<NAME>_descriptor_mex` |
| `_param.hpp` | parameter struct/loader | all C++ targets |
| `_acados.m` | CasADi model function `<NAME>_acados(param)` | acados OCP/sim (see MPC) |
| `model_indices.m`, `model_indices_ode1.m`, `model_parameters.m` | index variables (`<dof>_idx`, `out_<y>_idx`, `nq/nx/ny`, `dof_names`) and `parameter_names` | used by MATLAB side (`run_simulation`, `convertFAST_CADyn`, `acados_params`, `writeModelParams`) |

Compilation is incremental: `recompile(target, deps)` compares timestamps. Helpers: `compileProg` (g++/MinGW exe or DLL, `win_on_linux` cross-compile flag), `makeMex`, `makeCADynEKFMex`, `CADyn/gen/makeCADynMex`.

### Parameter extraction (`matlab/gen/FAST2CADynTurb.m`)
Reads ElastoDyn main/tower/blade files (matlab-toolbox `FAST2Matlab`/`GetFASTPar`), builds beam FE models and modal SIDs in `FASTStructureSID` (FEMBeam `FEMBeam2SID`, with ElastoDyn's `Adj*` factors on mass and stiffness; then `write_sid_maxima`, `load2struct`), structural damping from ElastoDyn, aero LUTs (`matlab/aerodyn`: `loadAeroData`, `aerodynAeroQSFieldmodal`: cm/ct/cf/ce and derivative tables over λ=1:0.5:13, θ=0:0.5:45°) and mass/geometry scalars. The SID inertia `blade_I0` is about the blade reference at the rotor centre: a rigid blade body placed at its CoG (`Tdisp(0, 0, blade_md0_3_1/blade_mass)`) needs `blade_I0_1_1 - blade_md0_3_1^2/blade_mass` (same for `I0_2_2`). Adds alias fields (`cm_lut`, `ct_lut`, `dcm_dvf_v_lut`, …) that `.mac` `EXT_PARAM` and `aerodynamics.hpp` expect. `tower_modes` arg like `{[1 -2]}`, `blade_modes` like `1`. `FAST2CADynTurb2` = newer, unused variant.

### Model definition (`<NAME>.mac`, CAGEM DSL from CADyn)
Header keys: `STATES`, `INPUTS`, `OUTPUTS`, `EXTERNAL` (functions implemented in C++), `EXT_PARAM` (LUTs/scalars passed to externals), optional `F_EXT`, flags `SIMPLIFY/SMALL_ELAST/WITH_LINEAR/WITH_ACCELERATIONS`. Body list: `mass[i]`, `Ixx..`, `BodyRef[i]`, `TrefG[i]` (transform chains `Tdisp/Trotx/Telast`), elastic bodies via `load(... "tw_sid.mac")`, `elastic_dof`, `ebody`. Then forces/outputs.
`<NAME>_Externals.hpp` sets `#define SYSTEM <NAME>`, feature macros (`THRUST`, `FLAP`, `EDGE`, `ROOT_MOM`, `TOW_SIDE`, `VWIND`, `VTOW`, …) and `#include "aerodynamics.hpp"`, which implements `SYSTEM::calculateExternal()` (bilinear LUT interpolation of cm/ct/derivatives over λ/θ). `<NAME>_acados_external.m` is the CasADi counterpart of the externals.

## `simulator/` (C++ runtime, header-mostly)
- `standalone_simulator.cpp` / `_RK1.cpp`: `main()` of `sim_<NAME>`; model selected at compile time via `-DMODEL_NAME=<NAME>` (includes `<NAME>_direct.hpp`). Reads an OpenFAST `.fst` (`--fast`), params file (`-p params.txt`), wind, calls DISCON DLL, writes `.outb`. CLI via `cxxopts.hpp` (`-t -s -d -o -a(adjust_wind) -r -c`).
- OpenFAST I/O: `fast_input.h`, `fast_parameters.h`, `fast_parent_param.h` (.fst + subfiles), `fast_output.h` (binary `.outb`), `fast_wind*.h` (InflowWind types 1–4: steady/uniform/BTS…).
- Controller: `discon_interface.h` (load Bladed-style DISCON DLL, avrSWAP), `discon_swap.h`. `DISCON_sandbox_mex.cpp` = mex client + worker exe (`DISCON_sandbox_worker`, `-DDISCON_SANDBOX_WORKER_MAIN`) running a DISCON DLL out of process via sockets (built by `check_installDISCONmex`). `DISCON_mex.cpp`, `DISCON_py_dll.cpp` older variants.
- MPC controller DLL: `DISCON_ENMPC.cpp` with `enmpc/` (parameter file, states by name, Kalman filter and MPC steps) and test programs `enmpc/test_*.cpp`; built with `compileENMPC_DISCON`.
- `simulator_standard_sensors.hpp`, `simulator_extra_sensors.hpp`: map model states/outputs to OpenFAST channel names (`RotSpeed`, `YawBrTDxp`, …) so outputs are comparable.
- MPC DISCON DLLs: `DISCON_MPC.cpp`, `DISCON_tracking_MPC.cpp` – include `MPC_DEF` header (`model/<X>_opt/<X>_mpc_def.hpp`), `<X>_est_ekf.hpp` (EKF from `_est` model) + `EKF_autotune.hpp`, acados generated OCP solver, `calc_tracking_references.hpp`.
- `bicubic_spline/`, `server/` (web demo), `test_*.cpp`: auxiliary/tests.

## MATLAB runtime side
- `loadData(fst_or_outb, wind_dir, ...)` → timeseries collection `d` (OpenFAST channels, + wind averages via `add_average_wind`). `loadFAST` low-level reader.
- `sim_standalone(exe, fst, out, opts, win_on_linux, DISCON_dll, DLL_InFile)` runs `sim_<NAME>` and loads result; with `DISCON_dll` it rewrites ServoDyn/.fst copies (matlab-toolbox `Matlab2FAST`/`SetFASTPar`) to use an MPC DLL and copies the acados solver lib next to it.
- `run_simulation(model, d_in, param, opts, step_predict, do_est, Q, R, ...)` drives `<model>_mex` / `<model>_ekf_mex` step by step against a reference `d_in` (`convertFAST_CADyn` maps channels ↔ states/inputs/outputs). `do_est` enables EKF (with auto-tuning via `param.Tadapt`); returns tuned `Q,R`.
- `[d_out, ctrl_log]= simulateController(model, controller, d_in, param)`: closed loop of a controller with the mex model; `d_in` gives wind and start values. The controller interface is described in its help. `disconController` runs a DISCON DLL as such a controller, `mpcController` an MPC, with `ekfEstimator` also with a Kalman filter instead of exact states.
- `run_acados_simulation`, `make_acados_sim`: same with acados integrators.
- `getRefSimSet(set, pattern)` lists the simulations of a set made by `makeRefSimSet`.
- `get_ref_sims(dir, pattern)` lists ref sims with wind speed/yaw parsed from filenames (NaN if absent).
- Uniform wind (`add_uniform_wind`): RAWS = WindSpeed + Gust column, last value held beyond the table (as InflowWind).

## MPC workflow (`model/T1_opt/`, requires `setupCADynTurb(true)`)
1. `genCode('T1_opt.mac', ..., {'model_indices.m','model_parameters.m','_acados.m','_param.hpp'})`; `pitch_ref_lut` adds reference LUTs to `param`.
2. `buildModel` for `T1` (plant sim) and `T1_est` (EKF).
3. Build `AcadosOcp` in MATLAB (`T1_opt_acados(param)`, `acados_params(parameter_names,param)`, costs/constraints, `acados_ocp_settings.m`), `newAcadosSolver` → `c_generated_code/`.
4. `compileMPC_DISCON` → `DISCON_T1[_tracking]_MPC.dll` + `libacados_ocp_solver_T1_opt_acados.so` in gen dir.
5. `sim_standalone(sim_T1, ref.fst, ..., DISCON dll)` compares classic DISCON vs MPC.
Scripts: `_tracking_ocp` (open-loop OCP), `_tracking_mpc[_ekf]` (MATLAB loop), `_tracking_dll[_matlab]` (compiled DLL), `testFAST2CADynTurb_T1_opt.m`. `compileAcados` builds `sim_<NAME>_acados` from `model/<NAME>/sim_<NAME>_acados.cpp`.

## Repositories in `external/` (git submodules)
Each commit of CADynTurb fixes the commits of these repositories (`.gitmodules`, `git submodule status`). `externalDir('CADyn', 'src')` is the only place that knows the paths; `set_path.m` adds them. The path of CADynTurb must not contain spaces/non-ASCII.

- `check_installRepositories` (in the setup) fetches missing submodules and warns if one has another commit than expected; it never changes an existing one. By hand: `git submodule update --init --recursive`.
- acados is large (128 MB) and only needed for the MPC. `update = none` in `.gitmodules` excludes it from the command above; `setupCADynTurb(true)` fetches and builds it (`check_installAcados`). If `ACADOS_INSTALL_DIR` is set in `my_configCADynTurb.m`, that build is used instead, so several copies or worktrees of CADynTurb can share one.
- Each worktree has its own submodules. `git worktree remove` needs `--force` then: check for changes in `external/` first.
- Changing one of the repositories: a submodule has no branch checked out, so first `git -C external/CADyn switch master`, commit and push there, then `git add external/CADyn` and commit in CADynTurb. Before CADynTurb is published: `checkSubmodulesPublic` (in `matlab/setup`).
- After a change of CADyn, `genCode` and `genAcadosModel` generate all models again and `compileModel` compiles them again (`newestFile`).

| Repo (path added) | Used for | Key entry points used here |
|---|---|---|
| **CADyn** (`external/CADyn/gen`; C++ `external/CADyn/src` via include flags; `cagem_path=external/CADyn/gen/cagem.mac`) | Symbolic multibody EOM generator (Maxima) + C++ solvers | `makeCAGEM` (genCode), `makeCADynMex` (compileModel), `templates/cadyn_*.tem`; `src/NewmarkBeta.hpp`, `RK1condensed.hpp`, `CADyn_mex.cpp`, `CADyn_RK1condensed_mex.cpp`, `CADyn_descriptor_mex.cpp`, `CADynEKF_mex.hpp`, `CADynEKF_RK1_mex.cpp`, `EKF.hpp`, `EKF_autotune.hpp` |
| **FEMBeam** (`external/FEMBeam`) | Beam FE → modal Standard Input Data (SID) | `FEMBeam2SID`, `write_sid_maxima` (writes `tw_sid.mac`/`bd_sid.mac` or param `.m`), `load2struct` |
| **matlab-toolbox** (OpenFAST; `FAST2MATLAB`, `MATLAB2FAST`, `Utilities`, `Utilities/compatibility`) | OpenFAST file I/O | `FAST2Matlab`, `Matlab2FAST`, `GetFASTPar`, `SetFASTPar`, `GetFASTPar_Subfile`, `GetFullFileName`, `ReadFASTbinary/text`, `readfile_BTS/WND` |
| **AMPoWS** (`external/AMPoWS/Matlab/pre_processing`) | Batch OpenFAST case generation from Excel (+ IECWind submodule) | `openFAST_preprocessor(xlsx, openfast, turbsim)`, `makeCoherentBTS` |
| **CADynM** (`external/CADynM/toolbox[/utils]`) | Experimental MATLAB-symbolic replacement for CAGEM | `MultiBodySystem`, `RigidBody`, `ElasticBody`, `SID`, `Parameters`, `makeCADynM` (via `genCodeM`); used by `model*/model<NAME>.m` and `testFAST2CADynTurbM_*.m` |
| **MAMaS** (`external/MAMaS/toolbox`) | MATLAB↔Maxima bridge used by CADynM | `MaximaInterface`, `import MAMaS.*` |
| **acados** (`$ACADOS_INSTALL_DIR`, default `external/acados`, v0.6.2; paths `interfaces/acados_matlab_octave`, `external/casadi-matlab`, `examples/.../getting_started`) | OCP/sim solvers + CasADi | `AcadosOcp`, `AcadosOcpSolver`, `AcadosSim`; C libs `acados`, `hpipm`, `blasfeo` linked into MPC DLL |

## OpenFAST version
Only **OpenFAST 5.0.1** is supported (input files, setup, AeroDyn driver); the tag `openfast-3.3` marks the last state for 3.3. Keywords that changed: `WakeMod` -> `Wake_Mod` and `DBEMT_Mod` (0 = no dynamic inflow), `AFAeroMod` -> `UA_Mod` and `AoA34` (True with unsteady airfoils, False with steady ones). `SetFASTPar` and AMPoWS ignore unknown keywords without an error; use `setExistingFASTPar`, and `makeRefSimSet`/`deriveSimSet` check the configuration with `checkSimSetConfig`.

## Setup & environment
`setupCADynTurb(acados_wanted=false)` is idempotent per MATLAB session (`CADYNTURB_SETUP` = `SUCCESS` / `SUCCESS_WITH_ACADOS`). Order: `my_configCADynTurb` → `checkMatlabLib` (Linux: offers to rename MATLAB's `libstdc++`; errors under `matlab -batch` if the lib is present) → git → repos → Maxima → compiler → AeroDyn driver → Eigen3 → [acados] → `set_path` → optional OpenFAST/TurbSim (skip with `NO_REF_SIM=true`) → `setMexCompiler` → `check_installDISCONmex` → acados linker env (rpath / `acados_env_variables_windows`) → set `5MW-standard` (`makeRefSimSet`, if missing). Interactive (`askYesNo`, `uigetdir`): **not suitable for unattended runs on a fresh machine**.

Env vars: `maxima_path`, `cagem_path`, `EIGEN3`, `CPP` (selected mex C++ compiler), `AD_DRIVER`, `OPENFAST`, `TURBSIM`, `ACADOS_INSTALL_DIR`, `ACADOS_MEX_FLAGS`, `LD_RUN_PATH`, `ENV_RUN`, `NO_REF_SIM`, `CADYNTURB_DIR`, `CADYNTURB_SETUP`. Base-workspace var `CADynTurb_dir` is also assigned.

## Test/demo script conventions
- `model/T1_enmpc/example_*.m`: run as a whole (F5) or by section, no `TEST_MODE`; they need `matlab/` on the path. New examples should follow this style. The rest of this section is about the older scripts.
- Scripts `model/<NAME>/testFAST2CADynTurb[M|_acados|...]_<NAME>.m` must be run whole once (F5) so `mfilename` resolves; they then **return early unless `TEST_MODE` is true** (`if ~exist('TEST_MODE','var') || ~TEST_MODE; return; end`); the remaining cells are meant for interactive Ctrl+Enter. Set `TEST_MODE=true` in the workspace to run end-to-end. Note `run_all_tests.m` does `clear all` before each script.
- They `cd` into `model_dir` / `gen_dir` (mex and generated `.m` files are found via cwd); keep that in mind when editing.
- Typical check: compare model vs OpenFAST with `plot_timeseries_cmp(d_sim, d_FAST, {'RAWS','BlPitchC','LSSTipVxa','GenTq','YawBrTDxp'})`.
- Delete `model/<NAME>/params.mat` to force parameter re-extraction after changing the `.fst` or `FAST2CADynTurb`.

## Where to change what
- New model variant: copy a `model/<NAME>/` dir, edit `.mac` (+`_Externals.hpp` feature macros, `_ekf_config.m` for `_est`), adapt the test script's `model_name`/`files_to_generate`.
- Aero external behaviour: `simulator/aerodynamics.hpp` (C++) and `model/*/<NAME>_acados_external.m` (CasADi) – keep consistent.
- New parameters from OpenFAST: `matlab/gen/FAST2CADynTurb.m` (+ `EXT_PARAM` in `.mac`).
- Output channel mapping: `simulator/simulator_*_sensors.hpp` and `matlab/sim_data/convertFAST_CADyn.m`.
- Code generator internals/templates: `external/CADyn/gen` (submodule).
