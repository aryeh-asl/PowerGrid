function run_tests()
%RUN_TESTS  Basic regression tests of the PowerGrid toolbox (MATLAB / Octave).
addpath(fileparts(fileparts(mfilename('fullpath')))); setup_powergrid;
n = 0;
% data integrity
net = israel_grid('2025');
assert(numel(net.bus) == 40 && numel(net.branch) == 61);
assert(abs(sum([net.load.p]) - 17000) < 5);
n = n + 1;
% DC power flow: injections balance, flows conserve power
inj = zeros(numel(net.bus),1); inj(bus_idx(net,'RUT400')) = 500; inj(bus_idx(net,'TLV')) = -500;
r = dc_powerflow(net, inj);
[~, ~, A] = dc_matrices(net);
bal = A' * r.flow_mw;
assert(abs(bal(bus_idx(net,'TLV')) + 500) < 1e-6);
n = n + 1;
% OPF 2025 summer: feasible, no shedding, prices sensible
R = run_opf(net);
D = R.day(1);
assert(D.shed_mwh < 1, 'unexpected load shedding');
assert(all(D.loading(:) <= 1 + 1e-6), 'branch limit violated');
assert(abs(sum(D.pg(:)) + sum(D.dis(:)) - sum(D.ch(:)) - sum(D.load(:))) < 1e-3);
assert(min(D.lmp(:)) > -1 && max(D.lmp(:)) < 1000);
n = n + 1;
% AC power flow converges with realistic losses
a = ac_check(R, 1, 20);
assert(a.converged && a.losses_mw > 0 && a.losses_mw < 0.06*sum(D.load(:,20)));
n = n + 1;
% storage: adding storage never increases cost
net2 = net_add(net, 'stor', 'name', 'T', 'bus', 'TLV', 'p', 500, 'e', 2000);
R2 = run_opf(net2);
assert(R2.total_cost <= R.total_cost + 1);
n = n + 1;
% storage SOC respects limits and cycles
k = numel(R2.stor_names);
assert(all(R2.day(1).soc(k,:) <= 2000 + 1e-6) && R2.day(1).soc(k,end) >= 1000 - 1e-6);
n = n + 1;
% HVDC corridor transfers power
net3 = add_corridor(israel_grid('2030'), 'H', 'ASHALIM', 'KES161', 'hvdc_ohl');
R3 = run_opf(net3, 'seasons', {'spring'});
assert(max(abs(R3.day(1).hvdc(:))) > 100);
n = n + 1;
% transmission comparison: long corridor -> OHL, urban -> cable
o = compare_corridor(1500, 120);
assert(strcmp(o(1).key, 'ohl400'));
o = compare_corridor(800, 25, 'allow_overhead', false);
assert(any(strcmp(o(1).key, {'cable161','cable400'})));
n = n + 1;
% storage investment LP runs
[inv, ~] = optimize_storage(israel_grid('2030'), {'ASHALIM','TLV'}, 'cost_mw_yr', 20e3);
assert(sum(inv.mw) > 0);
n = n + 1;
% MATPOWER export dimensions
mpc = export_matpower(net);
assert(size(mpc.bus,1) == 40 && size(mpc.branch,2) == 13 && size(mpc.gen,2) == 21);
n = n + 1;
% frequency model: battery improves the nadir, AGC restores 50 Hz
FP = freq_params(net, R, 1, 20); FP.t_end = 120;
o1 = freq_sim(FP); o2 = freq_sim(FP, 'Pbess_MW', [0 500 0]);
assert(o1.nadir_Hz < 50 && o1.nadir_Hz > 48.5 && o2.nadir_Hz > o1.nadir_Hz);
o3 = freq_sim(FP, 'dP_MW', [300 0 0]);      % within the North's reserve
assert(abs(o3.f_ss_Hz - 50) < 0.005);
n = n + 1;
% Simscape parameter struct is complete
GP = grid_params(net, R, 1, 20);
assert(numel(GP.Pload_MW) == 40 && numel(GP.trip_s) == 61 && abs(sum(GP.Pload_MW) - sum(D.load(:,20))) < 1e-6);
n = n + 1;
% exported .mdl models: files written, parameter scripts load and converge
tmp = tempname; mkdir(tmp);
export_frequency_mdl(FP, tmp, 'TestFreq');
export_grid_mdl(net, R, 1, 20, tmp, 'TestGrid');
assert(exist(fullfile(tmp, 'TestFreq.mdl'), 'file') && exist(fullfile(tmp, 'TestGrid.mdl'), 'file'));
run(fullfile(tmp, 'TestGrid_params.m'));
assert(GP.converged && GP.losses_MW > 0);
run(fullfile(tmp, 'TestFreq_params.m'));
assert(isequal(FP.dP_MW, [575 0 0]));
n = n + 1;
% station selection (gp_subset): full set = original load flow; isolated bus dropped;
% swing bus removed -> largest generator takes over
[G, inf1] = gp_subset(GP, true(numel(GP.bus), 1), true);
assert(max(abs(G.V_pu - GP.V_pu)) < 1e-9 && isempty(inf1.dropped));
[G, inf2] = gp_subset(GP, {'HAD400','HAG400','HAD161','HAG161','HAIFA','EILAT'}, true);
assert(numel(G.bus) == 5 && isequal(inf2.dropped, {'EILAT'}) && G.converged);
assert(all(G.from >= 1 & G.from <= 5 & G.to >= 1 & G.to <= 5));
G = gp_subset(GP, ~strcmp(GP.bus, GP.slack), true);
assert(~strcmp(G.slack, GP.slack) && G.converged);
n = n + 1;
% GUI settings (grid_settings): saved edits are applied by name, reset removes them
f = grid_settings('file'); bak = '';
if exist(f, 'file'), bak = [tempname '.json']; copyfile(f, bak); end
restore = onCleanup(@() restore_settings(f, bak));   % also when a test fails
S.bus = struct('name', {{'HAIFA'; 'NOSUCH'}}, 'include', [true; false], 'Pload_MW', [1234; 5], ...
    'has_src', [true; false]);
S.branch = struct('name', {GP.branch(1)}, 'in_service', false, 'trip_s', 0.05);
S.sim = struct('stop_s', 0.3, 'units', 'real');
grid_settings('save', S);
L = grid_settings('load');
G = grid_settings('apply', GP);
ih = strcmp(GP.bus, 'HAIFA');
assert(G.Pload_MW(ih) == 1234 && isequal(G.Pload_MW(~ih), GP.Pload_MW(~ih)));
assert(~G.in_service(1) && G.trip_s(1) == 0.05 && G.stop_s == 0.3 && strcmp(L.sim.units, 'real'));
grid_settings('reset');
G = grid_settings('apply', GP);
assert(~exist(f, 'file') && isequal(G.Pload_MW, GP.Pload_MW));
n = n + 1;
% new elements (gp_add_element via grid_settings): storage, consumer, source on a new bus
S = struct();
S.added = struct('name', {'STOR1'; 'LOAD1'; 'GEN1'}, 'type', {'storage'; 'load'; 'gen'}, ...
    'to', {'AFULA'; 'STOR1'; 'HAIFA'}, 'len_km', {12; 3; 8}, 'lat', {32.65; 32.66; 32.85}, ...
    'lon', {35.35; 35.38; 35.05}, 'P_MW', {200; 150; 100}, 'Q_MVAr', {0; 40; 0}, 'Vset_pu', {1.01; 1; 1.01});
grid_settings('save', S);
G = grid_settings('apply', GP); G = gp_powerflow(G);
nb0 = numel(GP.bus); nl0 = numel(GP.branch);
assert(numel(G.bus) == nb0 + 3 && numel(G.branch) == nl0 + 3 && G.converged);
i1 = strcmp(G.bus, 'STOR1'); i2 = strcmp(G.bus, 'LOAD1');
assert(G.Pstor_MW(i1) == 200 && G.has_src(i1) && G.Pload_MW(i2) == 150 && ~G.has_src(i2));
assert(G.kv(i1) == 161 && abs(G.V_pu(i2) - 1) < 0.1 && G.len_km(end - 1) == 3);
[la, lo] = gp_coords(G);
assert(abs(la(i1) - 32.65) < 1e-9 && isequal(la(1:nb0), gp_coords(GP)));
[H, inf3] = gp_subset(G, ~strcmp(G.bus, 'EILAT'), true);
assert(any(strcmp(H.bus, 'LOAD1')) && H.converged && numel(H.lat) == numel(H.bus));
S.added(1).name = 'BAD NAME';                   % invalid -> skipped with a warning, dependants too
grid_settings('save', S);
w = warning('off', 'all'); G = grid_settings('apply', GP); warning(w);
assert(numel(G.bus) == nb0 + 1);
n = n + 1;
% distribution network (gp_distribution): off by default; demand moved down, total kept
S = struct();
S.dist = struct('station', {'HAIFA'; 'BEERSHEVA'; 'TLV'}, 'enabled', {true; true; false});
grid_settings('save', S);
G = grid_settings('apply', GP);
nh = 1 + 2*3;                                   % MV busbar + 3 centres + 3 LV buses per station
assert(numel(G.bus) == numel(GP.bus) + 2*nh && numel(G.branch) == numel(GP.branch) + 2*nh);
assert(abs(sum(G.Pload_MW) - sum(GP.Pload_MW)) < 1e-6 && G.Pload_MW(strcmp(G.bus, 'HAIFA')) == 0);
d = gp_dist_defaults(struct('station', 'BEERSHEVA'), GP);
assert(d.mv_kv == 33 && ~d.enabled && G.kv(strcmp(G.bus, 'BEERSHEVA_MV')) == 33);
G = gp_powerflow(G);
lv = ~cellfun(@isempty, regexp(G.bus, '_LV\d+$'));
assert(G.converged && nnz(lv) == 6 && all(G.V_pu(lv) > 0.9 & G.V_pu(lv) < 1.05));
setappdata(0, 'grid_settings_nodist', true);    % grid_gui: transmission level only
G2 = grid_settings('apply', GP); rmappdata(0, 'grid_settings_nodist');
assert(numel(G2.bus) == numel(GP.bus));
nmh = gp_dist_names('HAIFA', 3);
H = gp_subset(grid_settings('apply', GP), [GP.bus; nmh.buses'], true);
assert(H.converged && any(strcmp(H.bus, 'HAIFA_LV2')) && ~any(strcmp(H.bus, 'BEERSHEVA_MV')));
n = n + 1;
% transformer taps: default nominal (results unchanged); manual tap; automatic tap changer
G = gp_powerflow(GP);
assert(all(G.tap == 1) && all(isnan(G.tap_vset)) && max(abs(G.V_pu - GP.V_pu)) < 1e-9);
kt = find(G.is_trafo & ~G.has_src(G.to), 1); t2 = G.to(kt);   % secondary without a source
G1 = GP; G1.tap = ones(numel(GP.branch), 1); G1.tap(kt) = 0.95; G1 = gp_powerflow(G1);
assert(G1.V_pu(t2) > GP.V_pu(t2) + 0.005);      % lower tap -> higher secondary voltage
G2 = gp_tap_fields(GP); G2.tap_vset(kt) = GP.V_pu(t2) + 0.03; G2 = gp_powerflow(G2);
assert(abs(G2.V_pu(t2) - G2.tap_vset(kt)) <= G2.tap_step(kt)/2 + 0.01 && G2.tap(kt) < 1);
S = struct(); S.branch = struct('name', {GP.branch(kt)}, 'tap', 0.975, 'tap_vset', NaN);
S.dist = struct('station', 'HAIFA', 'enabled', true);
grid_settings('save', S);
G = gp_powerflow(grid_settings('apply', GP));
assert(G.tap(kt) == 0.975 && isnan(G.tap_vset(kt)));
lv = ~cellfun(@isempty, regexp(G.bus, '_LV\d+$'));
ktr = strcmp(G.branch, 'HAIFA_TR');
assert(all(abs(G.V_pu(lv) - 1) < 0.03) && abs(G.V_pu(strcmp(G.bus, 'HAIFA_MV')) - 1.03) < 0.01 && G.tap(ktr) ~= 1);
n = n + 1;
fprintf('\nAll %d tests passed.\n', n);
end

function restore_settings(f, bak)
% the user's models/grid_settings.json back as it was before the tests
if exist(f, 'file'), delete(f); end
if ~isempty(bak) && exist(bak, 'file'), movefile(bak, f); end
end
