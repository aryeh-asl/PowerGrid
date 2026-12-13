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
%
%   Transformer taps (gp_tap_fields): GP.tap is the turns ratio of each
%   transformer.  Transformers with a target voltage GP.tap_vset (not NaN) act
%   as on-load tap changers: the tap is moved in steps of GP.tap_step, within
%   1 +- GP.tap_range, until the to-bus voltage is within half a step of the
%   target (outer loop around the load flow).  The resulting taps stay in GP.tap
%   and the Simscape transformers use them.
nb = numel(GP.bus); nl = numel(GP.branch);
GP = gp_tap_fields(GP);
kb = zeros(nl, 1);                          % GP branch -> net branch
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
    tp = 1;
    if GP.is_trafo(k)
        r = GP.R_pu(k)*100/GP.Sn_MVA(k); x = GP.X_pu(k)*100/GP.Sn_MVA(k); bb = 0; tp = GP.tap(k);
    else
        zb = GP.kv(GP.from(k))^2/100; L = GP.len_km(k);
        r = GP.R_ohm_km(k)*L/zb; x = GP.L_H_km(k)*w*L/zb; bb = GP.C_F_km(k)*w*L*zb;
    end
    net = net_add(net, 'branch', 'name', GP.branch{k}, 'from', a, 'to', b, 'r', r, 'x', x, 'b', bb, 'tap', tp);
    kb(k) = numel(net.branch);
end
pinj = GP.Pgen_MW + GP.Pres_MW + GP.Pstor_MW;
pgen = max(pinj, 0);
pload = GP.Pload_MW + max(-pinj, 0);
qload = GP.Qload_MVAr;
if ~isfield(GP, 'has_src'), GP.has_src = pgen > 0.1 | (1:nb)' == bus_idx(net, GP.slack); end
GP.has_src = GP.has_src | pgen > 0.1;     % any bus that injects needs a source
vset = GP.Vset_pu;
auto = find(GP.is_trafo(:) & GP.in_service(:) & ~isnan(GP.tap_vset(:)) & kb > 0);
for it = 1:40                                % tap changers: outer loop
    res = ac_powerflow(net, pgen, pload, 'qload', qload, 'pv', GP.has_src, 'vset', vset);
    if isempty(auto) || ~res.converged, break; end
    moved = false;
    for k = auto'
        st = GP.tap_step(k); e = res.vm(GP.to(k)) - GP.tap_vset(k);
        if abs(e) <= st/2 + 1e-9, continue; end
        ns = sign(e)*max(1, round(abs(e)/st*0.8));        % V_to ~ 1/tap: higher tap, lower V
        t = 1 + round((GP.tap(k) + ns*st - 1)/st)*st;
        t = min(max(t, 1 - GP.tap_range(k)), 1 + GP.tap_range(k));
        if abs(t - GP.tap(k)) > 1e-12
            GP.tap(k) = t; net.branch(kb(k)).tap = t; moved = true;
        end
    end
    if ~moved, break; end
end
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
