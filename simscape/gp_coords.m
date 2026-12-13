function [lat, lon] = gp_coords(GP)
%GP_COORDS  Latitude / longitude of every bus of a GP struct (column vectors).
%   Buses added in grid_gui carry their own GP.lat / GP.lon; the original
%   substations are looked up in israel_grid('2025').  Unknown buses are put
%   in the centre of the country.
nb = numel(GP.bus);
lat = nan(nb, 1); lon = nan(nb, 1);
if isfield(GP, 'lat') && numel(GP.lat) == nb, lat = GP.lat(:); lon = GP.lon(:); end
miss = isnan(lat) | isnan(lon);
if any(miss)
    net = israel_grid('2025');
    [tf, j] = ismember(GP.bus(:), {net.bus.name});
    blat = [net.bus.lat]; blon = [net.bus.lon];
    m = miss & tf;
    lat(m) = blat(j(m)); lon(m) = blon(j(m));
end
miss = isnan(lat) | isnan(lon);
lat(miss) = 31.5; lon(miss) = 34.9;
end
