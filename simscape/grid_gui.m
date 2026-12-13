function app = grid_gui()
%GRID_GUI  Choose the participating substations, view pu / real units, build and run.
%
%   grid_gui
%
%   Left:   table of all substations (from models/IsraelGrid_params.m).  Tick
%           'Include' to take part; presets: all, none, 400 kV only, region,
%           invert.  Load, generation and the AC load flow of the chosen network
%           (gp_subset) are shown in pu (S base 100 MVA, V of rated) or in real
%           units (MW, kV line-to-line RMS).
%   Right:  map - included stations coloured, excluded grey; click a station
%           to include/exclude it.  Lines between included stations are drawn
%           solid, the others dotted.
%   Bottom: Build -> build_ee_grid_model('buses', <selection>, 'units', ...)
%           Run   -> run_ee_grid (timed), then the results map (plot_ee_map)
%
%   The model keeps its selection: its InitFcn re-applies gp_subset, so edits
%   of models/IsraelGrid_params.m still take effect.  Nothing of the existing
%   functions changes behaviour - the GUI only passes options to them.
here = fileparts(fileparts(mfilename('fullpath')));
if ~exist('gp_subset', 'file'), run(fullfile(here, 'setup_powergrid.m')); end
evalin('base', 'IsraelGrid_params;');
GP0 = evalin('base', 'GP');
nb = numel(GP0.bus); Sb = 100;
net = israel_grid('2025');
[~, j] = ismember(GP0.bus, {net.bus.name});
lat = nan(nb, 1); lon = nan(nb, 1); reg = repmat({''}, nb, 1);
lat(j > 0) = [net.bus(j(j > 0)).lat]; lon(j > 0) = [net.bus(j(j > 0)).lon];
reg(j > 0) = {net.bus(j(j > 0)).region};
sel = true(nb, 1);
units = 'pu';
LF = []; info = [];

% ---------------------------------------------------------------- layout
fig = uifigure('Name', 'Israel grid - station selection', 'Position', [60 60 1280 820]);
g = uigridlayout(fig, [3 2]);
g.RowHeight = {'1x', 120, 90}; g.ColumnWidth = {'1.15x', '1x'};

pl = uipanel(g, 'Title', 'Substations'); pl.Layout.Row = 1; pl.Layout.Column = 1;
gl = uigridlayout(pl, [2 1]); gl.RowHeight = {30, '1x'};
gb = uigridlayout(gl, [1 7]); gb.Padding = [0 0 0 0];
gb.ColumnWidth = {50, 50, 75, 60, 60, 60, 60};
uibutton(gb, 'Text', 'All',    'ButtonPushedFcn', @(~,~) preset('all'));
uibutton(gb, 'Text', 'None',   'ButtonPushedFcn', @(~,~) preset('none'));
uibutton(gb, 'Text', '400 kV', 'ButtonPushedFcn', @(~,~) preset('400'));
uibutton(gb, 'Text', 'North',  'ButtonPushedFcn', @(~,~) preset('north'));
uibutton(gb, 'Text', 'Center', 'ButtonPushedFcn', @(~,~) preset('center'));
uibutton(gb, 'Text', 'South',  'ButtonPushedFcn', @(~,~) preset('south'));
uibutton(gb, 'Text', 'Invert', 'ButtonPushedFcn', @(~,~) preset('invert'));
tbl = uitable(gl, 'CellEditCallback', @cellEdit, 'RowName', {});

pm = uipanel(g, 'Title', 'Map (click a station to include / exclude it)');
pm.Layout.Row = [1 2]; pm.Layout.Column = 2;
gm = uigridlayout(pm, [1 1]); gm.Padding = [0 0 0 0];
gx = geoaxes(gm);
try, geobasemap(gx, 'streets-light'); catch, geobasemap(gx, 'landcover'); end
hold(gx, 'on');
nl = numel(GP0.branch); hl = gobjects(nl, 1);
for k = 1:nl
    f = GP0.from(k); t = GP0.to(k);
    if GP0.is_trafo(k) || isnan(lat(f)) || isnan(lat(t)), continue; end
    c = [0.1 0.3 0.85]; w = 1.5; if GP0.kv(f) >= 300, c = [0.85 0.1 0.1]; w = 2.5; end
    hl(k) = geoplot(gx, lat([f t]), lon([f t]), '-', 'Color', c, 'LineWidth', w, ...
        'UserData', c, 'PickableParts', 'none');
end
hs = geoscatter(gx, lat, lon, 60, zeros(nb, 3), 'filled', 'MarkerEdgeColor', 'k', ...
    'ButtonDownFcn', @mapClick);
geolimits(gx, [29.4 33.45], [34.1 35.95]);

% options / units
po = uipanel(g, 'Title', 'Units and model'); po.Layout.Row = 2; po.Layout.Column = 1;
go = uigridlayout(po, [2 8]); go.ColumnWidth = {150, 70, 120, 70, 90, 70, 90, '1x'};
bg = uibuttongroup(go, 'SelectionChangedFcn', @(s,~) setUnits(s.SelectedObject.UserData), ...
    'BorderType', 'none'); bg.Layout.Row = [1 2]; bg.Layout.Column = 1;
uiradiobutton(bg, 'Text', 'Per unit (pu)', 'UserData', 'pu', 'Position', [5 50 140 22], 'Value', true);
uiradiobutton(bg, 'Text', 'Real (MW, kV)', 'UserData', 'real', 'Position', [5 22 140 22]);
uilabel(go, 'Text', 'Model name');
ename = uieditfield(go, 'Value', 'IsraelGridSimscape_sel');
uilabel(go, 'Text', 'Stop time [s]');
estop = uieditfield(go, 'numeric', 'Value', 0.2, 'Limits', [0.01 100]);
uilabel(go, 'Text', 'Breakers');
dbrk = uidropdown(go, 'Items', {'trip', '400', 'all', 'none'}, 'Value', 'trip');
cmeas = uicheckbox(go, 'Text', 'Voltage at all buses', 'Value', true);
cmap = uicheckbox(go, 'Text', 'Map behind blocks', 'Value', true);
uilabel(go, 'Text', 'Timeout [s]');
etmo = uieditfield(go, 'numeric', 'Value', 1800, 'Limits', [10 1e5]);
lstat = uilabel(go, 'Text', '', 'FontWeight', 'bold'); lstat.Layout.Column = [6 8];

% actions + log
pa = uipanel(g, 'Title', 'Actions'); pa.Layout.Row = 3; pa.Layout.Column = [1 2];
ga = uigridlayout(pa, [1 6]); ga.ColumnWidth = {110, 110, 110, 110, 120, '1x'};
uibutton(ga, 'Text', 'Load flow', 'ButtonPushedFcn', @(~,~) loadflow(true));
uibutton(ga, 'Text', 'Build model', 'ButtonPushedFcn', @(~,~) build());
uibutton(ga, 'Text', 'Run', 'ButtonPushedFcn', @(~,~) runsim());
uibutton(ga, 'Text', 'Results map', 'ButtonPushedFcn', @(~,~) results());
uibutton(ga, 'Text', 'Edit parameters', 'ButtonPushedFcn', ...
    @(~,~) edit(fullfile(here, 'models', 'IsraelGrid_params.m')));
logbox = uitextarea(ga, 'Editable', 'off', 'FontName', 'Consolas');

loadflow(false);
app = struct('fig', fig, 'selection', @() GP0.bus(sel));

% ================================================================ callbacks
    function preset(p)
        switch p
            case 'all',    sel(:) = true;
            case 'none',   sel(:) = false;
            case '400',    sel = GP0.kv(:) >= 300;
            case 'invert', sel = ~sel;
            otherwise,     sel = strcmpi(reg(:), p);
        end
        loadflow(false);
    end
    function cellEdit(~, ev)
        if ev.Indices(2) == 1, sel(ev.Indices(1)) = logical(ev.NewData); loadflow(false); end
    end
    function mapClick(~, ev)
        p = ev.IntersectionPoint;
        [d, i] = min((lat - p(1)).^2 + (lon - p(2)).^2);
        if d < 0.05^2
            % co-located 400/161 kV stations: toggle both
            same = abs(lat - lat(i)) < 1e-6 & abs(lon - lon(i)) < 1e-6;
            sel(same) = ~sel(i);
            loadflow(false);
        end
    end
    function setUnits(u)
        units = u; refresh();
    end
    function loadflow(verbose)
        LF = []; info = [];
        if any(sel)
            try
                [LF, info] = gp_subset(GP0, sel, true);
                if verbose
                    say(sprintf('Load flow: %d buses, swing %s %.0f MW, losses %.0f MW, converged %d', ...
                        numel(LF.bus), info.slack, info.slack_MW, info.losses_MW, info.converged));
                    if ~isempty(info.dropped)
                        say(['  not connected (dropped): ' strjoin(info.dropped, ', ')]);
                    end
                end
            catch err
                say(['Load flow failed: ' err.message]);
            end
        end
        refresh();
    end
    function refresh()
        ru = strcmp(units, 'real');
        V = nan(nb, 1); A = nan(nb, 1); act = false(nb, 1);
        if ~isempty(LF)
            [tf, ii] = ismember(GP0.bus, LF.bus);
            V(tf) = LF.V_pu(ii(tf)); A(tf) = LF.Ang_deg(ii(tf)); act = tf;
        end
        Pl = GP0.Pload_MW(:); Pg = GP0.Pgen_MW(:) + GP0.Pres_MW(:) + GP0.Pstor_MW(:);
        if ru
            hdr = {'Include', 'Bus', 'kV', 'Region', 'Load [MW]', 'Gen [MW]', 'Source', 'V [kV]', 'Angle [deg]'};
            Vd = V .* GP0.kv(:);
        else
            hdr = {'Include', 'Bus', 'kV', 'Region', 'Load [pu]', 'Gen [pu]', 'Source', 'V [pu]', 'Angle [deg]'};
            Pl = Pl/Sb; Pg = Pg/Sb; Vd = V;
        end
        fmt = @(x, d) arrayfun(@(y) num2str(round(y*10^d)/10^d), x, 'UniformOutput', false);
        Vs = fmt(Vd, 3 - 2*ru); Vs(isnan(Vd)) = {''};
        As = fmt(A, 2); As(isnan(A)) = {''};
        tbl.Data = [num2cell(sel), GP0.bus(:), num2cell(GP0.kv(:)), reg(:), ...
            fmt(Pl, 2 + 2*~ru), fmt(Pg, 2 + 2*~ru), num2cell(logical(GP0.has_src(:))), Vs, As];
        tbl.ColumnName = hdr;
        tbl.ColumnEditable = [true false(1, 8)];
        tbl.ColumnWidth = {55, 85, 40, 55, 75, 75, 50, 65, 75};
        % map colours: included -> voltage colour (or orange), excluded grey
        C = repmat([0.75 0.75 0.75], nb, 1);
        for i = find(sel)'
            if act(i) && ~isnan(V(i))
                C(i, :) = interp1([0.9; 1.0; 1.1], [0.2 0.2 1; 0.1 0.75 0.1; 1 0.2 0.1], ...
                    min(max(V(i), 0.9), 1.1));
            else
                C(i, :) = [1 0.6 0];          % chosen but cut off from the swing bus
            end
        end
        hs.CData = C;
        hs.SizeData = 40 + 50*sel;
        for k = 1:nl
            if ~isgraphics(hl(k)), continue; end
            on = act(GP0.from(k)) && act(GP0.to(k));
            if on, hl(k).Color = hl(k).UserData; hl(k).LineStyle = '-';
            else, hl(k).Color = [0.7 0.7 0.7]; hl(k).LineStyle = ':'; end
        end
        if isempty(info)
            lstat.Text = 'No station selected';
        else
            if ru, sw = sprintf('%.0f MW', info.slack_MW); lo = sprintf('%.0f MW', info.losses_MW);
            else, sw = sprintf('%.2f pu', info.slack_MW/Sb); lo = sprintf('%.3f pu', info.losses_MW/Sb); end
            lstat.Text = sprintf('%d/%d stations | swing %s %s | losses %s | %s', nnz(act), nb, ...
                info.slack, sw, lo, ternary(info.converged, 'converged', 'NOT converged'));
        end
    end
    function build()
        if ~any(sel), say('Select at least one station.'); return; end
        busy(true); c = onCleanup(@() busy(false));
        say(sprintf('Building %s with %d selected stations ...', ename.Value, nnz(sel)));
        meas = {'HAD400','TLV','JERUSALEM','HAIFA','BEERSHEVA','ASHALIM','EILAT'};
        if cmeas.Value, meas = 'all'; end
        u = 'pu'; if strcmp(units, 'real'), u = 'kV'; end
        try
            build_ee_grid_model('name', ename.Value, 'buses', GP0.bus(sel), 'units', u, ...
                'breakers', dbrk.Value, 'measure', meas, 'map', cmap.Value);
            say(sprintf('Built %s (scopes in %s).', ename.Value, u));
        catch err
            say(['Build failed: ' err.message]);
        end
    end
    function runsim()
        busy(true); c = onCleanup(@() busy(false));
        if ~bdIsLoaded(ename.Value) && ~exist([ename.Value '.slx'], 'file')
            say('Build the model first.'); return
        end
        say(sprintf('Running %s for %.3g s ...', ename.Value, estop.Value));
        try
            out = run_ee_grid('name', ename.Value, 'stop', estop.Value, 'timeout', etmo.Value);
            assignin('base', 'out', out);
            if isempty(out), say('Run failed - see results/ee_timing.txt.'); return; end
            say('Done - results in variable ''out''; times in results/ee_timing.txt.');
            results();
        catch err
            say(['Run failed: ' err.message]);
        end
    end
    function results()
        try
            out = evalin('base', 'out');
            u = 'pu'; if strcmp(units, 'real'), u = 'kV'; end
            plot_ee_map(out, 'units', u);
        catch err
            say(['No results to show: ' err.message]);
        end
    end
    function say(s)
        logbox.Value = [{sprintf('%s  %s', datestr(now, 'HH:MM:SS'), s)}; logbox.Value(:)];
        drawnow limitrate;
    end
    function busy(b)
        if b, fig.Pointer = 'watch'; else, fig.Pointer = 'arrow'; end
        drawnow;
    end
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end
