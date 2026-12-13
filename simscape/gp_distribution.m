function [GP, info] = gp_distribution(GP, D)
%GP_DISTRIBUTION  Add the distribution network below chosen 161 kV substations.
%
%   [GP, info] = gp_distribution(GP, D)
%
%   For every entry of D with enabled = true, the demand of that substation
%   (GP.Pload_MW / GP.Qload_MVAr) is moved down into a distribution tree:
%
%     <ST>  161 kV ──<ST>_TR── <ST>_MV   MV busbar (22 or 33 kV), HV/MV transformer(s)
%                                 │
%               feeders <ST>_F1..n │ (equivalent of the parallel feeders of a centre)
%                                 │
%                           <ST>_DC1..n  distribution centres: MV consumers (industry,
%                                 │      large commerce) + capacitor bank
%                          <ST>_DT1..n   MV/LV transformers (equivalent of the 630 kVA units)
%                                 │
%                           <ST>_LV1..n  0.4 kV: low-voltage consumers (homes, shops)
%
%   The total demand of the station stays the same (only its location in the
%   network changes), so the transmission load flow is hardly affected.
%
%   D (struct array, one per station; missing fields take the defaults):
%     station    substation name (a 60..300 kV bus)
%     enabled    true / false (default false - the distribution does not take part)
%     mv_kv      MV voltage [kV]          (default 22; 33 in the south)
%     n_dc       distribution centres     (default 3)
%     feeder_km  feeder length [km]       (default 6; 15 in the south)
%     feeder_MW  capacity of one MV feeder [MW] - number of parallel feeders  (8)
%     mv_share   share of the demand taken by MV consumers (0..1, default 0.25)
%     cap_share  capacitors at the centres, share of the demand's Q (default 0.8)
%     lv_kv      LV voltage [kV]          (default 0.4)
%     taps       automatic taps (default true): HV/MV on-load tap changer
%                (+-10 %, 1.25 % steps) holds the MV busbar at mv_vset, the MV/LV
%                transformers (+-5 %, 2.5 % steps) are set for lv_vset at LV
%     mv_vset, lv_vset   target voltages [pu]  (defaults 1.03, 1.00)
%
%   info(k): .station, .buses (names of the new buses), .branches
%   Solved fields (V_pu, ...) are removed: run gp_powerflow / gp_subset after.
%   Called by grid_settings('apply') - edits are made in grid_gui's Distribution tab.
info = struct('station', {}, 'buses', {}, 'branches', {});
if nargin < 2 || isempty(D), return; end
if iscell(D), D = [D{:}]; end
nb = numel(GP.bus);
if ~isfield(GP, 'lat') || numel(GP.lat) ~= nb
    [la, lo] = gp_coords(GP); GP.lat = la; GP.lon = lo;
end
solved = {'V_pu', 'Ang_deg', 'Psrc_MW', 'Qsrc_MVAr', 'XR', 'Ssc_MVA', 'Esrc_pu', 'Esrc_deg', ...
          'Pload_eff_MW', 'subset'};
GP = rmfield(GP, intersect(solved, fieldnames(GP)));
GP.bus = GP.bus(:); GP.branch = GP.branch(:);
GP = gp_tap_fields(GP);
for k = 1:numel(D)
    d = gp_dist_defaults(D(k), GP);
    if ~d.enabled, continue; end
    s = find(strcmp(GP.bus, d.station), 1);
    if isempty(s) || GP.kv(s) < 60 || GP.kv(s) >= 300 || GP.Pload_MW(s) <= 0, continue; end
    st = GP.bus{s};
    names = gp_dist_names(st, d.n_dc);
    if any(ismember(names.buses, GP.bus)) || any(ismember(names.branches, GP.branch))
        warning('gp_distribution:name', 'distribution of %s not added: a bus/branch name is taken.', st);
        continue
    end
    P = GP.Pload_MW(s); Q = GP.Qload_MVAr(s); n = d.n_dc;
    GP.Pload_MW(s) = 0; GP.Qload_MVAr(s) = 0;
    la0 = GP.lat(s); lo0 = GP.lon(s); cl = cosd(la0);
    % MV busbar + HV/MV transformer(s): 75 MVA units, loaded to ~70 %
    GP = addbus(GP, names.buses{1}, d.mv_kv, la0 - 0.04, lo0);
    mv = numel(GP.bus);
    Sn = 75*max(1, ceil(hypot(P, Q)/(0.7*75)));
    GP = addbr(GP, names.branches{1}, s, mv, 0, Sn, 0.004, 0.12);
    GP = settap(GP, d.taps, d.mv_vset, 0.0125, 0.10);
    for j = 1:n
        a = 2*pi*(j - 0.5)/n + pi/2;              % centres on a ring around the station
        Pj = P/n; Qj = Q/n;
        GP = addbus(GP, names.buses{1 + j}, d.mv_kv, la0 + 0.08*sin(a), lo0 + 0.08*cos(a)/cl);
        dc = numel(GP.bus);
        GP.Pload_MW(dc) = d.mv_share*Pj; GP.Qload_MVAr(dc) = d.mv_share*Qj;
        GP.shunt_MVAr(dc) = d.cap_share*Q/n;      % capacitor bank of the centre
        % equivalent of npar parallel feeders (overhead/cable mix, per feeder
        % R 0.15 ohm/km, X 0.31 ohm/km, C 0.1 uF/km)
        npar = max(1, ceil(Pj/d.feeder_MW));
        GP = addbr(GP, names.branches{1 + j}, mv, dc, d.feeder_km, 0, 0, 0, ...
            0.15/npar, 1.0e-3/npar, 0.1e-6*npar);
        % LV consumers behind the MV/LV transformers (630 kVA units, ~70 %)
        GP = addbus(GP, names.buses{1 + n + j}, d.lv_kv, la0 + 0.14*sin(a), lo0 + 0.14*cos(a)/cl);
        lv = numel(GP.bus);
        Pl = (1 - d.mv_share)*Pj; Ql = (1 - d.mv_share)*Qj;
        GP.Pload_MW(lv) = Pl; GP.Qload_MVAr(lv) = Ql;
        Sd = 0.63*max(1, ceil(hypot(Pl, Ql)/(0.7*0.63)));
        GP = addbr(GP, names.branches{1 + n + j}, dc, lv, 0, Sd, 0.01, 0.05);
        GP = settap(GP, d.taps, d.lv_vset, 0.025, 0.05);
    end
    info(end+1) = struct('station', st, 'buses', {names.buses}, 'branches', {names.branches}); %#ok<AGROW>
end
end

% ---------------------------------------------------------------------------
function GP = addbus(GP, nm, kv, la, lo)
i = numel(GP.bus) + 1;
GP.bus{i, 1} = nm; GP.kv(i, 1) = kv;
GP.Pload_MW(i, 1) = 0; GP.Qload_MVAr(i, 1) = 0; GP.shunt_MVAr(i, 1) = 0;
GP.Pgen_MW(i, 1) = 0; GP.Pres_MW(i, 1) = 0; GP.Pstor_MW(i, 1) = 0;
GP.Vset_pu(i, 1) = 1; GP.has_src(i, 1) = false;
GP.lat(i, 1) = la; GP.lon(i, 1) = lo;
end

function GP = addbr(GP, nm, f, t, len, Sn, Rpu, Xpu, R, L, C)
if nargin < 9, R = 0; L = 0; C = 0; end
k = numel(GP.branch) + 1;
GP.branch{k, 1} = nm; GP.from(k, 1) = f; GP.to(k, 1) = t;
GP.len_km(k, 1) = len; GP.R_ohm_km(k, 1) = R; GP.L_H_km(k, 1) = L; GP.C_F_km(k, 1) = C;
GP.Sn_MVA(k, 1) = Sn; GP.R_pu(k, 1) = Rpu; GP.X_pu(k, 1) = Xpu;
GP.trip_s(k, 1) = 1e6; GP.in_service(k, 1) = true; GP.is_trafo(k, 1) = Sn > 0;
GP.tap(k, 1) = 1; GP.tap_vset(k, 1) = NaN; GP.tap_step(k, 1) = 0.0125; GP.tap_range(k, 1) = 0.10;
end

function GP = settap(GP, auto, vset, step, range)
% tap changer of the last branch: automatic (target vset) or fixed at nominal
k = numel(GP.branch);
GP.tap_step(k) = step; GP.tap_range(k) = range;
if auto, GP.tap_vset(k) = vset; else, GP.tap_vset(k) = NaN; end
end
