function GP = grid_params(net, R, d, hour)
%GRID_PARAMS  Tunable parameters of the Simscape grid model (struct GP).
%
%   GP = GRID_PARAMS(net)               peak demand, proportional dispatch
%   GP = GRID_PARAMS(net, R, d, hour)   operating point of an OPF hour
%
%   Every block of the model built by BUILD_SIMSCAPE_MODEL reads its
%   values from GP (stored in the model workspace), so a parameter is
%   changed by editing GP - in the Model Explorer, or with GRID_MODEL_SET -
%   without rebuilding the model.  Per bus (nb x 1, order of GP.bus):
%     Pload_MW, Qload_MVAr   demand
%     shunt_MVAr             capacitor banks
%     Pgen_MW, Vset_pu       dispatchable generation (PV bus) / slack voltage
%     Pres_MW                solar + wind (+ HVDC import) injection (PQ)
%     Pstor_MW               storage (+ discharge / - charge), PQ source
%   Per branch (nl x 1, order of GP.branch):
%     len_km, R_ohm_km, L_H_km, C_F_km     line data (lines)
%     Sn_MVA, X_pu, R_pu                   transformer data
%     trip_s                 breaker opening time (1e6 = stays closed)
if nargin < 2, R = []; end
nb = numel(net.bus); nl = numel(net.branch);
if isempty(R)
    S.p_load = zeros(nb,1); S.p_res = zeros(nb,1); S.p_stor = zeros(nb,1);
    S.p_hvdc = zeros(nb,1); S.p_thermal = zeros(nb,1);
    for k = 1:numel(net.load)
        i = bus_idx(net, net.load(k).bus); S.p_load(i) = S.p_load(i) + net.load(k).p;
    end
    g = net.gen([net.gen.inservice] & ~ismember({net.gen.fuel}, {'solar','wind'}));
    sc = sum(S.p_load) / sum([g.pmax]);
    for k = 1:numel(g)
        i = bus_idx(net, g(k).bus); S.p_thermal(i) = S.p_thermal(i) + sc*g(k).pmax;
    end
    GP.case = 'peak demand, proportional dispatch';
else
    S = opf_snapshot(R, d, hour);
    GP.case = sprintf('%s day, hour %d (OPF)', R.day(d).season, hour);
end
GP.net = net.name;
GP.f0 = net.freq;
GP.bus = {net.bus.name}';
GP.kv = [net.bus.kv]';
GP.Pload_MW = S.p_load;
GP.Qload_MVAr = S.p_load * tan(acos(0.95));
GP.shunt_MVAr = [net.bus.shunt_mvar]';
GP.Pgen_MW = S.p_thermal;
GP.Vset_pu = 1.01*ones(nb,1); GP.Vset_pu(GP.kv >= 300) = 1.02;
GP.Vset_pu(bus_idx(net, net.slack)) = 1.03;
GP.slack = net.slack;
GP.Pres_MW = S.p_res + S.p_hvdc;
GP.Pstor_MW = S.p_stor;
GP.branch = {net.branch.name}';
GP.len_km = max([net.branch.len]', 1);
GP.R_ohm_km = zeros(nl,1); GP.L_H_km = zeros(nl,1); GP.C_F_km = zeros(nl,1);
GP.Sn_MVA = zeros(nl,1); GP.X_pu = zeros(nl,1); GP.R_pu = zeros(nl,1);
f = bus_idx(net, {net.branch.from});
w = 2*pi*net.freq;
for k = 1:nl
    b = net.branch(k);
    if strcmp(b.kind, 'trafo')
        GP.Sn_MVA(k) = b.rate; GP.X_pu(k) = b.x*b.rate/net.baseMVA; GP.R_pu(k) = b.r*b.rate/net.baseMVA;
    else
        zb = net.bus(f(k)).kv^2/net.baseMVA; Lk = GP.len_km(k);
        GP.R_ohm_km(k) = b.r*zb/Lk; GP.L_H_km(k) = b.x*zb/Lk/w; GP.C_F_km(k) = max(b.b/zb/Lk/w, 1e-12);
    end
end
GP.from = bus_idx(net, {net.branch.from})';
GP.to = bus_idx(net, {net.branch.to})';
GP.is_trafo = strcmp({net.branch.kind}, 'trafo')';
GP.in_service = [net.branch.inservice]';
GP.trip_s = 1e6*ones(nl,1);
% buses that get a Three-Phase Source block: thermal, renewables, storage, slack
GP.has_src = false(nb,1);
g = net.gen([net.gen.inservice]);
if ~isempty(g), GP.has_src(bus_idx(net, {g.bus})) = true; end
st = net.stor([net.stor.inservice]);
if ~isempty(st), GP.has_src(bus_idx(net, {st.bus})) = true; end
hv = net.hvdc([net.hvdc.inservice]);
if ~isempty(hv), GP.has_src(bus_idx(net, [{hv.from} {hv.to}])) = true; end
GP.has_src(bus_idx(net, net.slack)) = true;
GP.stop_s = 1;
end
