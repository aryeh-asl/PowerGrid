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
%   Editing:  in the 'Substations' tab the load (P, Q), capacitor bank, generation
%           (conventional, renewable, storage), voltage setpoint and source flag
%           are editable (pu or MW, as chosen); in the 'Lines' tab in-service
%           and breaker trip time.  Every edit re-solves the load flow and is
%           saved at once, with the selection and the options, to
%           models/grid_settings.json (grid_settings).  IsraelGrid_params
%           applies that file, so the Simscape model uses the same values on
%           its next run, and the GUI opens with them next time.
%           'Defaults' deletes the file and returns to IsraelGrid_params.m.
%           Load / generation values only need 'Run'; changing the selection,
%           a source flag, a line in service or a breaker needs 'Build model'
%           (the status line says so).
%
%   The model keeps its selection: its InitFcn re-applies gp_subset, so edits
%   of models/IsraelGrid_params.m still take effect.  Nothing of the existing
%   functions changes behaviour - the GUI only passes options to them.
here = fileparts(fileparts(mfilename('fullpath')));
if ~exist('gp_subset', 'file'), run(fullfile(here, 'setup_powergrid.m')); end
evalin('base', 'IsraelGrid_params;');          % applies models/grid_settings.json
GP0 = evalin('base', 'GP');
nb = numel(GP0.bus); Sb = 100;
ST = grid_settings('load');
net = israel_grid('2025');
[~, j] = ismember(GP0.bus, {net.bus.name});
lat = nan(nb, 1); lon = nan(nb, 1); reg = repmat({''}, nb, 1);
lat(j > 0) = [net.bus(j(j > 0)).lat]; lon(j > 0) = [net.bus(j(j > 0)).lon];
reg(j > 0) = {net.bus(j(j > 0)).region};
sel = true(nb, 1);
if isstruct(ST.bus) && isfield(ST.bus, 'include')
    [tf, ii] = ismember(GP0.bus, ST.bus.name);
    inc = logical(ST.bus.include(:)); sel(tf) = inc(ii(tf));
end
units = 'pu';
LF = []; info = [];
builtSig = '';                                % structure of the last built model
% bus columns:  field, header, scaled by Sb in pu mode
BF = {'Pload_MW', 'Load P', 1; 'Qload_MVAr', 'Load Q', 1; 'shunt_MVAr', 'Cap.', 1; ...
      'Pgen_MW', 'Gen', 1; 'Pres_MW', 'Renew.', 1; 'Pstor_MW', 'Storage', 1; 'Vset_pu', 'Vset [pu]', 0};

% ---------------------------------------------------------------- layout
fig = uifigure('Name', 'Israel grid - stations, loads and generation', 'Position', [40 40 1440 840]);
g = uigridlayout(fig, [3 2]);
g.RowHeight = {'1x', 120, 90}; g.ColumnWidth = {'1.5x', '1x'};

tg = uitabgroup(g); tg.Layout.Row = 1; tg.Layout.Column = 1;
pl = uitab(tg, 'Title', 'Substations (loads, generation)');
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
pt = uitab(tg, 'Title', 'Lines and transformers');
gt = uigridlayout(pt, [1 1]);
tbr = uitable(gt, 'CellEditCallback', @branchEdit, 'RowName', {});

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
rpu = uiradiobutton(bg, 'Text', 'Per unit (pu)', 'UserData', 'pu', 'Position', [5 50 140 22], 'Value', true);
rre = uiradiobutton(bg, 'Text', 'Real (MW, kV)', 'UserData', 'real', 'Position', [5 22 140 22]);
if strcmp(opt('units', 'pu'), 'real'), rre.Value = true; units = 'real'; else, rpu.Value = true; end
uilabel(go, 'Text', 'Model name');
ename = uieditfield(go, 'Value', opt('model', 'IsraelGridSimscape_sel'), 'ValueChangedFcn', @(~,~) saveSettings());
uilabel(go, 'Text', 'Stop time [s]');
estop = uieditfield(go, 'numeric', 'Value', opt('stop_s', 0.2), 'Limits', [0.01 100], ...
    'ValueChangedFcn', @(~,~) saveSettings());
uilabel(go, 'Text', 'Breakers');
dbrk = uidropdown(go, 'Items', {'trip', '400', 'all', 'none'}, 'Value', opt('breakers', 'trip'), ...
    'ValueChangedFcn', @(~,~) changed(false));
cmeas = uicheckbox(go, 'Text', 'Voltage at all buses', 'Value', opt('measure_all', true), ...
    'ValueChangedFcn', @(~,~) saveSettings());
cmap = uicheckbox(go, 'Text', 'Map behind blocks', 'Value', opt('map', true), ...
    'ValueChangedFcn', @(~,~) saveSettings());
uilabel(go, 'Text', 'Timeout [s]');
etmo = uieditfield(go, 'numeric', 'Value', opt('timeout', 1800), 'Limits', [10 1e5], ...
    'ValueChangedFcn', @(~,~) saveSettings());
lstat = uilabel(go, 'Text', '', 'FontWeight', 'bold'); lstat.Layout.Column = [6 8];
lstat.Layout.Row = 1;
lwarn = uilabel(go, 'Text', '', 'FontWeight', 'bold', 'FontColor', [0.8 0 0]);
lwarn.Layout.Row = 2; lwarn.Layout.Column = [6 8];

% actions + log
pa = uipanel(g, 'Title', 'Actions'); pa.Layout.Row = 3; pa.Layout.Column = [1 2];
ga = uigridlayout(pa, [1 7]); ga.ColumnWidth = {110, 110, 110, 110, 120, 110, '1x'};
uibutton(ga, 'Text', 'Load flow', 'ButtonPushedFcn', @(~,~) loadflow(true));
uibutton(ga, 'Text', 'Build model', 'ButtonPushedFcn', @(~,~) build());
uibutton(ga, 'Text', 'Run', 'ButtonPushedFcn', @(~,~) runsim());
uibutton(ga, 'Text', 'Results map', 'ButtonPushedFcn', @(~,~) results());
uibutton(ga, 'Text', 'Save settings', 'ButtonPushedFcn', @(~,~) saveSettings(true));
uibutton(ga, 'Text', 'Defaults', 'ButtonPushedFcn', @(~,~) defaults(), ...
    'Tooltip', 'Forget all GUI edits - back to models/IsraelGrid_params.m');
logbox = uitextarea(ga, 'Editable', 'off', 'FontName', 'Consolas');

loadflow(false);
if exist(grid_settings('file'), 'file')
    say(['Settings loaded from ' grid_settings('file')]);
    if isfield(ST, 'saved'), say(['  (saved ' char(ST.saved) ')']); end
end
if bdIsLoaded(ename.Value) || exist([ename.Value '.slx'], 'file'), builtSig = sig(); end
refresh();
app = struct('fig', fig, 'selection', @() GP0.bus(sel), 'GP', @() GP0);

% ================================================================ callbacks
    function preset(p)
        switch p
            case 'all',    sel(:) = true;
            case 'none',   sel(:) = false;
            case '400',    sel = GP0.kv(:) >= 300;
            case 'invert', sel = ~sel;
            otherwise,     sel = strcmpi(reg(:), p);
        end
        changed(true);
    end
    function cellEdit(~, ev)
        r = ev.Indices(1); c = ev.Indices(2); v = ev.NewData;
        if c == 1, sel(r) = logical(v); changed(true); return; end
        if c == 7, GP0.has_src(r) = logical(v); changed(true); return; end
        kb = c - 4; if c > 7, kb = c - 5; end          % columns 5..6 -> BF 1..2, 8..12 -> 3..7
        if kb < 1 || kb > size(BF, 1), return; end
        if ischar(v) || isstring(v), v = str2double(v); end
        if ~isscalar(v) || ~isfinite(v)
            say('Not a number - edit ignored.'); refresh(); return
        end
        if BF{kb, 3} && strcmp(units, 'pu'), v = v*Sb; end   % pu -> MW / MVAr
        fld = BF{kb, 1};
        if any(strcmp(fld, {'Pload_MW', 'Qload_MVAr', 'shunt_MVAr'})) && v < 0
            say([BF{kb, 2} ' cannot be negative - edit ignored.']); refresh(); return
        end
        if strcmp(fld, 'Vset_pu') && (v < 0.8 || v > 1.2)
            say('Vset must be within 0.8 .. 1.2 pu - edit ignored.'); refresh(); return
        end
        GP0.(fld)(r) = v;
        say(sprintf('%s: %s = %.4g %s', GP0.bus{r}, BF{kb, 2}, ...
            v, ternary(strcmp(fld, 'Vset_pu'), 'pu', ternary(strcmp(fld, 'Pload_MW') || ...
            strcmp(fld, 'Pgen_MW') || strcmp(fld, 'Pres_MW') || strcmp(fld, 'Pstor_MW'), 'MW', 'MVAr'))));
        if v > 0.1 && any(strcmp(fld, {'Pgen_MW', 'Pres_MW', 'Pstor_MW'})) && ~GP0.has_src(r)
            GP0.has_src(r) = true;
            say('  this bus now has a source block - rebuild the model.');
        end
        changed(true);
    end
    function branchEdit(~, ev)
        r = ev.Indices(1); c = ev.Indices(2); v = ev.NewData;
        if c == 1
            GP0.in_service(r) = logical(v);
            say(sprintf('%s %s', GP0.branch{r}, ternary(v, 'in service', 'out of service')));
        elseif c == 8
            if ischar(v) || isstring(v), v = str2double(v); end
            if ~isscalar(v) || isnan(v) || v <= 0
                say('Trip time must be > 0 s (1e6 = never) - edit ignored.'); refresh(); return
            end
            GP0.trip_s(r) = min(v, 1e6);
            say(sprintf('%s: breaker opens at %s', GP0.branch{r}, ...
                ternary(v >= 1e5, 'never', sprintf('%.4g s', v))));
        end
        changed(true);
    end
    function changed(lf)
        if lf, loadflow(false); else, refresh(); end
        saveSettings();
    end
    function o = opt(f, d)
        o = d;
        if isstruct(ST.sim) && isfield(ST.sim, f) && ~isempty(ST.sim.(f)), o = ST.sim.(f); end
        if ischar(d) && ~ischar(o), o = d; end
        if islogical(d), o = logical(o); end
    end
    function saveSettings(verbose)
        S = struct();
        S.bus = struct('name', {GP0.bus(:)}, 'include', sel(:));
        for q = 1:size(BF, 1), S.bus.(BF{q, 1}) = GP0.(BF{q, 1})(:); end
        S.bus.has_src = logical(GP0.has_src(:));
        S.branch = struct('name', {GP0.branch(:)}, 'in_service', logical(GP0.in_service(:)), ...
            'trip_s', GP0.trip_s(:));
        S.sim = struct('stop_s', estop.Value, 'units', units, 'model', ename.Value, ...
            'breakers', dbrk.Value, 'measure_all', cmeas.Value, 'map', cmap.Value, 'timeout', etmo.Value);
        try
            grid_settings('save', S);
            if nargin && verbose, say(['Saved to ' grid_settings('file')]); end
        catch err
            say(['Could not save settings: ' err.message]);
        end
    end
    function defaults()
        if ~strcmp(uiconfirm(fig, 'Forget all edits made here and return to models/IsraelGrid_params.m?', ...
                'Defaults', 'Options', {'Defaults', 'Cancel'}, 'DefaultOption', 2), 'Defaults'), return; end
        grid_settings('reset');
        evalin('base', 'IsraelGrid_params;');
        GP0 = evalin('base', 'GP'); sel(:) = true;
        say('Back to the defaults of models/IsraelGrid_params.m (settings file deleted).');
        loadflow(false);
    end
    function s = sig()
        % what fixes the block structure of the model
        ld = GP0.Pload_MW(:) > 0 | GP0.shunt_MVAr(:) > 0;
        tr = GP0.trip_s(:) < 1e5;
        s = sprintf('%d', [sel(:); logical(GP0.has_src(:)); ld; logical(GP0.in_service(:)); tr]);
        s = [s dbrk.Value];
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
        units = u; refresh(); saveSettings();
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
        if ru, up = ' [MW]'; uq = ' [MVAr]'; Vd = V .* GP0.kv(:); vu = ' [kV]';
        else,  up = ' [pu]'; uq = ' [pu]';   Vd = V;                vu = ' [pu]'; end
        rnd = @(x, d) round(x*10^d)/10^d;
        X = cell(nb, size(BF, 1)); hb = cell(1, size(BF, 1));
        for q = 1:size(BF, 1)
            x = GP0.(BF{q, 1})(:);
            if BF{q, 3}
                if ~ru, x = x/Sb; end
                hb{q} = [BF{q, 2} ternary(any(strcmp(BF{q, 1}, {'Qload_MVAr', 'shunt_MVAr'})), uq, up)];
            else
                hb{q} = BF{q, 2};
            end
            X(:, q) = num2cell(rnd(x, 1 + 3*~ru));
        end
        fmt = @(x, d) arrayfun(@(y) num2str(rnd(y, d)), x, 'UniformOutput', false);
        Vs = fmt(Vd, 3 - 2*ru); Vs(isnan(Vd)) = {''};
        As = fmt(A, 2); As(isnan(A)) = {''};
        tbl.Data = [num2cell(sel), GP0.bus(:), num2cell(GP0.kv(:)), reg(:), X(:, 1:2), ...
            num2cell(logical(GP0.has_src(:))), X(:, 3:end), Vs, As];
        tbl.ColumnName = [{'Include', 'Bus', 'kV', 'Region'}, hb(1:2), {'Source'}, hb(3:end), ...
            {['V' vu], 'Angle [deg]'}];
        tbl.ColumnEditable = [true false(1, 3) true(1, 3) true(1, size(BF, 1) - 2) false(1, 2)];
        tbl.ColumnWidth = {50, 85, 35, 55, 72, 72, 50, 62, 62, 62, 62, 62, 60, 62};
        % lines / transformers
        fb = GP0.from(:); tb = GP0.to(:);
        typ = repmat({'line'}, nl, 1); typ(logical(GP0.is_trafo(:))) = {'trafo'};
        kvl = max(GP0.kv(fb), GP0.kv(tb)); kvl = kvl(:);
        tbr.Data = [num2cell(logical(GP0.in_service(:))), GP0.branch(:), GP0.bus(fb), GP0.bus(tb), ...
            num2cell(kvl), typ, num2cell(rnd(GP0.len_km(:), 1)), num2cell(GP0.trip_s(:)), ...
            num2cell(act(fb) & act(tb) & logical(GP0.in_service(:)))];
        tbr.ColumnName = {'In service', 'Branch', 'From', 'To', 'kV', 'Type', 'km', ...
            'Trip at [s] (1e6=never)', 'In model'};
        tbr.ColumnEditable = [true false(1, 6) true false];
        tbr.ColumnWidth = {70, 140, 85, 85, 40, 50, 50, 140, 65};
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
        if ~isempty(builtSig) && ~strcmp(builtSig, sig())
            lwarn.Text = 'Structure changed - press Build model before Run';
        elseif isempty(builtSig)
            lwarn.Text = 'Model not built yet';
        else
            lwarn.Text = '';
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
            saveSettings();
            evalin('base', 'IsraelGrid_params;');       % GP of the builder = saved settings
            build_ee_grid_model('name', ename.Value, 'buses', GP0.bus(sel), 'units', u, ...
                'breakers', dbrk.Value, 'measure', meas, 'map', cmap.Value);
            builtSig = sig(); refresh();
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
        saveSettings();                                         % the model's InitFcn reads the saved values
        if ~isempty(builtSig) && ~strcmp(builtSig, sig())
            say('Warning: the structure changed since the build - press Build model first.');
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
