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
fprintf('\nAll %d tests passed.\n', n);
end
