function GP = gp_powerflow(GP)
%GP_POWERFLOW  Solve the AC load flow of a GP parameter struct and set the sources.
%
%   GP = GP_POWERFLOW(GP)
%
%   Rebuilds the network from the (possibly edited) fields of GP, solves a
%   Newton-Raphson AC power flow and stores, per bus:
%     V_pu, Ang_deg        bus voltage magnitude / angle
%     Psrc_MW, Qsrc_MVAr   net injection of the bus source (all generation,
%                          renewables and storage discharge at the bus)
%     Ssc_MVA, XR          source short-circuit level and X/R ratio
%     Esrc_pu, Esrc_deg    internal EMF of the source behind its impedance
%   The Simscape model uses Esrc_* for its Three-Phase Source blocks, so
%   the phasor simulation starts exactly at this operating point.
%   Charging storage and negative injections are added to the bus load.
nb = numel(GP.bus); nl = numel(GP.branch);
net = new_network('from GP', 100);
net.freq = GP.f0;
for i = 1:nb
    net = net_add(net, 'bus', 'name', GP.bus{i}, 'kv', GP.kv(i), 'shunt_mvar', GP.shunt_MVAr(i));
end
net.slack = GP.slack;
w = 2*pi*GP.f0;
for k = 1:nl
    if ~GP.in_service(k), continue; end
    a = GP.bus{GP.from(k)}; b = GP.bus{GP.to(k)};
    if GP.is_trafo(k)
        r = GP.R_pu(k)*100/GP.Sn_MVA(k); x = GP.X_pu(k)*100/GP.Sn_MVA(k); bb = 0;
    else
        zb = GP.kv(GP.from(k))^2/100; L = GP.len_km(k);
        r = GP.R_ohm_km(k)*L/zb; x = GP.L_H_km(k)*w*L/zb; bb = GP.C_F_km(k)*w*L*zb;
    end
    net = net_add(net, 'branch', 'name', GP.branch{k}, 'from', a, 'to', b, 'r', r, 'x', x, 'b', bb);
end
pinj = GP.Pgen_MW + GP.Pres_MW + GP.Pstor_MW;
pgen = max(pinj, 0);
pload = GP.Pload_MW + max(-pinj, 0);
qload = GP.Qload_MVAr;
if ~isfield(GP, 'has_src'), GP.has_src = pgen > 0.1 | (1:nb)' == bus_idx(net, GP.slack); end
GP.has_src = GP.has_src | pgen > 0.1;     % any bus that injects needs a source
vset = GP.Vset_pu;
res = ac_powerflow(net, pgen, pload, 'qload', qload, 'pv', GP.has_src, 'vset', vset);
if ~res.converged, warning('gp_powerflow:noconv', 'AC load flow did not converge'); end
GP.V_pu = res.vm; GP.Ang_deg = res.va_deg;
GP.Psrc_MW = pgen;
GP.Psrc_MW(bus_idx(net, GP.slack)) = res.slack_mw;   % slack covers losses
GP.Qsrc_MVAr = res.qgen_mvar;
% internal EMF behind the source impedance  E = V + Z*I,  I = conj(S/V)
GP.XR = 10*ones(nb,1);
GP.Ssc_MVA = max(10*abs(complex(GP.Psrc_MW, GP.Qsrc_MVAr)), 2000);
V = GP.V_pu .* exp(1j*GP.Ang_deg*pi/180);
S = complex(GP.Psrc_MW, GP.Qsrc_MVAr) ./ GP.Ssc_MVA;          % pu on Ssc
Z = (1 + 1j*GP.XR) ./ sqrt(1 + GP.XR.^2);                   % |Z| = 1 pu on Ssc
E = V + Z .* conj(S ./ V);
GP.Esrc_pu = abs(E); GP.Esrc_deg = angle(E)*180/pi;
GP.losses_MW = res.losses_mw;
GP.converged = res.converged;
end
