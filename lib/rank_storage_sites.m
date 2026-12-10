function S = rank_storage_sites(net, p_mw, e_mwh, buses, varargin)
%RANK_STORAGE_SITES  Compare candidate locations for a storage plant.
%
%   S = RANK_STORAGE_SITES(net, 500, 2000)            % all buses
%   S = RANK_STORAGE_SITES(net, 500, 2000, {'TLV','PETAH','ASHALIM'})
%
%   Adds a storage unit of p_mw / e_mwh at each candidate bus in turn,
%   solves the annual OPF and reports the savings vs. the base case:
%   production cost, curtailed renewables, CO2, lost load and number of
%   congested branches. Sorted by annual saving (best first).
%   Options are passed to RUN_OPF (e.g. 'co2_price', 'line_margin').
if nargin < 4 || isempty(buses), buses = {net.bus.name}; end
[c0, R0] = annual_opf(net, varargin{:});
w = [R0.day.weight];
base.curt = sum([R0.day.curtail_mwh].*w); base.co2 = sum([R0.day.co2_t].*w);
base.shed = sum([R0.day.shed_mwh].*w);
fprintf('\nStorage siting: %.0f MW / %.0f MWh at %d candidate buses\n', p_mw, e_mwh, numel(buses));
for k = 1:numel(buses)
    n2 = net_add(net, 'stor', 'name', ['CAND ' buses{k}], 'bus', buses{k}, 'p', p_mw, 'e', e_mwh);
    [c1, R1] = annual_opf(n2, varargin{:});
    S(k).bus = buses{k}; %#ok<AGROW>
    S(k).label = net.bus(bus_idx(net, buses{k})).label;
    S(k).saving_musd = (c0 - c1)/1e6;
    S(k).curtail_avoided_gwh = (base.curt - sum([R1.day.curtail_mwh].*w))/1e3;
    S(k).co2_avoided_kt = (base.co2 - sum([R1.day.co2_t].*w))/1e3;
    S(k).shed_avoided_mwh = base.shed - sum([R1.day.shed_mwh].*w);
    S(k).congested = numel(unique([R1.day.congested]));
end
[~, ord] = sort([S.saving_musd], 'descend'); S = S(ord);
fprintf('%-4s%-11s%-34s%13s%16s%11s%10s%6s\n','#','bus','location','saving M$/y', ...
        'curt.avoid GWh','CO2 kt/y','shed MWh','cong');
for k = 1:numel(S)
    x = S(k);
    fprintf('%-4d%-11s%-34s%13.1f%16.1f%11.1f%10.0f%6d\n', k, x.bus, x.label, ...
        x.saving_musd, x.curtail_avoided_gwh, x.co2_avoided_kt, x.shed_avoided_mwh, x.congested);
end
end
