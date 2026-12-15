function fig = plot_lv_voltages(out, varargin)
%PLOT_LV_VOLTAGES  Low-voltage (0.4 kV) bus voltages along a Simscape simulation.
%
%   plot_lv_voltages(out)                    % out = run_ee_grid(...) / sim(...)
%   plot_lv_voltages(out, 'units', 'kV')     % line-to-line RMS volts instead of pu
%
%   Uses the logged bus voltages V_<station>_LV<n> of the distribution network
%   (gp_distribution; grid_gui measures them whenever the distribution takes
%   part).  Top: the amplitude of every LV bus over time (one colour per
%   station, one line style per distribution centre) with the allowed band and
%   the load-flow value (o at the end).  Bottom: lowest / mean / highest LV
%   voltage over time.
%
%   Options: 'units' 'pu' (default) | 'kV';  'band' [0.9 1.1] pu;
%            'pattern' regular expression of the bus names ('_LV\d+$');
%            'step' time step of the amplitude curve [s] (0.002).
o = struct('units', 'pu', 'band', [0.9 1.1], 'pattern', '_LV\d+$', 'step', 0.002);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
v = out.who; v = v(strncmp(v, 'V_', 2));
bus = cellfun(@(s) s(3:end), v, 'UniformOutput', false);
m = ~cellfun(@isempty, regexp(bus, o.pattern, 'once'));
v = v(m); bus = bus(m);
if isempty(v)
    error(['plot_lv_voltages: no low-voltage bus voltages in the results. Let the distribution ' ...
        'network take part (grid_gui, Distribution tab), Build model and Run again.']);
end
GP = []; try, GP = evalin('base', 'GP'); catch, end
try, mname = out.SimulationMetadata.ModelInfo.ModelName; catch, mname = ''; end
f0 = 50; if isstruct(GP) && isfield(GP, 'f0'), f0 = GP.f0; end
tend = out.tout(end);
tg = (1/(2*f0):o.step:tend - 1/(2*f0))';       % amplitude over one cycle centred on tg
if isempty(tg), tg = tend; end
nv = numel(v);
VA = nan(numel(tg), nv); kv = 0.4*ones(1, nv); vlf = nan(1, nv);
for k = 1:nv
    s = out.get(v{k}); y = s.signals.values; tt = s.time;
    if ndims(y) == 3, y = reshape(y, [], size(y, 3)).'; end
    if size(y, 2) ~= 3 && size(y, 1) == 3, y = y.'; end
    for j = 1:numel(tg)                     % amplitude over the cycle around tg(j)
        w = tt > tg(j) - 1/(2*f0) & tt <= tg(j) + 1/(2*f0);
        if any(w), VA(j, k) = mean(max(abs(y(w, :)), [], 1)); end
    end
    if isstruct(GP)
        i = find(strcmp(GP.bus, bus{k}), 1);
        if ~isempty(i)
            kv(k) = GP.kv(i);
            if isfield(GP, 'V_pu'), vlf(k) = GP.V_pu(i); end
        end
    end
    VA(:, k) = VA(:, k) * ee_vscale(mname, bus{k}, kv(k));   % -> pu
end
inkv = strcmpi(o.units, 'kV');
sc = ones(1, nv); if inkv, sc = kv; end                     % pu -> kV line-to-line RMS
Y = VA .* sc; Ylf = vlf .* sc;

% ---- figure
st = regexprep(bus, '_LV\d+$', '');
ust = {}; is = zeros(1, nv);                  % stations in order of appearance
for k = 1:nv
    j = find(strcmp(ust, st{k}), 1);
    if isempty(j), ust{end+1} = st{k}; j = numel(ust); end %#ok<AGROW>
    is(k) = j;
end
col = lines(max(numel(ust), 1));
sty = {'-', '--', ':', '-.'};
fig = figure('Name', 'Low-voltage bus voltages', 'Color', 'w', 'Position', [100 80 980 720]);
ax1 = subplot(3, 1, [1 2]); hold(ax1, 'on'); grid(ax1, 'on');
h = gobjects(nv, 1);
for k = 1:nv
    c = sscanf(regexprep(bus{k}, '.*_LV', ''), '%d'); if isempty(c), c = 1; end
    h(k) = plot(ax1, tg, Y(:, k), sty{mod(c - 1, 4) + 1}, 'Color', col(is(k), :), 'LineWidth', 1.5);
    if ~isnan(Ylf(k))
        plot(ax1, tg(end), Ylf(k), 'o', 'Color', col(is(k), :), 'MarkerFaceColor', col(is(k), :), ...
            'HandleVisibility', 'off');
    end
end
bandline(ax1, o.band, inkv, mean(kv));
ttl = 'Low-voltage buses (0.4 kV)';
if ~isempty(mname), ttl = [ttl ' - ' mname]; end
title(ax1, ttl, 'Interpreter', 'none');
ylabel(ax1, ternary(inkv, 'V [kV line-to-line RMS]', 'V [pu]'));
legend(h, bus, 'Location', 'eastoutside', 'Interpreter', 'none');
ax2 = subplot(3, 1, 3); hold(ax2, 'on'); grid(ax2, 'on');
fill(ax2, [tg; flipud(tg)], [min(Y, [], 2); flipud(max(Y, [], 2))], [0.75 0.85 1], ...
    'EdgeColor', 'none', 'FaceAlpha', 0.6);
plot(ax2, tg, min(Y, [], 2), 'b', tg, mean(Y, 2, 'omitnan'), 'k', tg, max(Y, [], 2), 'r', 'LineWidth', 1.2);
bandline(ax2, o.band, inkv, mean(kv));
legend(ax2, {'range', 'lowest', 'mean', 'highest'}, 'Location', 'eastoutside');
xlabel(ax2, 'time [s]'); ylabel(ax2, ternary(inkv, 'V [kV]', 'V [pu]'));
title(ax2, sprintf('%d LV buses: lowest %.3f, highest %.3f %s at the end', nv, min(Y(end, :)), ...
    max(Y(end, :)), ternary(inkv, 'kV', 'pu')));
linkaxes([ax1 ax2], 'x');
xlim(ax1, [tg(1) max(tg(end), tg(1) + eps)]);

% ---- console summary
fprintf('Low-voltage buses (%s):  end of simulation | lowest along it | load flow\n', ...
    ternary(inkv, 'kV LL RMS', 'pu'));
for k = 1:nv
    fprintf('  %-16s %8.3f  %8.3f  %8.3f\n', bus{k}, Y(end, k), min(Y(:, k)), Ylf(k));
end
end

function bandline(ax, band, inkv, kvm)
f = 1; if inkv, f = kvm; end
yl = [band(1) 1 band(2)]*f;
plot(ax, xlim(ax), yl([1 1]), 'r--', 'LineWidth', 1, 'HandleVisibility', 'off');
plot(ax, xlim(ax), yl([3 3]), 'r--', 'LineWidth', 1, 'HandleVisibility', 'off');
plot(ax, xlim(ax), yl([2 2]), ':', 'Color', [0.4 0.4 0.4], 'HandleVisibility', 'off');
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end
