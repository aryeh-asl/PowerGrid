function [r, x, b, rate] = branch_params(tech, length_km, circuits, baseMVA)
%BRANCH_PARAMS  Per-unit pi-model parameters of N parallel AC circuits.
%   [r,x,b,rate] = BRANCH_PARAMS(tech, length_km, circuits, baseMVA)
%   tech may be a key ('ohl400') or a struct from TECH_CATALOG.
if ischar(tech), tech = tech_catalog(tech); end
if nargin < 4, baseMVA = 100; end
if tech.is_dc, error('HVDC technologies are modelled as HVDC links, not branches'); end
zb = tech.v_kv^2 / baseMVA;
r = tech.r_ohm_km * length_km / zb / circuits;
x = tech.x_ohm_km * length_km / zb / circuits;
b = tech.b_us_km * 1e-6 * length_km * zb * circuits;
rate = tech.rating_mva * circuits;
end
