function h = plot_grid(net, R, d, hour)
%PLOT_GRID  Geographic map of the grid with branch loading.
%   PLOT_GRID(net)               topology (400 kV red, 161 kV blue)
%   PLOT_GRID(net, R, d, hour)   colour = branch loading from RUN_OPF
%                                result R, day d, hour 1..24
%   Bus marker size ~ demand; squares = generation; diamonds = storage.
if nargin < 2, R = []; end
if nargin < 3 || isempty(d), d = 1; end
if nargin < 4 || isempty(hour), hour = 20; end
h = figure('Name', ['Grid map - ' net.name], 'Color', 'w');
hold on; axis equal; box on;
ol = israel_outline();
plot(ol(:,2), ol(:,1), '-', 'Color', [0.75 0.75 0.75], 'LineWidth', 1);
lat = [net.bus.lat]; lon = [net.bus.lon];
f = bus_idx(net, {net.branch.from}); t = bus_idx(net, {net.branch.to});
cmap = [0.1 0.6 0.2; 0.95 0.75 0.1; 0.9 0.4 0.1; 0.8 0 0];
for k = 1:numel(net.branch)
    b = net.branch(k);
    if ~b.inservice, continue; end
    if isempty(R)
        col = [0.2 0.3 0.8]; if net.bus(f(k)).kv >= 300, col = [0.8 0.1 0.1]; end
        lw = 1 + (net.bus(f(k)).kv >= 300);
    else
        ld = R.day(d).loading(k, hour);
        col = cmap(1 + (ld > 0.6) + (ld > 0.85) + (ld > 0.99), :);
        lw = 1 + 2*min(ld, 1.2);
    end
    ls = '-'; if strcmp(b.kind, 'cable'), ls = '--'; end
    plot(lon([f(k) t(k)]), lat([f(k) t(k)]), ls, 'Color', col, 'LineWidth', lw);
end
for k = 1:numel(net.hvdc)
    l = net.hvdc(k); a = bus_idx(net, l.from); b = bus_idx(net, l.to);
    plot(lon([a b]), lat([a b]), ':', 'Color', [0.5 0 0.7], 'LineWidth', 3);
end
pl = zeros(1, numel(net.bus));
for k = 1:numel(net.load), i = bus_idx(net, net.load(k).bus); pl(i) = pl(i) + net.load(k).p; end
scatter(lon, lat, 10 + pl/15, [0.3 0.3 0.3], 'filled');
g = net.gen([net.gen.inservice]);
th = g(~ismember({g.fuel}, {'solar','wind'}));
if ~isempty(th), gi = bus_idx(net, {th.bus}); plot(lon(gi), lat(gi), 'ks', 'MarkerSize', 9, 'LineWidth', 1.5); end
s = net.stor([net.stor.inservice]);
if ~isempty(s), si = bus_idx(net, {s.bus}); plot(lon(si)+0.03, lat(si), 'md', 'MarkerFaceColor', 'm'); end
for k = 1:numel(net.bus)
    if net.bus(k).kv < 300
        text(lon(k)+0.025, lat(k), net.bus(k).name, 'FontSize', 7, 'Interpreter', 'none');
    end
end
xlabel('longitude'); ylabel('latitude');
ttl = net.name;
if ~isempty(R)
    ttl = sprintf('%s - %s, hour %d (green<60%%, yellow<85%%, orange<100%%, red=limit)', ...
                  net.name, R.day(d).season, hour);
end
title(ttl, 'Interpreter', 'none');
xlim([34.15 36.0]); ylim([29.4 33.4]);
end

function o = israel_outline()
% coarse, approximate outline (lat, lon) - for orientation only
o = [33.09 35.10; 32.83 34.97; 32.50 34.89; 32.08 34.77; 31.80 34.63; 31.59 34.49;
     31.22 34.27; 30.50 34.55; 29.95 34.75; 29.49 34.90; 29.55 34.98; 30.50 35.15;
     31.00 35.40; 31.50 35.48; 32.20 35.55; 32.70 35.57; 32.75 35.80; 33.25 35.85;
     33.28 35.62; 33.09 35.10];
end
