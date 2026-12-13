function xy = ee_map_xy(lat, lon)
%EE_MAP_XY  Simulink canvas coordinates [x y] of a geographic point.
%   Web Mercator (the projection of MATLAB's geographic axes / basemaps), so
%   blocks placed with it line up with the map image of EE_MAP_BACKGROUND.
%   x grows to the east, y to the south (Simulink canvas), 1600 px per degree
%   of longitude, origin at 34.2 E / 33.4 N.
K = 1600;
merc = @(la) log(tan(pi/4 + la(:)*pi/360)) * 180/pi;
xy = [(lon(:) - 34.2)*K, (merc(33.4) - merc(lat))*K];
end
