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
fprintf('\nAll %d tests passed.\n', n);
end
