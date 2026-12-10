function T = evaluate_corridor_options(net, from, to, techs, varargin)
%EVALUATE_CORRIDOR_OPTIONS  System-level comparison of transmission options.
%
%   T = EVALUATE_CORRIDOR_OPTIONS(net, from, to)
%   T = EVALUATE_CORRIDOR_OPTIONS(net, 'ASHALIM', 'GEZ161', ...
%           {'ohl161','cable161','hvdc_ohl','hvdc_cable'}, 'circuits', 2)
%
%   For each technology a corridor from->to is added to the network, the
%   annual OPF (3 representative days) is solved, and the annual system
%   benefit (production-cost + curtailment + lost-load savings) is
%   compared with the annualised cost of the corridor.
%
%   AC options are only possible between buses of the technology's voltage;
%   HVDC options connect any buses.  Options:
%     'circuits'   number of circuits/bipoles (default 1)
%     'length_km'  route length (default 1.2 x straight distance)
%     'co2_price'  $/t passed to the OPF (default 0)
%     'discount', 'years'   for annualising capex (default 6 %, 40 y)
%
%   Returns struct array sorted by net annual benefit; prints a table.
o = struct('circuits',1,'length_km',[],'co2_price',0,'discount',0.06,'years',40, ...
           'line_margin',1.0);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
if nargin < 4 || isempty(techs), techs = {tech_catalog().key}; end
L = o.length_km; if isempty(L), L = 1.2*bus_distance_km(net, from, to); end
crf = o.discount*(1+o.discount)^o.years / ((1+o.discount)^o.years - 1);
args = {'co2_price', o.co2_price, 'line_margin', o.line_margin};
[c0, R0] = annual_opf(net, args{:});
curt0 = sum([R0.day.curtail_mwh] .* [R0.day.weight]);
co20 = sum([R0.day.co2_t] .* [R0.day.weight]);
fprintf('\nBase case: annual cost %.0f M$, curtailment %.0f GWh, CO2 %.2f Mt\n', ...
        c0/1e6, curt0/1e3, co20/1e6);
T = struct('key',{},'label',{},'capex',{},'annual_capex',{},'benefit',{},'net',{}, ...
           'bc_ratio',{},'curtail_gwh',{},'co2_mt',{},'feasible',{},'note',{});
kv = [net.bus(bus_idx(net,{from,to})).kv];
for k = 1:numel(techs)
    t = tech_catalog(techs{k});
    e.key = t.key; e.label = t.label; e.note = '';
    if ~t.is_dc && any(abs(kv - t.v_kv) > 1)
        e.feasible = false; e.note = sprintf('needs %g kV at both ends', t.v_kv);
        e.capex = nan; e.annual_capex = nan; e.benefit = nan; e.net = -inf; e.bc_ratio = nan;
        e.curtail_gwh = nan; e.co2_mt = nan;
        T(end+1) = e; continue; %#ok<AGROW>
    end
    if strcmp(t.kind,'cable') && L > t.max_len_km
        e.note = sprintf('> %.0f km: compensation stations needed', t.max_len_km);
    end
    n2 = add_corridor(net, ['NEW ' t.key], from, to, t.key, L, o.circuits);
    [c1, R1] = annual_opf(n2, args{:});
    op = compare_corridor(t.rating_mva*o.circuits, L, 'techs', {t.key}, 'n_minus_1', false);
    e.feasible = true;
    e.capex = op.capex;
    e.annual_capex = op.capex*crf + op.om;
    e.benefit = (c0 - c1)/1e6;
    e.net = e.benefit - e.annual_capex;
    e.bc_ratio = e.benefit / e.annual_capex;
    e.curtail_gwh = sum([R1.day.curtail_mwh] .* [R1.day.weight])/1e3;
    e.co2_mt = sum([R1.day.co2_t] .* [R1.day.weight])/1e6;
    T(end+1) = e; %#ok<AGROW>
end
[~, ord] = sort([T.net], 'descend'); T = T(ord);
fprintf('\nCorridor %s -> %s (%.0f km, %d circuit(s))\n', from, to, L, o.circuits);
fprintf('%-42s%10s%13s%14s%10s%7s%10s%8s\n','technology','capex M$','capex M$/y', ...
        'benefit M$/y','net M$/y','B/C','curt GWh','CO2 Mt');
fprintf('%s\n', repmat('-',1,111));
for k = 1:numel(T)
    e = T(k);
    if ~e.feasible, fprintf('%-42s  -- %s\n', e.label, e.note); continue; end
    fprintf('%-42s%10.0f%13.1f%14.1f%10.1f%7.2f%10.0f%8.2f  %s\n', e.label, e.capex, ...
        e.annual_capex, e.benefit, e.net, e.bc_ratio, e.curtail_gwh, e.co2_mt, e.note);
end
end
