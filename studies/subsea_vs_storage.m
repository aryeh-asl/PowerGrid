function S = subsea_vs_storage(varargin)
%SUBSEA_VS_STORAGE  South-centre subsea HVDC cable vs. storage in the centre.
%
%   S = SUBSEA_VS_STORAGE()            % all scenarios, default economics
%   S = SUBSEA_VS_STORAGE('stor_cost_mw_yr', 90e3, 'cable_capex_factor', 1.5)
%
%   Compares, for three scenarios of the Israeli grid model, the annual
%   system benefit of
%     C1..C3  a 900 MW VSC-HVDC subsea cable from Ashkelon (Rutenberg, RUT400)
%             to a landing in the centre: Sorek (REHOVOT), Morasha (HERZLIYA)
%             or Caesarea (Orot Rabin, HAD400) - the landing zones of Noga's
%             RFI of April 2023;
%     SC      900 MW / 3,600 MWh of batteries in the centre (Gush Dan),
%     SS      the same storage in the south (reference),
%   with their annualised cost, and solves the investment problem
%     min_{x in {0,1}, P >= 0}  C_cab x + c_s 1'P + C_op(x, P)
%   by enumeration over the cable decision x and the storage LP (RUN_OPF
%   'invest_storage') for P at the centre buses.  A storage-power sweep gives
%   the storage capacity whose benefit equals the cable's.
%
%   Scenarios (see the write-up, chapter 13):
%     S1  2030 as modelled (israel_grid('2030')), full branch ratings
%     S2  2030 with 80 % usable ratings (N-1 reserve proxy, line_margin 0.8)
%     S3  2035-type southern concentration: 20 GW solar, 21.5 GW peak,
%         +2,150 MW new gas in the south, 90 % usable ratings
%
%   Output S.table (one row per scenario x alternative), S.invest, S.sweep,
%   printed tables, and results/subsea_vs_storage.mat / .csv.
o = struct('cable_mw', 900, 'stor_mw', 900, 'stor_h', 4, ...
           'stor_cost_mw_yr', 70e3, 'cable_capex_factor', 1.0, ...
           'discount', 0.06, 'years', 40, 'sweep', [0 300 600 900 1200 1800], ...
           'scenarios', {{'S1','S2','S3'}}, 'save', true);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
crf = o.discount*(1+o.discount)^o.years / ((1+o.discount)^o.years - 1);
landing = {'C1', 'REHOVOT',  'Sorek';
           'C2', 'HERZLIYA', 'Morasha';
           'C3', 'HAD400',   'Caesarea (Orot Rabin)'};
centre = {'PETAH', 'TLV', 'HOLON', 'HERZLIYA'};
south  = {'ASHALIM', 'ROTEM'};
cand   = {'PETAH', 'TLV', 'HOLON', 'HERZLIYA', 'KES161', 'GEZ161', 'REHOVOT', 'NETANYA'};
T = struct('scenario', {}, 'alt', {}, 'label', {}, 'len_km', {}, 'capex_musd', {}, ...
           'annual_cost', {}, 'op_cost', {}, 'benefit', {}, 'net', {}, 'bc', {}, ...
           'curt_gwh', {}, 'shed_gwh', {}, 'co2_mt', {}, 'cable_util', {});
I = struct('scenario', {}, 'case', {}, 'mw', {}, 'total', {}, 'op', {}, 'inv', {});
W = struct('scenario', {}, 'mw', {}, 'benefit', {});
for s = 1:numel(o.scenarios)
    [net0, lm, sname] = scenario(o.scenarios{s});
    args = {'line_margin', lm};
    [c0, R0] = annual_opf(net0, args{:});
    T(end+1) = row(sname, 'A0', 'base case', NaN, 0, 0, c0, c0, R0, net0, NaN); %#ok<AGROW>
    % --- subsea cable, three landing zones
    for j = 1:size(landing, 1)
        L = 1.2 * bus_distance_km(net0, 'RUT400', landing{j,2});
        n1 = add_corridor(net0, 'Subsea HVDC', 'RUT400', landing{j,2}, 'hvdc_cable', L, 1);
        n1.hvdc(end).pmax = o.cable_mw;
        [c1, R1] = annual_opf(n1, args{:});
        op = compare_corridor(o.cable_mw, L, 'techs', {'hvdc_cable'}, 'n_minus_1', false);
        capex = op.capex * o.cable_capex_factor;
        ann = capex*1e6*(crf + 0.015);             % $/yr (capex in M$)
        util = cable_util(R1, o.cable_mw);
        T(end+1) = row(sname, landing{j,1}, ['subsea cable to ' landing{j,3}], L, capex, ann, ...
                       c1, c0, R1, n1, util); %#ok<AGROW>
    end
    % --- storage in the centre / in the south
    for alt = {'SC', centre, 'storage in the centre'; 'SS', south, 'storage in the south'}'
        n2 = net0; b = alt{2}; p = o.stor_mw/numel(b);
        for k = 1:numel(b)
            n2 = net_add(n2, 'stor', 'name', ['ALT ' b{k}], 'bus', b{k}, 'p', p, 'e', p*o.stor_h, 'eff', 0.88);
        end
        [c2, R2] = annual_opf(n2, args{:});
        ann = o.stor_mw * o.stor_cost_mw_yr;
        T(end+1) = row(sname, alt{1}, alt{3}, NaN, NaN, ann, c2, c0, R2, n2, NaN); %#ok<AGROW>
    end
    % --- investment problem: enumerate the cable decision x in {none, C1, C2, C3},
    %     LP for the storage build-out P >= 0 at the centre candidates
    inv = struct('buses', {cand}, 'duration_h', o.stor_h, 'cost_mw_yr', o.stor_cost_mw_yr, 'eff', 0.88);
    for x = 0:size(landing, 1)
        n3 = net0; cab = 0;
        if x
            L = 1.2 * bus_distance_km(net0, 'RUT400', landing{x,2});
            n3 = add_corridor(n3, 'Subsea HVDC', 'RUT400', landing{x,2}, 'hvdc_cable', L, 1);
            n3.hvdc(end).pmax = o.cable_mw;
            op = compare_corridor(o.cable_mw, L, 'techs', {'hvdc_cable'}, 'n_minus_1', false);
            cab = op.capex*1e6*o.cable_capex_factor*(crf + 0.015);   % $/yr
        end
        R3 = run_opf(n3, 'seasons', {'summer','winter','spring'}, 'weights', [122 121 122], ...
                     'invest_storage', inv, args{:});
        invc = sum(R3.invest.annual_cost);
        if x, cs = sprintf('cable %s + optimal storage', landing{x,1}); else, cs = 'optimal storage only'; end
        I(end+1) = struct('scenario', sname, 'case', cs, ...
                          'mw', sum(R3.invest.mw), 'total', R3.total_cost + cab, ...
                          'op', R3.total_cost - invc, 'inv', invc + cab); %#ok<AGROW>
    end
    % --- storage-power sweep in the centre (equivalence with the cable)
    for P = o.sweep
        n4 = net0;
        for k = 1:numel(centre)
            if P > 0
                n4 = net_add(n4, 'stor', 'name', ['SW ' centre{k}], 'bus', centre{k}, 'p', P/4, 'e', P/4*o.stor_h, 'eff', 0.88);
            end
        end
        c4 = annual_opf(n4, args{:});
        W(end+1) = struct('scenario', sname, 'mw', P, 'benefit', (c0 - c4)/1e6); %#ok<AGROW>
    end
end
S.options = o; S.crf = crf; S.table = T; S.invest = I; S.sweep = W;
print_tables(S);
if o.save
    out = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');
    if ~exist(out, 'dir'), mkdir(out); end
    save('-v7', fullfile(out, 'subsea_vs_storage.mat'), 'S');
    write_csv(fullfile(out, 'subsea_vs_storage.csv'), T);
end
end

% ---------------------------------------------------------------------------
function [net, lm, name] = scenario(key)
switch key
    case 'S1'
        net = israel_grid('2030'); lm = 1.0; name = 'S1 2030';
    case 'S2'
        net = israel_grid('2030'); lm = 0.8; name = 'S2 2030, N-1 reserve';
    case 'S3'
        net = israel_grid('2030', 'solar_mw', 20000, 'peak_mw', 21500);
        net = net_add(net, 'gen', 'name', 'Dorad expansion', 'bus', 'RUT400', 'pmax', 650, ...
                      'fuel', 'gas', 'cost', 50, 'co2', 0.35);
        net = net_add(net, 'gen', 'name', 'Eshkol new unit', 'bus', 'ASD400', 'pmax', 700, ...
                      'fuel', 'gas', 'cost', 49, 'co2', 0.35);
        net = net_add(net, 'gen', 'name', 'Western Negev CCGT', 'bus', 'TZF400', 'pmax', 800, ...
                      'fuel', 'gas', 'cost', 48, 'co2', 0.35);
        lm = 0.9; name = 'S3 2035 south-heavy';
    otherwise
        error('subsea_vs_storage: unknown scenario %s', key);
end
end

function r = row(sname, alt, label, L, capex, ann, c1, c0, R, net, util)
w = [R.day.weight];
ben = (c0 - c1)/1e6; annm = ann/1e6;
r = struct('scenario', sname, 'alt', alt, 'label', label, 'len_km', L, 'capex_musd', capex, ...
           'annual_cost', annm, 'op_cost', c1/1e6, 'benefit', ben, 'net', ben - annm, ...
           'bc', ben/annm, 'curt_gwh', sum([R.day.curtail_mwh].*w)/1e3, ...
           'shed_gwh', sum([R.day.shed_mwh].*w)/1e3, 'co2_mt', sum([R.day.co2_t].*w)/1e6, ...
           'cable_util', util);
if ~strcmp(alt, 'A0') && isnan(capex), r.capex_musd = NaN; end
end

function u = cable_util(R, pmax)
% energy-weighted utilisation of the last HVDC link (annual MWh / (Pmax * 8760))
w = [R.day.weight]; e = 0;
for d = 1:numel(R.day), e = e + w(d)*sum(abs(R.day(d).hvdc(end,:))); end
u = e / (pmax*8760);
end

function print_tables(S)
T = S.table;
fprintf('\n%-22s %-3s %-34s %6s %8s %8s %9s %9s %6s %8s %8s %7s %6s\n', 'scenario', 'alt', 'alternative', ...
        'km', 'capex', 'cost/y', 'benefit/y', 'net/y', 'B/C', 'curt', 'shed', 'CO2', 'util');
fprintf('%-22s %-3s %-34s %6s %8s %8s %9s %9s %6s %8s %8s %7s %6s\n', '', '', '', '', 'M$', 'M$', 'M$', 'M$', '', ...
        'GWh', 'GWh', 'Mt', '');
for r = T
    fprintf('%-22s %-3s %-34s %6.0f %8.0f %8.1f %9.1f %9.1f %6.2f %8.0f %8.1f %7.2f %6.2f\n', r.scenario, r.alt, ...
            r.label, r.len_km, r.capex_musd, r.annual_cost, r.benefit, r.net, r.bc, r.curt_gwh, ...
            r.shed_gwh, r.co2_mt, r.cable_util);
end
fprintf('\nInvestment problem (storage %.0f $/MW-yr, candidates in the centre):\n', S.options.stor_cost_mw_yr);
for r = S.invest
    fprintf('  %-22s %-28s storage %6.0f MW  total %8.1f M$/y  (operation %8.1f, investment %6.1f)\n', ...
            r.scenario, r.case, r.mw, r.total/1e6, r.op/1e6, r.inv/1e6);
end
fprintf('\nStorage sweep in the centre (annual benefit, M$/y):\n');
sc = unique({S.sweep.scenario}, 'stable');
for k = 1:numel(sc)
    w = S.sweep(strcmp({S.sweep.scenario}, sc{k}));
    fprintf('  %-22s', sc{k});
    for r = w, fprintf('  %5.0f MW: %7.1f', r.mw, r.benefit); end
    fprintf('\n');
end
end

function write_csv(f, T)
fid = fopen(f, 'w'); c = onCleanup(@() fclose(fid));
fprintf(fid, 'scenario,alt,label,len_km,capex_musd,annual_cost_musd,benefit_musd,net_musd,bc,curt_gwh,shed_gwh,co2_mt,cable_util\n');
for r = T
    fprintf(fid, '%s,%s,%s,%.1f,%.1f,%.2f,%.2f,%.2f,%.3f,%.1f,%.2f,%.3f,%.3f\n', r.scenario, r.alt, r.label, ...
            r.len_km, r.capex_musd, r.annual_cost, r.benefit, r.net, r.bc, r.curt_gwh, r.shed_gwh, r.co2_mt, r.cable_util);
end
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end
