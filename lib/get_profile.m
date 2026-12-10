function v = get_profile(season, name)
%GET_PROFILE  24-hour profile for a typical Israeli day.
%   v = GET_PROFILE(season, name)
%   season: 'summer' | 'winter' | 'spring'
%   name:   'load'  - demand, relative to the ANNUAL peak (summer peak = 1)
%           'solar' - PV availability factor (0..1)
%           'wind'  - wind availability factor (0..1)
%   Representative shapes, not measured data - replace with Noga data
%   for detailed studies.
switch season
    case 'summer'   % heat-wave weekday, evening peak
        load = [0.70 0.66 0.63 0.61 0.61 0.63 0.68 0.74 0.80 0.86 0.90 0.93 ...
                0.95 0.97 0.98 0.98 0.97 0.97 0.99 1.00 0.97 0.91 0.84 0.77];
        scale = 1.00; sol = solar_shape(5.7, 19.6, 0.82);
        wind = [0.25 0.25 0.23 0.22 0.20 0.18 0.15 0.12 0.10 0.10 0.12 0.15 ...
                0.20 0.25 0.30 0.35 0.38 0.40 0.40 0.38 0.35 0.32 0.30 0.28];
    case 'winter'   % cold weekday, heating peak at 18-19h
        load = [0.62 0.58 0.56 0.55 0.56 0.60 0.70 0.80 0.84 0.83 0.81 0.79 ...
                0.78 0.77 0.77 0.80 0.88 0.97 1.00 0.98 0.93 0.85 0.76 0.68];
        scale = 0.92; sol = solar_shape(6.6, 16.8, 0.60);
        wind = [0.40 0.42 0.42 0.40 0.40 0.38 0.36 0.33 0.30 0.30 0.30 0.32 ...
                0.33 0.33 0.33 0.35 0.37 0.40 0.42 0.42 0.42 0.41 0.40 0.40];
    case 'spring'   % mild weekend: low demand, high solar -> curtailment risk
        load = [0.55 0.52 0.50 0.49 0.49 0.50 0.53 0.57 0.61 0.64 0.66 0.67 ...
                0.67 0.67 0.67 0.68 0.70 0.74 0.79 0.80 0.77 0.71 0.65 0.59];
        scale = 0.85; sol = solar_shape(6.0, 18.9, 0.88);
        wind = 0.30 * ones(1,24);
    otherwise
        error('get_profile: unknown season "%s"', season);
end
switch name
    case 'load',  v = scale * load;
    case 'solar', v = sol;
    case 'wind',  v = wind;
    case '',      v = ones(1,24);
    otherwise,    error('get_profile: unknown profile "%s"', name);
end
end

function s = solar_shape(sunrise, sunset, peak)
t = (0:23) + 0.5;
s = zeros(1,24);
on = t > sunrise & t < sunset;
s(on) = peak * sin(pi*(t(on)-sunrise)/(sunset-sunrise)).^1.3;
end
