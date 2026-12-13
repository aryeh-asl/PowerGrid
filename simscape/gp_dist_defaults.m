function d = gp_dist_defaults(d, GP)
%GP_DIST_DEFAULTS  Fill missing / invalid fields of a distribution entry (see gp_distribution).
%   d = gp_dist_defaults(struct('station', 'HAIFA'), GP)
%   The south (region of israel_grid) gets 33 kV and longer feeders.
if nargin < 1 || isempty(d), d = struct(); end
south = false;
if isfield(d, 'station') && nargin > 1
    persistent names regs
    try
        if isempty(names)
            net = israel_grid('2025'); names = {net.bus.name}; regs = {net.bus.region};
        end
        j = find(strcmp(names, char(d.station)), 1);
        south = ~isempty(j) && strcmpi(regs{j}, 'south');
    catch
    end
end
def = struct('station', '', 'enabled', false, 'mv_kv', 22 + 11*south, 'n_dc', 3, ...
             'feeder_km', 6 + 9*south, 'feeder_MW', 8, 'mv_share', 0.25, 'cap_share', 0.8, 'lv_kv', 0.4, ...
             'taps', true, 'mv_vset', 1.03, 'lv_vset', 1.0);
out = def;
for f = fieldnames(def)'
    if isfield(d, f{1}) && ~isempty(d.(f{1})), out.(f{1}) = d.(f{1}); end
end
out.station = char(out.station);
out.enabled = logical(out.enabled);
num = @(v, lo, hi, dflt) min(max(ifnan(double(v), dflt), lo), hi);
out.mv_kv = num(out.mv_kv, 1, 70, def.mv_kv);
out.n_dc = round(num(out.n_dc, 1, 12, def.n_dc));
out.feeder_km = num(out.feeder_km, 0.1, 100, def.feeder_km);
out.feeder_MW = num(out.feeder_MW, 1, 50, def.feeder_MW);
out.mv_share = num(out.mv_share, 0.01, 0.99, def.mv_share);
out.cap_share = num(out.cap_share, 0, 1.5, def.cap_share);
out.lv_kv = num(out.lv_kv, 0.2, 1, def.lv_kv);
out.taps = logical(out.taps);
out.mv_vset = num(out.mv_vset, 0.9, 1.1, def.mv_vset);
out.lv_vset = num(out.lv_vset, 0.9, 1.1, def.lv_vset);
d = out;
end

function v = ifnan(v, d)
if ~isscalar(v) || ~isfinite(v), v = d; end
end
