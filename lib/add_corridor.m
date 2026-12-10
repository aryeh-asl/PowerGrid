function net = add_corridor(net, name, from, to, tech_key, length_km, circuits)
%ADD_CORRIDOR  Add a new transmission corridor of a catalogue technology.
%   net = ADD_CORRIDOR(net, name, from, to, tech_key)
%   net = ADD_CORRIDOR(net, name, from, to, tech_key, length_km, circuits)
%
%   tech_key: 'ohl161' | 'ohl400' | 'cable161' | 'cable400' |
%             'hvdc_ohl' | 'hvdc_cable'   (see TECH_CATALOG)
%   length_km defaults to 1.2 x the straight-line distance between buses.
%   AC technologies must match the bus voltage (161 or 400 kV); HVDC links
%   can connect any two buses.
%
%   Example - new HVDC link from the Negev solar zone to the centre:
%     net = add_corridor(net, 'HVDC Negev-Center', 'ASHALIM', 'KES161', 'hvdc_ohl');
if nargin < 6 || isempty(length_km), length_km = 1.2 * bus_distance_km(net, from, to); end
if nargin < 7 || isempty(circuits), circuits = 1; end
T = tech_catalog(tech_key);
if T.is_dc
    p = T.rating_mva * 0.6;
    loss = T.conv_loss + hvdc_line_loss(T, length_km, p);
    net = net_add(net, 'hvdc', 'name', name, 'from', from, 'to', to, ...
        'pmax', T.rating_mva * circuits, 'loss', loss, 'len', length_km, 'tech', tech_key);
    return
end
kv = [net.bus(bus_idx(net, {from, to})).kv];
if any(abs(kv - T.v_kv) > 1)
    error('add_corridor: %s needs %g kV buses, but %s/%s are %g/%g kV', ...
          T.label, T.v_kv, from, to, kv(1), kv(2));
end
[r, x, b, rate] = branch_params(T, length_km, circuits, net.baseMVA);
kind = 'line'; if strcmp(T.kind, 'cable'), kind = 'cable'; end
net = net_add(net, 'branch', 'name', name, 'from', from, 'to', to, 'r', r, 'x', x, ...
    'b', b, 'rate', rate, 'len', length_km, 'kind', kind, 'tech', tech_key);
end
