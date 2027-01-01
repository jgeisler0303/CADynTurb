# Intro
CADynTurb is a collection of MATLAB functions, C++ source code and Maxima scripts to fully automatically generate simplified wind turbine models and the parameters to match the model behavior with a given OpenFAST model configuration. The models are generated as C++ code, linear and nonlinear MATLAB code and acados (https://docs.acados.org/) python code. The C++ code has its own Solver and can be compiled as a MATLAB mex function or a standalone executable that is able to run a co-simulation with a DISCON controller dll.

The Solver is also able to compute the sensitivity matrices (Jacobians) which makes it possible to integrate the models into optimizations procedures. One such application are state observers. CADynTurb includes special adapter code to directly compile an extended Kalman filter from a generated model. The Kalman filter is compiled as a mex function and includes a special auto-tunig procedure for optimal selection of the process and noise covariance matrices.

The simplified models are composed of a multi-body model with a modal representation of the elastic tower and blades and a modular aerodynamics model based on look-up-tables of the aerodynamic coefficients. The aerodynamics model can include many influences such as tower movement, modal blade excitation, aerodynamic damping of the blades and tower side-side excitation. For further details, please see

* [Multi-body modeling](https://wes.copernicus.org/articles/7/2351/2022/)
* [Multi-body modeling (presentation slides)](https://zenodo.org/record/5148442)
* [Simplified aerodynamics (presentation slides)](https://zenodo.org/record/5148448)

# Getting Started
CADynTurb has an automatic setup and installation process. Clone this repository with git (the zip-file does not contain the other repositories that CADynTurb uses):

```
git clone --recurse-submodules https://github.com/jgeisler0303/CADynTurb.git
```

After an update of CADynTurb (``git pull``) run ``git submodule update --init --recursive``, so that the repositories in the folder ``external`` have the matching versions.

If you have used CADynTurb before: the repositories CADyn, CADynM, FEMBeam, MAMaS, AMPoWS and matlab-toolbox next to the folder of CADynTurb are not used any more. An existing acados is still used if ``ACADOS_INSTALL_DIR`` is set in ``matlab/my_configCADynTurb.m``. If it is not version 0.6.2, the setup tells you how to get the tested version.

Then start MATLAB and open one of the testFAST2CADynTurb_XYZ.m scripts in the models subdirectories. When you run these scripts a setup procedure is initiated that guides you through the download and installation of all required dependencies.

The whole process may take some time, maybe up to two hours, depending on the speed of your computer and internet connection. At each step you are asked if you want to continue. So you have to attend the entire process. If you quit at any time you will get instructions how to continue manually. But you cannot use CADynTurb or get results from the testFAST2CADynTurb_XYZ.m before all setup step have been finished.

The setup was tested with Windows 11, Ubuntu 24.04 and MATLAB 2025a.

It is recommended to start exploring with the ``model/T1/testFAST2CADynTurb_T1.m``.

# Economic model predictive control
The folder ``model/T1_enmpc`` contains a complete economic nonlinear model predictive controller (MPC) for the NREL 5 MW turbine. It weighs the energy sold against the motion of the tower and the wear of pitch system and drivetrain at all wind speeds of normal operation, and it is built from general functions in ``matlab/ocp`` and ``matlab/mpc`` that can be used for other turbines and cost functions. The solver is generated with [acados](https://docs.acados.org/).

Before the first example, add the folder ``matlab`` to the MATLAB path and run the installation including acados once. It asks before each step:

```matlab
addpath('<folder of CADynTurb>/matlab'), savepath
setupCADynTurb(true)
```

Then run the examples in this order (F5):

| Example | Content | Duration |
|---|---|---|
| ``example_T1_enmpc_ocp`` | the optimal control problem: steady-state optimum, transitions between operating points | 5 minutes |
| ``example_T1_enmpc_mpc`` | MPC with a simple turbine model in turbulent wind, with exact and with estimated states | 5 minutes |
| ``example_T1_enmpc_dll`` | MPC as controller DLL in OpenFAST, compared with the standard controller | 8 minutes |

The first run takes about 10 minutes more for the aerodynamic coefficients and about 5 minutes for the reference simulations with OpenFAST, if the setup has not created them. The last two examples run on Linux only.
