# PowerGrid – context for GitHub Copilot

MATLAB/Simulink/Simscape toolbox modelling the Israeli transmission grid (approximate, public data):
40 buses (400/161 kV), 61 branches incl. 9 transformers, scenarios 2025 and 2030.
The user writes in Hebrew; reply in Hebrew. README.md (Hebrew) documents everything; `docs/` holds the
academic write-up (see below).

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
  - `build_ee_grid_model`: Simscape Electrical `ee_lib` builder for R2026a+ (the current grid model).
    Every block value is an expression of struct `GP` from `models/IsraelGrid_params.m`
    (bus/branch tables; `gp_powerflow` re-solves the AC load flow and sets source EMFs).
    Sets parameters by dialog label (`ee_set`) and connects ports by label (`ee_connect`).
    Options: 'breakers' ('trip'|'400'|'all'|'none'), 'formulation' ('freqtime'|'time'),
    'steadystate' (false), 'nbus' N (connected partial model around the swing bus),
    'buses' (cell of substation names, via gp_subset), 'units' ('pu'|'kV'), 'measure' (e.g. 'all').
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
- `models/` – ready models and parameter files: `IsraelGrid.mdl` (powerlib, up to R2025b), `IsraelGridFrequency.mdl`,
  `IsraelGrid_params.m`, `IsraelGridFrequency_params.m`. Also tracked in git (merged in PR #8, at the user's request):
  built `IsraelGridSimscape*.slx` models, the map image `israel_map_streets-light.png`, and `grid_settings.json`
  (the GUI settings; currently equal to the defaults). The GUI rewrites `grid_settings.json` on every edit and the
  model applies it on every run, so edits show up in `git status`: do not commit personal settings edits unless the
  user asks.
- `tests/run_tests.m` – 18 tests (all pass in GNU Octave 8.4): 1–13 base toolbox; 14 `gp_subset`, 15 `grid_settings`,
  16 `gp_add_element`, 17 `gp_distribution`, 18 transformer taps.
- `docs/` – academic write-up in Hebrew (`thesis_chapter_he.md` is the source; `thesis_chapter_he.docx` is generated
  from it with `pandoc thesis_chapter_he.md -o thesis_chapter_he.docx --toc --toc-depth=2 -M toc-title="תוכן עניינים"`)
  and references (`references.ris` for ProQuest RefWorks, `references.bib`). Chapters 11–12 cover the GUI and the
  distribution network; chapter 13 is the subsea-cable vs. centre-storage study. `docs/sources/` holds the full
  output of the study runs. When behaviour of the code changes, update README.md and, where relevant, the write-up.
- `studies/subsea_vs_storage.m` – study script (not on the default path: `addpath studies`). Compares a 900 MW
  subsea HVDC cable from RUT400 to three central landings with 900 MW storage in Gush Dan, and solves the joint
  investment problem by enumerating the cable decision with one `run_opf(...,'invest_storage',...)` LP each.
  Takes ~2 min in Octave. Its numbers are quoted in chapter 13: re-run and update the chapter if it changes.

## R2026a/R2026b facts learned
- Drop-down parameters return enum values, not labels: lines `ee.enum.lines.parameterization3ph.posZeroSeqParam`,
  breakers `ee.enum.switches.breakerBehavior.zeroCrossingDisable`, transformer windings `ee.enum.windingconnection.Yg`;
  Voltage Source `impedance_option` returns 0..4 (default is X/R Ratio – leave it).
- Physical network must contain the Solver Configuration (connected to a grid ground, not a separate one).
- Two-Winding Transformer (Three-Phase): Magnetizing reactance/resistance default to Exclude -> with 2+ transformers
  the core flux/MMF are unsolvable. Builder includes both at 500 pu (commit 7e4b7a9); with it, 6, 10 and 20 buses
  simulate in R2026b (see Status).
- Steady-state start (DoDC) failed to converge at 10 buses; default is now zero start.

## Status / next steps
- With the magnetizing branch, 6 and 10 buses simulate in R2026b (10 buses: compile 15 s, init 8 s, exec 1 s).
  Transformer saturation enum in R2026b: ee.enum.transformer_saturation.exclude/include.
- 20 buses (130 blocks) VALIDATED in R2026b: compile 35 s, init 19 s, exec 12 s per 0.2 s simulated;
  last-cycle voltages balanced, HAD400 1.045 pu (load flow 1.030), HAIFA 1.037 (1.010) - partial net, ok.
  Start-up transient visible in the first cycle (zero start). MATLAB reached 8.6 GB, 1.8 GB RAM free.
- Not yet run in MATLAB: `grid_gui`, `ee_map_background`, `plot_ee_map`, and the distribution network in Simscape
  (their computational parts are covered by tests 14–18).
- Next: full model (40 buses) in a fresh MATLAB: `out = run_ee_grid('rebuild', true, 'timeout', 1800);`.
- MATLAB on the user's machine uses ~5-6 GB; a 20-bus compile once crashed MATLAB (cause not yet known).
- All work is merged into `main` (PRs #1–#8, last on 2026-12-13). Start new work on a branch from `main` and merge
  through a pull request.
