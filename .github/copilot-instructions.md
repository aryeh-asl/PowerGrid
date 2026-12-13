# PowerGrid – context for GitHub Copilot

MATLAB/Simulink/Simscape toolbox modelling the Israeli transmission grid (approximate, public data):
40 buses (400/161 kV), 61 branches incl. 9 transformers, scenarios 2025 and 2030.
The user writes in Hebrew; reply in Hebrew. README.md (Hebrew) documents everything.

## Layout
- `setup_powergrid.m` – adds all folders to the path. Run first.
- `data/israel_grid.m` – the network (buses, lines, plants, loads, renewables, storage).
- `lib/` – DC/AC power flow, multi-period DC-OPF with storage/HVDC (`run_opf`, `annual_opf`),
  transmission technology comparison (`compare_corridor`, `evaluate_corridor_options`),
  storage siting (`rank_storage_sites`, `optimize_storage`), MATPOWER export, .mdl writer helpers.
- `simulink/` – 3-area frequency model (swing, governors, BESS, AGC): `freq_sim` (reference),
  `export_frequency_mdl` -> `models/IsraelGridFrequency.mdl` (works in R2026a).
- `simscape/` – grid models:
  - `export_grid_mdl` / `build_simscape_model`: Specialized Power Systems (powerlib) – REMOVED in R2026a.
  - `build_ee_grid_model`: Simscape Electrical `ee_lib` builder for R2026a+ (current work).
    Every block value is an expression of struct `GP` from `models/IsraelGrid_params.m`
    (bus/branch tables; `gp_powerflow` re-solves the AC load flow and sets source EMFs).
    Sets parameters by dialog label (`ee_set`) and connects ports by label (`ee_connect`).
    Options: 'breakers' ('trip'|'400'|'all'|'none'), 'formulation' ('freqtime'|'time'),
    'steadystate' (false), 'nbus' N (connected partial model around the swing bus).
  - `run_ee_grid`: timed run (tic/toc per stage, crash-safe log `results/ee_timing.txt`),
    `run_ee_grid('ladder',[5 10 20])` = size test on partial models.
  - `ee_map_xy` (Web Mercator canvas coords used for block placement), `ee_map_background`
    (geobasemap image -> Simulink image annotation behind the blocks), `plot_ee_map(out)` (results on a map,
    time slider). These three are NOT yet tested in MATLAB.
  - `grid_gui`: uifigure GUI - include/exclude substations (table + click on map), pu vs real units,
    Build/Run/Results. Uses `gp_subset(GP, keep)` (reduced GP, connected part with the swing bus, load flow
    re-solved) and builder options 'buses' (model InitFcn re-applies gp_subset) and 'units' ('pu'|'kV' scopes;
    `ee_vscale` converts logged data back to pu). NOT yet tested in MATLAB.
  - Parameter edits are made ONLY through `grid_gui` (loads P/Q, shunt, Pgen/Pres/Pstor, Vset, has_src,
    branch in_service/trip_s, sim options). They are saved by name to `models/grid_settings.json`
    (`grid_settings('load'|'save'|'apply'|'reset')`); `IsraelGrid_params.m` calls `grid_settings('apply', GP)`
    before `gp_powerflow`, so the Simscape model's InitFcn picks them up. Do not hard-code edits in the params file.
  - New buses (consumer / conventional or renewable source / storage) are added in grid_gui's 'Add element' tab and
    saved in `S.added`; `gp_add_element(GP, e)` appends the bus (GP.lat/GP.lon) and a line to the chosen bus
    (median per-km R/L/C of that kV). `gp_coords(GP)` gives coordinates for all buses (builder, maps use it).
  - Distribution network: `gp_distribution(GP, D)` adds below chosen 60..300 kV stations an HV/MV transformer,
    MV busbar ST_MV, feeders ST_F#, distribution centres ST_DC# (MV load + capacitors), MV/LV transformers ST_DT#,
    LV buses ST_LV# (equivalents), moving the station demand down. Settings `S.dist` (`gp_dist_defaults`,
    `gp_dist_names`); applied LAST in grid_settings('apply') unless appdata(0,'grid_settings_nodist') is set
    (grid_gui works on the transmission GP and adds the distribution itself; it passes the bus names to the builder).
  - Transformer taps: per-branch GP.tap (ratio, from side), GP.tap_vset (NaN = fixed, else OLTC target at the to bus),
    GP.tap_step, GP.tap_range (`gp_tap_fields` pads them). gp_powerflow runs an outer tap loop; the builder sets the
    transformer primary rated voltage to GP.tap(k)*GP.kv(from)*1e3 (same turns ratio and referred impedance).
  - `ee_probe`: dumps block parameter/port names of the installed release to `results/ee_probe.txt`.
- `tests/run_tests.m` – 14 tests (also run in GNU Octave).

## R2026a/R2026b facts learned
- Drop-down parameters return enum values, not labels: lines `ee.enum.lines.parameterization3ph.posZeroSeqParam`,
  breakers `ee.enum.switches.breakerBehavior.zeroCrossingDisable`, transformer windings `ee.enum.windingconnection.Yg`;
  Voltage Source `impedance_option` returns 0..4 (default is X/R Ratio – leave it).
- Physical network must contain the Solver Configuration (connected to a grid ground, not a separate one).
- Two-Winding Transformer (Three-Phase): Magnetizing reactance/resistance default to Exclude -> with 2+ transformers
  the core flux/MMF are unsolvable. Builder now includes both at 500 pu (commit 7e4b7a9) – NOT YET VERIFIED.
- Steady-state start (DoDC) failed to converge at 10 buses; default is now zero start.

## Status / next steps
- With the magnetizing branch, 6 and 10 buses simulate in R2026b (10 buses: compile 15 s, init 8 s, exec 1 s).
  Transformer saturation enum in R2026b: ee.enum.transformer_saturation.exclude/include.
- 20 buses (130 blocks) VALIDATED in R2026b: compile 35 s, init 19 s, exec 12 s per 0.2 s simulated;
  last-cycle voltages balanced, HAD400 1.045 pu (load flow 1.030), HAIFA 1.037 (1.010) - partial net, ok.
  Start-up transient visible in the first cycle (zero start). MATLAB reached 8.6 GB, 1.8 GB RAM free.
- Next: full model in a fresh MATLAB: `out = run_ee_grid('rebuild', true, 'timeout', 1800);`
  then open a PR to main.
- MATLAB on the user's machine uses ~5-6 GB; a 20-bus compile once crashed MATLAB (cause not yet known).
- Active branch: `claude/vibrant-wozniak-vyb33j` (not yet merged to `main`).
