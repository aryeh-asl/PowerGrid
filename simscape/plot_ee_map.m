function fig = plot_ee_map(out, varargin)
%PLOT_EE_MAP  Show a Simscape grid simulation on a map of Israel, with a time slider.
%
%   out = run_ee_grid;            % or out = sim('IsraelGridSimscape');
%   plot_ee_map(out)
%   plot_ee_map(out, 'basemap', 'satellite', 'vlim', [0.9 1.1])
%   plot_ee_map(out, 'units', 'kV')    % labels in kV (line-to-line RMS); colours stay pu
%
%   Lines: 400 kV red, 161 kV blue (transformers dashed).  Buses with a voltage
%   sensor (build_ee_grid_model 'measure', e.g. 'all') are coloured by their
%   voltage amplitude [pu of rated], computed over one 50 Hz cycle; the slider
%   or the Play button moves through the simulation.  Lines that a breaker has
%   opened (GP.trip_s earlier than the shown time) turn grey; branches that are not
%   in the simulated model (partial 'nbus' models) are dotted grey.  Labels:
%   400 kV buses to the left of the point (dark red), 161 kV to the right (blue).
o = struct('basemap', 'streets-light', 'vlim', [0.9 1.1], 'step', 0.005, 'units', 'pu');
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
GP = evalin('base', 'GP');
[lat, lon] = gp_coords(GP);                   % incl. buses added in grid_gui
names = GP.bus(:)';
bi = @(n) find(strcmp(names, n), 1);

% ---- voltage amplitude per measured bus on a common time grid
v = out.who; v = v(strncmp(v, 'V_', 2));
tend = out.tout(end);
tg = (1/50:o.step:tend)';
VA = nan(numel(tg), numel(v)); vb = zeros(1, numel(v)); vkv = zeros(1, numel(v));
for k = 1:numel(v)
    s = out.get(v{k}); y = s.signals.values; tt = s.time;
    if ndims(y) == 3, y = reshape(y, [], size(y, 3)).'; end
    if size(y, 2) ~= 3 && size(y, 1) == 3, y = y.'; end
    for j = 1:numel(tg)
        w = tt > tg(j) - 1/50 & tt <= tg(j);
        if any(w), VA(j, k) = mean(max(abs(y(w, :)), [], 1)); end
    end
    vb(k) = bi(v{k}(3:end));
    kvk = GP.kv(strcmp(GP.bus, v{k}(3:end)));
    try, mname = out.SimulationMetadata.ModelInfo.ModelName; catch, mname = ''; end
    VA(:, k) = VA(:, k) * ee_vscale(mname, v{k}(3:end), kvk);   % -> pu
    vkv(k) = kvk; %#ok<AGROW>
end

% ---- map
fig = figure('Name', 'Israel grid - Simscape simulation', 'Color', 'w', 'Position', [80 60 760 900]);
gx = geoaxes(fig, 'Position', [0.08 0.14 0.84 0.82]);
try, geobasemap(gx, o.basemap); catch, geobasemap(gx, 'landcover'); end
hold(gx, 'on');
nl = numel(GP.branch); hl = gobjects(nl, 1);
% branches that exist in the simulated model (partial models: 'nbus')
inmdl = true(nl, 1);
try
    mdl = out.SimulationMetadata.ModelInfo.ModelName;
    if bdIsLoaded(mdl)
        for k = 1:nl
            bn = regexprep(GP.branch{k}, '[^A-Za-z0-9_\-]', '_');
            inmdl(k) = ~isempty(find_system(mdl, 'SearchDepth', 1, 'Name', bn));
        end
    end
catch
end
for k = 1:nl
    f = bi(GP.bus{GP.from(k)}); t = bi(GP.bus{GP.to(k)});
    if isempty(f) || isempty(t) || ~GP.in_service(k), continue; end
    if ~inmdl(k), c = [0.7 0.7 0.7]; ls = ':'; w = 1;          % not in this model
    elseif GP.is_trafo(k), c = [0.4 0.4 0.4]; ls = '--'; w = 1.5;
    elseif GP.kv(GP.from(k)) >= 300, c = [0.85 0.1 0.1]; ls = '-'; w = 2.5;
    else, c = [0.1 0.3 0.85]; ls = '-'; w = 1.5; end
    hl(k) = geoplot(gx, lat([f t]), lon([f t]), ls, 'Color', c, 'LineWidth', w, 'UserData', c);
end
geoscatter(gx, lat, lon, 18, [0.3 0.3 0.3], 'filled');
hs = geoscatter(gx, lat(vb), lon(vb), 110, VA(end, :)', 'filled', 'MarkerEdgeColor', 'k');
txt = gobjects(numel(v), 1);
for k = 1:numel(v)
    % 400 kV labels to the left, 161 kV to the right (they share sites)
    if GP.kv(strcmp(GP.bus, v{k}(3:end))) >= 300
        txt(k) = text(gx, lat(vb(k)), lon(vb(k)) - 0.04, '', 'FontSize', 7, ...
            'HorizontalAlignment', 'right', 'Color', [0.6 0 0]);
    else
        txt(k) = text(gx, lat(vb(k)), lon(vb(k)) + 0.04, '', 'FontSize', 7, 'Color', [0 0.15 0.5]);
    end
end
colormap(gx, turbo); clim(gx, o.vlim);
cb = colorbar(gx); cb.Label.String = 'Voltage amplitude [pu]';
geolimits(gx, [29.4 33.45], [34.1 35.95]);
ttl = title(gx, '');

% ---- controls
sl = uicontrol(fig, 'Style', 'slider', 'Units', 'normalized', 'Position', [0.2 0.04 0.7 0.04], ...
    'Min', 1, 'Max', numel(tg), 'Value', numel(tg), 'SliderStep', [1 10]/max(1, numel(tg)-1), ...
    'Callback', @(h, ~) show(round(h.Value)));
uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', [0.06 0.04 0.12 0.04], ...
    'String', 'Play', 'Callback', @(~, ~) play());
show(numel(tg));

    function show(j)
        hs.CData = VA(j, :)';
        for kk = 1:numel(v)
            if strcmpi(o.units, 'pu')
                txt(kk).String = sprintf('%s %.3f', v{kk}(3:end), VA(j, kk));
            else                              % pu x base = line-to-line RMS kV
                txt(kk).String = sprintf('%s %.1f kV', v{kk}(3:end), VA(j, kk)*vkv(kk));
            end
        end
        for kk = 1:nl
            if isgraphics(hl(kk)) && inmdl(kk)
                if GP.trip_s(kk) <= tg(j), hl(kk).Color = [0.75 0.75 0.75];
                else, hl(kk).Color = hl(kk).UserData; end
            end
        end
        ttl.String = sprintf('t = %.3f s', tg(j));
        sl.Value = j; drawnow limitrate;
    end
    function play()
        for jj = 1:numel(tg), if ~isvalid(fig), return; end, show(jj); pause(0.02); end
    end
end
