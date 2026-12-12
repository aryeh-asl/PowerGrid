%% PowerGrid - Israel electricity grid simulation demo
% Run section by section (Ctrl+Enter) or entirely.  Requires MATLAB with the
% Optimization Toolbox (linprog); the Simscape part needs Simscape
% Electrical.  Also runs in GNU Octave (glpk) except for the Simscape part.
setup_powergrid;
is_octave = exist('OCTAVE_VERSION', 'builtin') > 0;

%% 1. Build the network (scenario 2025 and 2030)
net25 = israel_grid('2025');
net30 = israel_grid('2030');
net_summary(net25);
net_summary(net30);

%% 2. Optimal dispatch for a summer day (2025)
R25 = run_opf(net25, 'seasons', {'summer'});
D = R25.day(1);
fprintf('\n2025 summer day: cost %.1f M$, CO2 %.0f kt, RES share %.1f%%, shed %.0f MWh\n', ...
        D.cost/1e6, D.co2_t/1e3, 100*D.res_share, D.shed_mwh);
fprintf('Congested branches: %s\n', strjoin(D.congested, ', '));
if ~is_octave
    plot_dispatch(R25, 1);
    plot_grid(net25, R25, 1, 20);       % evening peak, 20:00
end

%% 3. Validate the evening peak hour with a full AC power flow
ac_check(R25, 1, 20);

%% 4. 2030: a full year (3 representative days) - curtailment and congestion
[cost30, R30] = annual_opf(net30);
w = [R30.day.weight];
fprintf('\n2030 annual: cost %.0f M$, curtailment %.0f GWh, CO2 %.1f Mt\n', cost30/1e6, ...
        sum([R30.day.curtail_mwh].*w)/1e3, sum([R30.day.co2_t].*w)/1e6);
if ~is_octave, plot_dispatch(R30, 3); plot_grid(net30, R30, 3, 13); end   % spring noon

%% 5. Choosing the transmission technology
% (a) stand-alone engineering-economic comparison of a corridor
compare_corridor(1500, 120);                              % 1.5 GW over 120 km
compare_corridor(800, 25, 'allow_overhead', false);       % urban Gush Dan link
compare_corridor(1000, 300, 'techs', {'hvdc_cable','cable400'});   % e.g. sub-sea link
% (b) system study: new corridor Negev solar (Ashalim) -> centre (Gezer)
evaluate_corridor_options(net30, 'ASHALIM', 'GEZ161', ...
    {'ohl161','cable161','hvdc_ohl','hvdc_cable','ohl400'}, 'circuits', 1);

%% 6. Storage: in the centre vs. in the south
% (a) one 500 MW / 2000 MWh plant - where is it worth the most?
rank_storage_sites(net30, 500, 2000, {'TLV','PETAH','HOLON','JERUSALEM','HAIFA', ...
                                      'ASHALIM','ARAVA','ROTEM','BEERSHEVA'});
% (b) storage in the centre to relieve a tighter (N-1 like) network
rank_storage_sites(net30, 500, 2000, {'TLV','PETAH','HOLON'}, 'line_margin', 0.8);
% (c) let the optimiser decide where and how much to build
%     (with a 60 $/t carbon price; try also 'line_margin', 0.85)
cand = {'TLV','PETAH','HOLON','JERUSALEM','HAIFA','ASHALIM','ARAVA','ROTEM','BEERSHEVA','SDEROT'};
inv = optimize_storage(net30, cand, 'co2_price', 60, 'cost_mw_yr', 70e3);

%% 7. Add your own elements and re-simulate
net = net30;
net = net_add(net, 'stor', 'name', 'BESS Tel Aviv', 'bus', 'TLV', 'p', 600, 'e', 2400);
net = add_corridor(net, 'HVDC Negev-Center', 'ASHALIM', 'KES161', 'hvdc_ohl');
net = net_set(net, 'branch', 'ARAVA-EILAT', 'inservice', false);   % contingency
R = run_opf(net, 'seasons', {'spring'}, 'co2_price', 50);
fprintf('\nCustom case: cost %.1f M$, curtailment %.0f MWh, HVDC peak %.0f MW\n', ...
        R.day(1).cost/1e6, R.day(1).curtail_mwh, max(abs(R.day(1).hvdc(:))));

%% 8. Export to MATPOWER (runpf / runopf) and save the network
out = fullfile(fileparts(mfilename('fullpath')), 'results');
if ~exist(out, 'dir'), mkdir(out); end
export_matpower(net25, fullfile(out, 'case_israel2025.m'));
export_matpower(net30, fullfile(out, 'case_israel2030_spring13h.m'), R30, 3, 13);
save(fullfile(out, 'israel_networks.mat'), 'net25', 'net30');

%% 9. Simscape Electrical grid model (evening peak 2025), parameterised by GP
% R2025b/R2026a and later (Specialized Power Systems removed): ee_lib blocks
if ~is_octave && license('test', 'Power_System_Blocks') && exist('powerlib', 'file') == 4
    mdl = build_simscape_model(net25, R25, 1, 20, 'name', 'IsraelGrid');   % powerlib (old releases)
elseif ~is_octave && license('test', 'Power_System_Blocks')
    mdl = build_ee_grid_model(net25, R25, 1, 20);                          % ee_lib (current)
    % examples of changing parameters (model workspace struct GP):
    % grid_model_set(mdl, 'Pstor_MW', 'TLV', 300);          % storage in Tel Aviv
    % grid_model_set(mdl, 'trip_s', 'TZF400-RHV400', 0.5);   % trip a 400 kV line
    % sim(mdl);
else
    fprintf('\nSimscape Electrical not available - skipping the grid model.\n');
end

%% 10. Frequency dynamics: 3-area model (North / Center / South)
% Reference simulation (works everywhere) ...
FP25 = freq_params(net25, R25, 1, 20);                     % 2025 evening peak
o1 = freq_sim(FP25);                                        % trip 575 MW in the North
o2 = freq_sim(FP25, 'Pbess_MW', [0 500 0]);                 % + 500 MW battery in the centre
fprintf('\n2025 peak, 575 MW trip: nadir %.3f Hz -> with 500 MW centre battery %.3f Hz\n', ...
        o1.nadir_Hz, o2.nadir_Hz);
FP30 = freq_params(net30, R30, 3, 13);                      % 2030 spring noon: low inertia
o3 = freq_sim(FP30, 'Pbess_MW', [0 0 0]);
o4 = freq_sim(FP30);
fprintf('2030 solar noon:        nadir %.3f Hz (no batteries) -> %.3f Hz (with batteries)\n', ...
        o3.nadir_Hz, o4.nadir_Hz);
if ~is_octave
    figure('Color','w'); plot(o3.t, o3.f_coi_Hz, o4.t, o4.f_coi_Hz, 'LineWidth', 1.5); grid on;
    legend('2030 noon, no batteries', '2030 noon, with batteries'); xlabel('s'); ylabel('Hz');
end
% ... and the same model in Simulink, with a parameter dialog (double-click the block)
if ~is_octave && license('test', 'Simulink')
    build_frequency_model(FP30, 'name', 'IsraelGridFrequency');
end
