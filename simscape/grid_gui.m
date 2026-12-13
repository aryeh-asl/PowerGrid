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
%   Distribution: the 'Distribution (MV / LV)' tab adds, below chosen 161 kV
%           substations, the distribution network: HV/MV transformers, MV busbar,
%           feeders, distribution centres (MV consumers, capacitors), MV/LV
%           transformers and LV consumers (gp_distribution).  The demand of the
%           station is moved down into it (the total stays the same).  By default
%           no station has it ('Take part' unticked).
%   Adding:  the 'Add element' tab adds a new consumer, source (conventional or
%           renewable) or storage: click its place on the map (the nearest
%           station becomes its connection, the line length follows from the
%           distance), set name and power, press Add.  It becomes a new bus with
%           a line to that station, saved with the settings (gp_add_element),
%           and is built into the Simscape model like every other bus.
%           Load / generation values only need 'Run'; changing the selection,
%           a source flag, a line in service or a breaker needs 'Build model'
%           (the status line says so).
%
%   The model keeps its selection: its InitFcn re-applies gp_subset, so edits
%   of models/IsraelGrid_params.m still take effect.  Nothing of the existing
%   functions changes behaviour - the GUI only passes options to them.
here = fileparts(fileparts(mfilename('fullpath')));
if ~exist('gp_subset', 'file'), run(fullfile(here, 'setup_powergrid.m')); end
GP0 = loadBase();                              % models/grid_settings.json, transmission level
Sb = 100;
ST = grid_settings('load');
net = israel_grid('2025');
nb = 0; nl = 0; lat = []; lon = []; reg = {}; sel = []; hl = []; hs = []; ht = []; hpick = []; dcon = [];
AF = {'name', 'type', 'to', 'len_km', 'lat', 'lon', 'P_MW', 'Q_MVAr', 'Vset_pu'};
ADD = repmat(cell2struct(cell(numel(AF), 1), AF, 1), 0, 1);   % elements added here
if isfield(ST, 'added') && (isstruct(ST.added) || iscell(ST.added))
    A = ST.added; if iscell(A), A = [A{:}]; end
    for qa = 1:numel(A)
        e0 = cell2struct(cell(numel(AF), 1), AF, 1);
        for fa = AF, if isfield(A(qa), fa{1}), e0.(fa{1}) = A(qa).(fa{1}); end, end
        e0.name = char(e0.name); e0.type = char(e0.type); e0.to = char(e0.to);
        if any(strcmp(GP0.bus, e0.name)), ADD(end+1, 1) = e0; end %#ok<AGROW>
    end
end
DIST = repmat(gp_dist_defaults(struct('station', 'x')), 0, 1);   % distribution settings
if isfield(ST, 'dist') && (isstruct(ST.dist) || iscell(ST.dist))
    A = ST.dist; if iscell(A), A = [A{:}]; end
    for qa = 1:numel(A), DIST(end+1, 1) = gp_dist_defaults(A(qa), GP0); end %#ok<AGROW>
end
GD = []; drow = []; hd = [];                   % GP with distribution, selected row, map dots
TY = {'load', 'gen', 'renew', 'storage'};
TYL = {'Consumer (load)', 'Source - conventional', 'Source - renewable (solar / wind)', 'Storage (battery)'};
inc0 = {};
if isstruct(ST.bus) && isfield(ST.bus, 'include'), inc0 = ST.bus.name(~logical(ST.bus.include(:))); end
setupGP(setdiff(GP0.bus, inc0));
units = 'pu';
LF = []; info = [];
builtSig = '';                                % structure of the last built model
% bus columns:  field, header, scaled by Sb in pu mode
BF = {'Pload_MW', 'Load P', 1; 'Qload_MVAr', 'Load Q', 1; 'shunt_MVAr', 'Cap.', 1; ...
      'Pgen_MW', 'Gen', 1; 'Pres_MW', 'Renew.', 1; 'Pstor_MW', 'Storage', 1; 'Vset_pu', 'Vset [pu]', 0};

% ---------------------------------------------------------------- layout
fig = uifigure('Name', 'Israel grid - stations, loads and generation', 'Position', [40 40 1440 840]);
g = uigridlayout(fig, [3 2]);
g.RowHeight = {'1x', 160, 90}; g.ColumnWidth = {'1.5x', '1x'};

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
tdt = uitab(tg, 'Title', 'Distribution (MV / LV)');
gd = uigridlayout(tdt, [4 1]); gd.RowHeight = {30, '1.3x', 22, '1x'};
gdb = uigridlayout(gd, [1 5]); gdb.ColumnWidth = {90, 90, 190, 90, '1x'}; gdb.Padding = [0 0 0 0];
uibutton(gdb, 'Text', 'All on', 'ButtonPushedFcn', @(~,~) distAll('on'));
uibutton(gdb, 'Text', 'All off', 'ButtonPushedFcn', @(~,~) distAll('off'));
uibutton(gdb, 'Text', 'On for included stations', 'ButtonPushedFcn', @(~,~) distAll('sel'));
uibutton(gdb, 'Text', 'Defaults', 'ButtonPushedFcn', @(~,~) distAll('defaults'), ...
    'Tooltip', 'Distribution parameters of every station back to their defaults (off)');
uilabel(gdb, 'Text', ['  Tick ''Take part'' to model the distribution network below a 161 kV ' ...
    'station (its demand moves down to MV / LV).'], 'WordWrap', 'on');
tdi = uitable(gd, 'RowName', {}, 'CellEditCallback', @distEdit, ...
    'CellSelectionCallback', @(~,ev) distRow(ev));
ldet = uilabel(gd, 'Text', 'Select a station to see its distribution elements', 'FontWeight', 'bold');
tde = uitable(gd, 'RowName', {});
ta = uitab(tg, 'Title', 'Add element (consumer / source / storage)');
gaa = uigridlayout(ta, [3 1]); gaa.RowHeight = {205, 30, '1x'};
gf = uigridlayout(gaa, [6 4]); gf.ColumnWidth = {165, '1x', 150, '1x'}; gf.Padding = [0 0 0 0];
gf.RowHeight = repmat({'1x'}, 1, 6);
place(uilabel(gf, 'Text', 'Type'), 1, 1);
dtyp = place(uidropdown(gf, 'Items', TYL, 'ItemsData', TY, 'Value', 'storage', ...
    'ValueChangedFcn', @(~,ev) typeChanged(ev.PreviousValue)), 1, 2);
place(uilabel(gf, 'Text', 'Name'), 1, 3);
enam = place(uieditfield(gf, 'Value', ''), 1, 4);
place(uilabel(gf, 'Text', 'Connected to'), 2, 1);
dcon = place(uidropdown(gf, 'Items', GP0.bus, 'ValueChangedFcn', @(~,~) conChanged()), 2, 2);
place(uilabel(gf, 'Text', 'Line length [km]'), 2, 3);
elen = place(uieditfield(gf, 'numeric', 'Value', 5, 'Limits', [0.1 500]), 2, 4);
place(uilabel(gf, 'Text', 'Input units'), 3, 1);
daun = place(uidropdown(gf, 'Items', {'Real: MW, MVAr, kV', 'Per unit (pu)'}, ...
    'ItemsData', {'real', 'pu'}, 'Value', opt('add_units', 'real'), 'ValueChangedFcn', @(s,ev) addUnits(ev.PreviousValue)), 3, 2);
akv = GP0.kv(1);                               % kV of the connection (for Vset in kV)
lP = place(uilabel(gf, 'Text', 'P'), 4, 1);
eP = place(uieditfield(gf, 'numeric', 'Value', 0), 4, 2);
lQ = place(uilabel(gf, 'Text', 'Q'), 4, 3);
eQ = place(uieditfield(gf, 'numeric', 'Value', 0), 4, 4);
place(uilabel(gf, 'Text', 'Latitude'), 5, 1);
elat = place(uieditfield(gf, 'numeric', 'Value', 31.8, 'Limits', [29 34], 'ValueDisplayFormat', '%.4f', ...
    'ValueChangedFcn', @(~,~) addLength()), 5, 2);
place(uilabel(gf, 'Text', 'Longitude'), 5, 3);
elon = place(uieditfield(gf, 'numeric', 'Value', 34.9, 'Limits', [34 36.5], 'ValueDisplayFormat', '%.4f', ...
    'ValueChangedFcn', @(~,~) addLength()), 5, 4);
place(uilabel(gf, 'Text', ['Click the place on the map: the nearest station becomes the ' ...
    'connection and the line length follows (both can be changed).'], 'WordWrap', 'on'), 6, [1 3]);
place(uibutton(gf, 'Text', 'Add', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~,~) addElement()), 6, 4);
gab = uigridlayout(gaa, [1 4]); gab.ColumnWidth = {140, 120, 140, '1x'}; gab.Padding = [0 0 0 0];
uibutton(gab, 'Text', 'Remove selected', 'ButtonPushedFcn', @(~,~) removeElement());
uibutton(gab, 'Text', 'Show on map', 'ButtonPushedFcn', @(~,~) showElement());
uibutton(gab, 'Text', 'Move on map', 'ButtonPushedFcn', @(~,~) startMove(arow), ...
    'Tooltip', 'Then click the new place on the map (or click the element itself on the map)');
uilabel(gab, 'Text', '  P, Q: edit in the Substations tab;  km, Lat, Lon editable here');
tad = uitable(gaa, 'RowName', {}, 'CellEditCallback', @addedEdit, ...
    'CellSelectionCallback', @(~,ev) setRow(ev));
arow = [];

mapTitle = ['Map - click a station to include / exclude it ' ...
    '(Add tab: click the place of a new element; click an added element to move it)'];
pm = uipanel(g, 'Title', mapTitle);
moveQ = [];                                    % added element being moved
pm.Layout.Row = [1 2]; pm.Layout.Column = 2;
gm = uigridlayout(pm, [1 1]); gm.Padding = [0 0 0 0];
gx = geoaxes(gm, 'ButtonDownFcn', @mapPlace);
try, geobasemap(gx, 'streets-light'); catch, geobasemap(gx, 'landcover'); end
hold(gx, 'on');
drawMap();
geolimits(gx, [29.4 33.45], [34.1 35.95]);

% options / units
po = uipanel(g, 'Title', 'Units and model'); po.Layout.Row = 2; po.Layout.Column = 1;
go = uigridlayout(po, [4 8]); go.RowHeight = {22, 22, 22, 22}; go.RowSpacing = 6;
go.ColumnWidth = {140, 85, 180, 85, 70, 65, 90, '1x'};
bg = uibuttongroup(go, 'SelectionChangedFcn', @(s,~) setUnits(s.SelectedObject.UserData), ...
    'BorderType', 'none'); bg.Layout.Row = [1 2]; bg.Layout.Column = 1;
rpu = uiradiobutton(bg, 'Text', 'Per unit (pu)', 'UserData', 'pu', 'Position', [5 27 130 20], 'Value', true);
rre = uiradiobutton(bg, 'Text', 'Real (MW, kV)', 'UserData', 'real', 'Position', [5 3 130 20]);
if strcmp(opt('units', 'pu'), 'real'), rre.Value = true; units = 'real'; else, rpu.Value = true; end
% row 1: model name, stop time, breakers;  row 2: timeout, check boxes
place(uilabel(go, 'Text', 'Model name'), 1, 2);
ename = place(uieditfield(go, 'Value', opt('model', 'IsraelGridSimscape_sel'), ...
    'ValueChangedFcn', @(~,~) saveSettings()), 1, 3);
place(uilabel(go, 'Text', 'Stop time [s]'), 1, 4);
estop = place(uieditfield(go, 'numeric', 'Value', opt('stop_s', 0.2), 'Limits', [0.01 100], ...
    'ValueChangedFcn', @(~,~) saveSettings()), 1, 5);
place(uilabel(go, 'Text', 'Breakers'), 1, 6);
dbrk = place(uidropdown(go, 'Items', {'trip', '400', 'all', 'none'}, 'Value', opt('breakers', 'trip'), ...
    'ValueChangedFcn', @(~,~) changed(false)), 1, 7);
place(uilabel(go, 'Text', 'Timeout [s]'), 2, 2);
etmo = place(uieditfield(go, 'numeric', 'Value', opt('timeout', 1800), 'Limits', [10 1e5], ...
    'ValueChangedFcn', @(~,~) saveSettings()), 2, 3);
cmeas = place(uicheckbox(go, 'Text', 'Voltage at all buses', 'Value', opt('measure_all', true), ...
    'ValueChangedFcn', @(~,~) saveSettings()), 2, [4 5]);
cmap = place(uicheckbox(go, 'Text', 'Map behind blocks', 'Value', opt('map', true), ...
    'ValueChangedFcn', @(~,~) saveSettings()), 2, [6 7]);
% rows 3-4: load-flow status and the rebuild warning, full width
lstat = place(uilabel(go, 'Text', '', 'FontWeight', 'bold'), 3, [1 8]);
lwarn = place(uilabel(go, 'Text', '', 'FontWeight', 'bold', 'FontColor', [0.8 0 0]), 4, [1 8]);

% actions + log
pa = uipanel(g, 'Title', 'Actions'); pa.Layout.Row = 3; pa.Layout.Column = [1 2];
ga = uigridlayout(pa, [1 9]); ga.ColumnWidth = {95, 95, 80, 95, 95, 100, 135, 80, '1x'};
uibutton(ga, 'Text', 'Load flow', 'ButtonPushedFcn', @(~,~) loadflow(true));
uibutton(ga, 'Text', 'Build model', 'ButtonPushedFcn', @(~,~) build());
uibutton(ga, 'Text', 'Run', 'ButtonPushedFcn', @(~,~) runsim());
uibutton(ga, 'Text', 'Results map', 'ButtonPushedFcn', @(~,~) results());
uibutton(ga, 'Text', 'LV voltages', 'ButtonPushedFcn', @(~,~) lvplot(true), ...
    'Tooltip', 'Low-voltage (0.4 kV) bus voltages along the simulation (distribution network)');
uibutton(ga, 'Text', 'Save settings', 'ButtonPushedFcn', @(~,~) saveSettings(true));
uibutton(ga, 'Text', 'Close other windows', 'ButtonPushedFcn', @(~,~) closeOthers(), ...
    'Tooltip', 'Close every figure / result window and hide the Simulink windows - this window stays');
uibutton(ga, 'Text', 'Defaults', 'ButtonPushedFcn', @(~,~) defaults(), ...
    'Tooltip', 'Forget all GUI edits - back to models/IsraelGrid_params.m');
logbox = uitextarea(ga, 'Editable', 'off', 'FontName', 'Consolas');

addLabels(true);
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
        elseif c >= 10 && c <= 14
            GP0 = gp_tap_fields(GP0);
            if ~GP0.is_trafo(r), say('Taps: only transformers have them.'); refresh(); return; end
            if c > 10
                if ischar(v) || isstring(v), v = str2double(v); end
                lim = {[0.8 1.2], [0.9 1.1], [0 20], [0.1 5]};
                L = lim{c - 10};
                if ~isscalar(v) || ~isfinite(v) || v < L(1) || v > L(2)
                    say(sprintf('Allowed range %g .. %g - edit ignored.', L)); refresh(); return
                end
            end
            switch c
                case 10
                    if v, GP0.tap_vset(r) = 1.02; else, GP0.tap_vset(r) = NaN; end
                    say(sprintf('%s: tap %s', GP0.branch{r}, ternary(v, ...
                        'automatic (target 1.02 pu at the secondary - editable)', 'fixed')));
                case 11
                    GP0.tap(r) = v;
                    say(sprintf('%s: tap %.4f%s', GP0.branch{r}, v, ternary(isnan(GP0.tap_vset(r)), '', ...
                        ' (start value - the automatic tap changer moves it)')));
                case 12
                    GP0.tap_vset(r) = v;
                    say(sprintf('%s: automatic tap, target %.3f pu', GP0.branch{r}, v));
                case 13
                    GP0.tap_range(r) = v/100;
                    say(sprintf('%s: tap range +-%g %%', GP0.branch{r}, v));
                case 14
                    GP0.tap_step(r) = v/100;
                    say(sprintf('%s: tap step %g %%', GP0.branch{r}, v));
            end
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
        GP0 = gp_tap_fields(GP0);
        S.branch = struct('name', {GP0.branch(:)}, 'in_service', logical(GP0.in_service(:)), ...
            'trip_s', GP0.trip_s(:), 'tap', GP0.tap(:), 'tap_vset', GP0.tap_vset(:), ...
            'tap_step', GP0.tap_step(:), 'tap_range', GP0.tap_range(:));
        S.dist = [];
        if ~isempty(DIST), S.dist = DIST; end
        S.added = [];
        if ~isempty(ADD)
            for q = 1:numel(ADD)                 % P / Q may have been edited in the table
                i = find(strcmp(GP0.bus, ADD(q).name), 1);
                if isempty(i), continue; end
                switch ADD(q).type
                    case 'load',    ADD(q).P_MW = GP0.Pload_MW(i); ADD(q).Q_MVAr = GP0.Qload_MVAr(i);
                    case 'gen',     ADD(q).P_MW = GP0.Pgen_MW(i);
                    case 'renew',   ADD(q).P_MW = GP0.Pres_MW(i);
                    case 'storage', ADD(q).P_MW = GP0.Pstor_MW(i);
                end
                ADD(q).Vset_pu = GP0.Vset_pu(i);
                k = find(strcmp(GP0.branch, [ADD(q).name '-' ADD(q).to]), 1);
                if ~isempty(k), ADD(q).len_km = GP0.len_km(k); end
            end
            S.added = ADD;
        end
        S.sim = struct('stop_s', estop.Value, 'units', units, 'add_units', daun.Value, 'model', ename.Value, ...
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
        ADD = ADD([]); DIST = DIST([]);
        GP0 = loadBase();
        setupGP(GP0.bus); drawMap();
        say('Back to the defaults of models/IsraelGrid_params.m (settings file deleted).');
        loadflow(false);
    end
    % ------------------------------------------------ network / map set-up
    function setupGP(selnames)
        nb = numel(GP0.bus); nl = numel(GP0.branch);
        [lat, lon] = gp_coords(GP0);
        reg = repmat({''}, nb, 1);
        [tf, j] = ismember(GP0.bus, {net.bus.name});
        reg(tf) = {net.bus(j(tf)).region};
        for q = 1:numel(ADD)                     % added: region of the connection
            i = find(strcmp(GP0.bus, ADD(q).name), 1); t = find(strcmp(GP0.bus, ADD(q).to), 1);
            if ~isempty(i) && ~isempty(t), reg{i} = reg{t}; end
        end
        sel = ismember(GP0.bus(:), selnames);
        if ~isempty(dcon) && isgraphics(dcon)
            v = dcon.Value; dcon.Items = GP0.bus;
            if any(strcmp(GP0.bus, v)), dcon.Value = v; end
        end
    end
    function drawMap()
        delete(gx.Children); hd = [];
        hl = gobjects(nl, 1);
        for k = 1:nl
            f = GP0.from(k); t = GP0.to(k);
            if GP0.is_trafo(k), continue; end
            c = [0.1 0.3 0.85]; w = 1.5; if GP0.kv(f) >= 300, c = [0.85 0.1 0.1]; w = 2.5; end
            hl(k) = geoplot(gx, lat([f t]), lon([f t]), '-', 'Color', c, 'LineWidth', w, ...
                'UserData', c, 'PickableParts', 'none');
        end
        hs = geoscatter(gx, lat, lon, 60, zeros(nb, 3), 'filled', 'MarkerEdgeColor', 'k', ...
            'ButtonDownFcn', @mapClick);
        ht = gobjects(numel(ADD), 1);
        mk = struct('load', 'v', 'gen', 's', 'renew', 'p', 'storage', 'd');
        for q = 1:numel(ADD)
            i = find(strcmp(GP0.bus, ADD(q).name), 1);
            if isempty(i), continue; end
            qq = q;
            geoplot(gx, lat(i), lon(i), mk.(ADD(q).type), 'MarkerSize', 14, 'Color', 'k', ...
                'MarkerFaceColor', [1 0.85 0.3], 'LineWidth', 1.5, ...
                'ButtonDownFcn', @(~,ev) elementClick(qq, ev));
            ht(q) = text(gx, lat(i), lon(i) + 0.03, ADD(q).name, 'FontSize', 8, ...
                'FontWeight', 'bold', 'PickableParts', 'none');
        end
        hpick = geoplot(gx, NaN, NaN, '+', 'MarkerSize', 18, 'LineWidth', 2.5, ...
            'Color', [0.8 0 0.8], 'PickableParts', 'none');
    end
    % ------------------------------------------------ adding elements
    function addLabels(newName)
        u = 'MW'; uq = 'MVAr'; uv = 'kV';
        if strcmp(daun.Value, 'pu'), u = 'pu'; uq = 'pu'; uv = 'pu'; end
        switch dtyp.Value
            case 'load',    lP.Text = ['P demand [' u ']']; lQ.Text = ['Q demand [' uq ']'];
            case 'storage', lP.Text = ['P [' u '] (+dis/-charge)']; lQ.Text = ['Vset [' uv ']'];
            otherwise,      lP.Text = ['P generation [' u ']']; lQ.Text = ['Vset [' uv ']'];
        end
        if newName
            vb = 1; if strcmp(daun.Value, 'real'), vb = akv; end      % Vset base
            if ~strcmp(dtyp.Value, 'load') && (eQ.Value < 0.8*vb || eQ.Value > 1.2*vb)
                eQ.Value = round(1.01*vb*100)/100;
            end
            pre = struct('load', 'LOAD', 'gen', 'GEN', 'renew', 'RES', 'storage', 'STOR');
            n = 1; while any(strcmpi(GP0.bus, sprintf('%s%d', pre.(dtyp.Value), n))), n = n + 1; end
            if isempty(enam.Value) || ~isempty(regexp(enam.Value, '^(LOAD|GEN|RES|STOR)\d+$', 'once'))
                enam.Value = sprintf('%s%d', pre.(dtyp.Value), n);
            end
        end
    end
    function addUnits(prev)
        % input units changed: convert what is already typed
        if strcmp(prev, daun.Value), return; end
        toReal = strcmp(daun.Value, 'real');
        f = Sb; if ~toReal, f = 1/Sb; end
        eP.Value = eP.Value*f;
        if strcmp(dtyp.Value, 'load')
            eQ.Value = eQ.Value*f;
        elseif toReal
            eQ.Value = round(eQ.Value*akv*100)/100;
        else
            eQ.Value = round(eQ.Value/akv*1e4)/1e4;
        end
        addLabels(false); saveSettings();
    end
    function typeChanged(prev)
        % Q (consumer) and Vset (source / storage) share the second field
        if strcmp(dtyp.Value, 'load') ~= strcmp(prev, 'load'), eQ.Value = 0; end
        addLabels(true);
    end
    function conChanged()
        % new connection: keep Vset in pu if it is typed in kV
        t = find(strcmp(GP0.bus, dcon.Value), 1);
        if isempty(t), return; end
        if strcmp(daun.Value, 'real') && ~strcmp(dtyp.Value, 'load') && GP0.kv(t) ~= akv
            eQ.Value = round(eQ.Value/akv*GP0.kv(t)*100)/100;
        end
        akv = GP0.kv(t);
        addLength();
    end
    function mapPlace(~, ev)
        p = ev.IntersectionPoint;
        if ~isempty(moveQ), moveTo(p(1), p(2)); return; end
        if tg.SelectedTab ~= ta, return; end
        elat.Value = min(max(p(1), 29), 34); elon.Value = min(max(p(2), 34), 36.5);
        d = (lat - p(1)).^2 + ((lon - p(2))*cosd(p(1))).^2;
        near = find(d <= min(d) + 1e-9);
        [~, m] = min(GP0.kv(near)); dcon.Value = GP0.bus{near(m)};   % 161 kV of a 400/161 site
        conChanged();
    end
    function addLength()
        t = find(strcmp(GP0.bus, dcon.Value), 1);
        if isempty(t), return; end
        elen.Value = routeKm(lat(t), lon(t), elat.Value, elon.Value);
        hpick.LatitudeData = elat.Value; hpick.LongitudeData = elon.Value;
    end
    function addElement()
        e = cell2struct(cell(numel(AF), 1), AF, 1);
        e.name = strtrim(enam.Value); e.type = dtyp.Value; e.to = dcon.Value;
        e.len_km = elen.Value; e.lat = elat.Value; e.lon = elon.Value;
        fct = 1; vb = akv;                       % real input: MW, MVAr, kV
        if strcmp(daun.Value, 'pu'), fct = Sb; vb = 1; end
        e.P_MW = eP.Value*fct; e.Q_MVAr = 0; e.Vset_pu = 1.01;
        if strcmp(e.type, 'load')
            e.Q_MVAr = eQ.Value*fct; e.Vset_pu = 1;
            if e.P_MW < 0 || e.Q_MVAr < 0
                uialert(fig, 'A consumer takes power: P and Q must be >= 0.', 'Add element'); return
            end
        else
            e.Vset_pu = eQ.Value/vb;
            if e.Vset_pu < 0.8 || e.Vset_pu > 1.2
                uialert(fig, sprintf('Vset must be within %.4g .. %.4g %s (0.8 .. 1.2 pu).', ...
                    0.8*vb, 1.2*vb, ternary(vb == 1, 'pu', 'kV')), 'Add element'); return
            end
        end
        try
            G = gp_add_element(GP0, e);
        catch err
            uialert(fig, err.message, 'Add element'); return
        end
        keepSel = [GP0.bus(sel); {e.name}];
        GP0 = G; ADD(end+1, 1) = e;
        if ~isfield(GP0, 'lat') || numel(GP0.lat) ~= numel(GP0.bus)
            [GP0.lat, GP0.lon] = gp_coords(GP0);
        end
        setupGP(keepSel);
        drawMap();
        say(sprintf('Added %s: %s, %.4g MW, line %.1f km to %s (%g kV) - press Build model.', ...
            e.name, TYL{strcmp(TY, e.type)}, e.P_MW, e.len_km, e.to, GP0.kv(end)));
        addLabels(true);
        changed(true);
    end
    function removeElement()
        if isempty(arow) || arow > numel(ADD)
            say('Select an element in the table first.'); return
        end
        gone = {ADD(arow).name};
        ch = true;                               % elements connected to it go too
        while ch
            ch = false;
            for q = 1:numel(ADD)
                if ~ismember(ADD(q).name, gone) && ismember(ADD(q).to, gone)
                    gone{end+1} = ADD(q).name; ch = true; %#ok<AGROW>
                end
            end
        end
        if ~strcmp(uiconfirm(fig, ['Remove ' strjoin(gone, ', ') '?'], 'Remove element', ...
                'Options', {'Remove', 'Cancel'}, 'DefaultOption', 2), 'Remove'), return; end
        keepSel = GP0.bus(sel);
        ADD = ADD(~ismember({ADD.name}, gone)); arow = [];
        saveSettings();                          % then rebuild GP from the saved state
        GP0 = loadBase();
        setupGP(keepSel); drawMap();
        say(['Removed ' strjoin(gone, ', ') ' - press Build model.']);
        changed(true);
    end
    function showElement()
        if isempty(arow) || arow > numel(ADD), return; end
        i = find(strcmp(GP0.bus, ADD(arow).name), 1);
        if isempty(i), return; end
        geolimits(gx, lat(i) + [-0.25 0.25], lon(i) + [-0.25 0.25]);
    end
    function setRow(ev)
        arow = [];
        if ~isempty(ev.Indices), arow = ev.Indices(1, 1); end
    end
    function addedEdit(~, ev)
        r = ev.Indices(1); v = ev.NewData;
        if ischar(v) || isstring(v), v = str2double(v); end
        i = find(strcmp(GP0.bus, ADD(r).name), 1);
        if any(ev.Indices(2) == [10 11]) && ~isempty(i)
            la = lat(i); lo = lon(i);
            if ev.Indices(2) == 10, la = v; else, lo = v; end
            if ~isscalar(v) || ~isfinite(v) || la < 29 || la > 34 || lo < 34 || lo > 36.5
                say('Location outside the map (lat 29..34, lon 34..36.5) - edit ignored.'); refresh(); return
            end
            moveQ = r; moveTo(la, lo); return
        end
        if ev.Indices(2) ~= 5 || ~isscalar(v) || ~isfinite(v) || v < 0.1
            say('Line length must be >= 0.1 km - edit ignored.'); refresh(); return
        end
        k = find(strcmp(GP0.branch, [ADD(r).name '-' ADD(r).to]), 1);
        ADD(r).len_km = v;
        if ~isempty(k), GP0.len_km(k) = v; end
        say(sprintf('%s: line to %s = %.1f km', ADD(r).name, ADD(r).to, v));
        changed(true);
    end
    % ------------------------------------------------ moving added elements
    function elementClick(q, ev)
        if isequal(moveQ, q)                    % second click on it: cancel
            moveQ = []; pm.Title = mapTitle; hpick.LatitudeData = NaN; hpick.LongitudeData = NaN;
            say('Move cancelled.'); return
        end
        if ~isempty(moveQ)                      % moving another one: put it here
            p = ev.IntersectionPoint; moveTo(p(1), p(2)); return
        end
        startMove(q);
    end
    function startMove(q)
        if isempty(q) || q > numel(ADD)
            say('Select an added element in the table (or click it on the map) first.'); return
        end
        i = find(strcmp(GP0.bus, ADD(q).name), 1);
        if isempty(i), return; end
        moveQ = q; arow = q;
        hpick.LatitudeData = lat(i); hpick.LongitudeData = lon(i);
        pm.Title = sprintf('MOVING %s: click its new place on the map (click %s again to cancel)', ...
            ADD(q).name, ADD(q).name);
        say(sprintf('Moving %s - click its new place on the map.', ADD(q).name));
    end
    function moveTo(la, lo)
        q = moveQ; moveQ = []; pm.Title = mapTitle;
        if isempty(q) || q > numel(ADD), return; end
        la = min(max(la, 29), 34); lo = min(max(lo, 34), 36.5);
        if ~isfield(GP0, 'lat') || numel(GP0.lat) ~= numel(GP0.bus)
            [GP0.lat, GP0.lon] = gp_coords(GP0);
        end
        i = find(strcmp(GP0.bus, ADD(q).name), 1);
        if isempty(i), return; end
        GP0.lat(i) = la; GP0.lon(i) = lo; lat(i) = la; lon(i) = lo;
        ADD(q).lat = la; ADD(q).lon = lo;
        % its own line and the lines of elements connected to it follow the new distance
        msg = {};
        for r = 1:numel(ADD)
            if r ~= q && ~strcmp(ADD(r).to, ADD(q).name), continue; end
            a = find(strcmp(GP0.bus, ADD(r).name), 1); b = find(strcmp(GP0.bus, ADD(r).to), 1);
            k = find(strcmp(GP0.branch, [ADD(r).name '-' ADD(r).to]), 1);
            if isempty(a) || isempty(b) || isempty(k), continue; end
            GP0.len_km(k) = routeKm(lat(a), lon(a), lat(b), lon(b)); ADD(r).len_km = GP0.len_km(k);
            msg{end+1} = sprintf('%s %.1f km', GP0.branch{k}, GP0.len_km(k)); %#ok<AGROW>
        end
        drawMap();
        say(sprintf('Moved %s to %.4f, %.4f (line: %s). Build model to update the Simulink layout.', ...
            ADD(q).name, la, lo, strjoin(msg, ', ')));
        changed(true);
    end
    % ------------------------------------------------ distribution network
    function G = loadBase()
        % IsraelGrid_params (with the saved edits) without the distribution network:
        % the GUI edits the transmission level and adds the distribution itself
        setappdata(0, 'grid_settings_nodist', true);
        cl = onCleanup(@() rmappdata(0, 'grid_settings_nodist'));
        evalin('base', 'IsraelGrid_params;');
        G = evalin('base', 'GP');
    end
    function c = distCand()
        % 161 kV-level stations with demand (incl. added consumers)
        c = find(GP0.kv(:) >= 60 & GP0.kv(:) < 300 & GP0.Pload_MW(:) > 0);
    end
    function d = dget(st)
        d = [];
        if ~isempty(DIST), d = DIST(find(strcmp({DIST.station}, st), 1)); end
        if isempty(d), d = gp_dist_defaults(struct('station', st), GP0); end
    end
    function dset(d)
        k = [];
        if ~isempty(DIST), k = find(strcmp({DIST.station}, d.station), 1); end
        if isempty(k), DIST(end+1, 1) = d; else, DIST(k) = d; end
    end
    function on = distOn()
        % stations whose distribution takes part (enabled, included, with demand)
        on = {};
        for q = 1:numel(DIST)
            i = find(strcmp(GP0.bus, DIST(q).station), 1);
            if DIST(q).enabled && ~isempty(i) && sel(i) && GP0.Pload_MW(i) > 0 ...
                    && GP0.kv(i) >= 60 && GP0.kv(i) < 300
                on{end+1} = DIST(q).station; %#ok<AGROW>
            end
        end
    end
    function [G, nms] = withDist()
        % GP0 + distribution of the participating stations, and the bus names taking part
        on = distOn();
        G = GP0; nms = GP0.bus(sel);
        if isempty(on), GD = G; return; end
        D = DIST(ismember({DIST.station}, on));
        [G, inf0] = gp_distribution(GP0, D);
        for q = 1:numel(inf0), nms = [nms; inf0(q).buses(:)]; end %#ok<AGROW>
        GD = G;
    end
    function distAll(mode)
        c = distCand();
        if strcmp(mode, 'defaults'), DIST = DIST([]); changed(true); return; end
        for q = c(:)'
            d = dget(GP0.bus{q});
            switch mode
                case 'on',  d.enabled = true;
                case 'off', d.enabled = false;
                case 'sel', d.enabled = sel(q);
            end
            dset(d);
        end
        say(sprintf('Distribution: %d station(s) take part.', numel(distOn())));
        changed(true);
    end
    function distRow(ev)
        if isempty(ev.Indices), return; end
        drow = ev.Indices(1, 1); refresh();
    end
    function distEdit(~, ev)
        c = distCand(); r = ev.Indices(1); col = ev.Indices(2); v = ev.NewData;
        if r > numel(c), return; end
        d = dget(GP0.bus{c(r)});
        if col == 1
            d.enabled = logical(v);
        elseif col == 11
            d.taps = logical(v);
        else
            if ischar(v) || isstring(v), v = str2double(v); end
            if ~isscalar(v) || ~isfinite(v), say('Not a number - edit ignored.'); refresh(); return; end
            fl = {5, 'mv_kv', 1; 6, 'n_dc', 1; 7, 'feeder_km', 1; 8, 'feeder_MW', 1; ...
                  9, 'mv_share', 0.01; 10, 'cap_share', 0.01; 12, 'mv_vset', 1; 13, 'lv_vset', 1};
            m = find([fl{:, 1}] == col, 1);
            if isempty(m), return; end
            d.(fl{m, 2}) = v*fl{m, 3};
        end
        d0 = d; d = gp_dist_defaults(d, GP0);         % limits
        if ~isequal(d0, d), say('Value limited to its allowed range.'); end
        dset(d);
        say(sprintf('Distribution %s: %s', d.station, ternary(d.enabled, sprintf( ...
            '%g kV, %d centres, feeders %g km / %g MW, MV %g %%, capacitors %g %% of Q, taps %s', d.mv_kv, ...
            d.n_dc, d.feeder_km, d.feeder_MW, 100*d.mv_share, 100*d.cap_share, ternary(d.taps, ...
            sprintf('auto (MV %.3f, LV %.3f pu)', d.mv_vset, d.lv_vset), 'fixed at nominal')), 'off')));
        drow = r;
        changed(true);
    end
    function refreshDist(ru, rnd)
        c = distCand(); nc = numel(c);
        T = cell(nc, 17);
        Vlf = containers.Map('KeyType', 'char', 'ValueType', 'double');
        if ~isempty(LF), for q = 1:numel(LF.bus), Vlf(LF.bus{q}) = LF.V_pu(q); end, end
        for r = 1:nc
            i = c(r); st = GP0.bus{i}; d = dget(st);
            P = GP0.Pload_MW(i); Q = GP0.Qload_MVAr(i); n = d.n_dc;
            Pl = (1 - d.mv_share)*P/n; Ql = (1 - d.mv_share)*Q/n;
            units630 = n*max(1, ceil(hypot(Pl, Ql)/(0.7*0.63)));
            vmin = NaN;
            for j = 1:n
                key = sprintf('%s_LV%d', st, j);
                if isKey(Vlf, key), vmin = min([vmin, Vlf(key)], [], 'omitnan'); end
            end
            vs = ''; if ~isnan(vmin), vs = num2str(rnd(ternary(ru, vmin*d.lv_kv, vmin), 3)); end
            T(r, :) = {d.enabled, st, reg{i}, rnd(P/ternary(ru, 1, Sb), 1 + 3*~ru), d.mv_kv, n, ...
                d.feeder_km, d.feeder_MW, rnd(100*d.mv_share, 1), rnd(100*d.cap_share, 1), ...
                d.taps, d.mv_vset, d.lv_vset, ...
                75*max(1, ceil(hypot(P, Q)/(0.7*75))), units630, ...
                round((1 - d.mv_share)*P*1e3/4.4), vs};
        end
        tdi.Data = T;
        [tdi.ColumnName, tdi.ColumnWidth] = headers({'Take part', 'Station', 'Region', ...
            ['Demand' ternary(ru, ' [MW]', ' [pu]')], 'MV [kV]', 'Centres', 'Feeder [km]', ...
            'Feeder cap. [MW]', 'MV consumers [%]', 'Capacitors [% of Q]', 'Auto taps', ...
            'MV target [pu]', 'LV target [pu]', 'HV/MV [MVA]', ...
            'MV/LV units [630 kVA]', 'LV consumers (approx.)', ['V LV min' ternary(ru, ' [kV]', ' [pu]')]}, ...
            [50, 85, 55, 60, 45, 50, 50, 55, 70, 70, 45, 55, 55, 55, 70, 75, 60]);
        tdi.ColumnEditable = [true false(1, 3) true(1, 9) false(1, 4)];
        % map: dots of the distribution buses in the load flow
        dm = [];
        if ~isempty(LF) && isfield(LF, 'lat'), dm = ~ismember(LF.bus, GP0.bus); end
        if any(dm)
            Cd = interp1([0.9; 1.0; 1.1], [0.2 0.2 1; 0.1 0.75 0.1; 1 0.2 0.1], min(max(LF.V_pu(dm), 0.9), 1.1));
            if isempty(hd) || ~isgraphics(hd)
                hd = geoscatter(gx, LF.lat(dm), LF.lon(dm), 18, Cd, 'filled', 'MarkerEdgeColor', [0.3 0.3 0.3], ...
                    'PickableParts', 'none');
            else
                set(hd, 'LatitudeData', LF.lat(dm), 'LongitudeData', LF.lon(dm), 'CData', Cd);
            end
        elseif ~isempty(hd) && isgraphics(hd)
            set(hd, 'LatitudeData', NaN, 'LongitudeData', NaN, 'CData', [0 0 0]);
        end
        % elements of the selected station
        if isempty(drow) || drow > nc
            tde.Data = {}; ldet.Text = 'Select a station to see its distribution elements'; return
        end
        st = GP0.bus{c(drow)}; d = dget(st);
        d1 = d; d1.enabled = true;
        G = gp_distribution(GP0, d1);
        nmz = gp_dist_names(st, d.n_dc);
        E = cell(0, 7);
        pu = @(x) rnd(x/ternary(ru, 1, Sb), 1 + 3*~ru);
        for nm = [nmz.buses(1), nmz.branches(1), reshape([nmz.branches(2:1+d.n_dc); ...
                nmz.buses(2:1+d.n_dc); nmz.branches(2+d.n_dc:end); nmz.buses(2+d.n_dc:end)], 1, [])]
            b = find(strcmp(G.bus, nm{1}), 1); k = find(strcmp(G.branch, nm{1}), 1);
            if ~isempty(b)
                v = ''; if isKey(Vlf, nm{1}), v = num2str(rnd(ternary(ru, Vlf(nm{1})*G.kv(b), Vlf(nm{1})), 3)); end
                if endsWith(nm{1}, '_MV'), kind = 'MV busbar';
                elseif contains(nm{1}, '_DC'), kind = sprintf('Distribution centre (MV consumers, %s capacitors)', ...
                        [num2str(pu(G.shunt_MVAr(b))) ternary(ru, ' MVAr', ' pu')]);
                else, kind = 'LV consumers'; end
                E(end+1, :) = {nm{1}, kind, num2str(G.kv(b)), '', pu(G.Pload_MW(b)), pu(G.Qload_MVAr(b)), v}; %#ok<AGROW>
            elseif ~isempty(k)
                kvs = sprintf('%g/%g', G.kv(G.from(k)), G.kv(G.to(k)));
                tps = '';
                if G.is_trafo(k) && ~isempty(LF) && isfield(LF, 'tap')
                    kk = find(strcmp(LF.branch, nm{1}), 1);
                    if ~isempty(kk), tps = sprintf(', tap %.4f (%+d)', LF.tap(kk), ...
                            round((LF.tap(kk) - 1)/LF.tap_step(kk))); end
                end
                if G.is_trafo(k) && G.kv(G.to(k)) < 1
                    kind = ['MV/LV transformers' tps]; rt = sprintf('%d x 630 kVA', round(G.Sn_MVA(k)/0.63));
                elseif G.is_trafo(k)
                    kind = ['HV/MV transformers' tps]; rt = sprintf('%d x 75 MVA', round(G.Sn_MVA(k)/75));
                else
                    kind = 'MV feeders'; kvs = sprintf('%g', G.kv(G.from(k)));
                    rt = sprintf('%d x %g km', round(0.15/G.R_ohm_km(k)), G.len_km(k));
                end
                E(end+1, :) = {nm{1}, kind, kvs, rt, '', '', ''}; %#ok<AGROW>
            end
        end
        tde.Data = E;
        [tde.ColumnName, tde.ColumnWidth] = headers({'Element', 'Kind', 'kV', 'Size', ...
            ['P' ternary(ru, ' [MW]', ' [pu]')], ['Q' ternary(ru, ' [MVAr]', ' [pu]')], ...
            ['V' ternary(ru, ' [kV]', ' [pu]')]}, [95, 300, 55, 110, 60, 60, 60]);
        ldet.Text = sprintf('Distribution elements of %s%s', st, ...
            ternary(d.enabled && any(strcmp(distOn(), st)), '', ' (not taking part - shown for preview)'));
    end
    function s = sig()
        % what fixes the block structure of the model
        ld = GP0.Pload_MW(:) > 0 | GP0.shunt_MVAr(:) > 0;
        tr = GP0.trip_s(:) < 1e5;
        s = sprintf('%d', [sel(:); logical(GP0.has_src(:)); ld; logical(GP0.in_service(:)); tr]);
        s = [s dbrk.Value];
        on = distOn();                           % distribution: stations and centres
        for q = 1:numel(on)
            d = dget(on{q}); s = [s sprintf('|%s%d', on{q}, d.n_dc)]; %#ok<AGROW>
        end
    end
    function mapClick(~, ev)
        p = ev.IntersectionPoint;
        if ~isempty(moveQ), moveTo(p(1), p(2)); return; end
        [d, i] = min((lat - p(1)).^2 + (lon - p(2)).^2);
        if tg.SelectedTab == ta                  % Add tab: station = connection
            if d < 0.05^2, dcon.Value = GP0.bus{i}; conChanged(); end
            return
        end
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
                [G, nms] = withDist();
                [LF, info] = gp_subset(G, nms, true);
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
            X(:, q) = num2cell(rnd(x, ternary(BF{q, 3}, 1 + 3*~ru, 3)));   % Vset: 3 decimals
        end
        fmt = @(x, d) arrayfun(@(y) num2str(rnd(y, d)), x, 'UniformOutput', false);
        Vs = fmt(Vd, 3 - 2*ru); Vs(isnan(Vd)) = {''};
        As = fmt(A, 2); As(isnan(A)) = {''};
        tbl.Data = [num2cell(sel), GP0.bus(:), num2cell(GP0.kv(:)), reg(:), X(:, 1:2), ...
            num2cell(logical(GP0.has_src(:))), X(:, 3:end), Vs, As];
        [tbl.ColumnName, tbl.ColumnWidth] = headers([{'Include', 'Bus', 'kV', 'Region'}, hb(1:2), ...
            {'Source'}, hb(3:end), {['V' vu], 'Angle [deg]'}], ...
            [50, 85, 35, 55, 60, 60, 50, 55, 55, 55, 55, 50, 55, 55]);
        tbl.ColumnEditable = [true false(1, 3) true(1, 3) true(1, size(BF, 1) - 2) false(1, 2)];
        % lines / transformers
        fb = GP0.from(:); tb = GP0.to(:);
        typ = repmat({'line'}, nl, 1); typ(logical(GP0.is_trafo(:))) = {'trafo'};
        kvl = max(GP0.kv(fb), GP0.kv(tb)); kvl = kvl(:);
        GP0 = gp_tap_fields(GP0);
        tr = logical(GP0.is_trafo(:));
        TP = repmat({''}, nl, 6);                % taps: transformers only
        for k = find(tr)'
            tl = ''; pz = '';
            if ~isempty(LF) && isfield(LF, 'tap')
                kk = find(strcmp(LF.branch, GP0.branch{k}), 1);
                if ~isempty(kk)
                    tl = rnd(LF.tap(kk), 4);
                    pz = sprintf('%+d', round((LF.tap(kk) - 1)/GP0.tap_step(k)));
                end
            end
            vs = ''; if ~isnan(GP0.tap_vset(k)), vs = rnd(GP0.tap_vset(k), 3); end
            TP(k, :) = {rnd(GP0.tap(k), 4), vs, rnd(100*GP0.tap_range(k), 2), rnd(100*GP0.tap_step(k), 3), tl, pz};
        end
        tbr.Data = [num2cell(logical(GP0.in_service(:))), GP0.branch(:), GP0.bus(fb), GP0.bus(tb), ...
            num2cell(kvl), typ, num2cell(rnd(GP0.len_km(:), 1)), num2cell(GP0.trip_s(:)), ...
            num2cell(act(fb) & act(tb) & logical(GP0.in_service(:))), ...
            num2cell(tr & ~isnan(GP0.tap_vset(:))), TP];
        [tbr.ColumnName, tbr.ColumnWidth] = headers({'In service', 'Branch', 'From', 'To', 'kV', ...
            'Type', 'km', 'Trip at [s] (1e6 = never)', 'In model', 'Auto tap', 'Tap [pu]', ...
            'Target V [pu]', 'Tap range [+-%]', 'Tap step [%]', 'Tap in load flow', 'Position [steps]'}, ...
            [55, 140, 85, 85, 40, 50, 50, 90, 55, 45, 60, 60, 60, 50, 60, 65]);
        tbr.ColumnEditable = [true false(1, 6) true false true(1, 5) false(1, 2)];
        % added elements
        D = cell(numel(ADD), 11);
        for q = 1:numel(ADD)
            i = find(strcmp(GP0.bus, ADD(q).name), 1);
            k = find(strcmp(GP0.branch, [ADD(q).name '-' ADD(q).to]), 1);
            if isempty(i) || isempty(k), continue; end
            pq = [GP0.Pload_MW(i) + GP0.Pgen_MW(i) + GP0.Pres_MW(i) + GP0.Pstor_MW(i), GP0.Qload_MVAr(i)];
            if ~ru, pq = pq/Sb; end
            D(q, :) = {ADD(q).name, TYL{strcmp(TY, ADD(q).type)}, ADD(q).to, GP0.kv(i), ...
                GP0.len_km(k), rnd(pq(1), 1 + 3*~ru), rnd(pq(2), 1 + 3*~ru), Vs{i}, ...
                ternary(act(i), 'yes', 'no'), rnd(lat(i), 4), rnd(lon(i), 4)};
        end
        tad.Data = D;
        [tad.ColumnName, tad.ColumnWidth] = headers({'Name', 'Type', 'Connected to', 'kV', 'Line [km]', ...
            ['P' up], ['Q' uq], ['V' vu], 'In model', 'Lat', 'Lon'}, ...
            [75, 170, 85, 40, 55, 60, 60, 60, 55, 70, 70]);
        tad.ColumnEditable = [false(1, 4) true false(1, 4) true true];
        refreshDist(ru, rnd);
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
            nd = numel(LF.bus) - nnz(act);
            lstat.Text = sprintf('%d/%d stations%s | swing %s %s | losses %s | %s', nnz(act), nb, ...
                ternary(nd > 0, sprintf(' + %d distribution buses', nd), ''), ...
                info.slack, sw, lo, ternary(info.converged, 'converged', 'NOT converged'));
        end
    end
    function build()
        if ~any(sel), say('Select at least one station.'); return; end
        busy(true); c = onCleanup(@() busy(false));
        say(sprintf('Building %s with %d selected stations, distribution below %d ...', ...
            ename.Value, nnz(sel), numel(distOn())));
        meas = {'HAD400','TLV','JERUSALEM','HAIFA','BEERSHEVA','ASHALIM','EILAT'};
        if cmeas.Value, meas = 'all'; end
        [~, nmsd] = withDist();                  % LV buses of the distribution: always measured
        lvb = nmsd(~cellfun(@isempty, regexp(nmsd, '_LV\d+$', 'once')));
        if iscell(meas), meas = [meas(:); lvb(:)]'; end
        u = 'pu'; if strcmp(units, 'real'), u = 'kV'; end
        try
            saveSettings();
            evalin('base', 'IsraelGrid_params;');       % GP of the builder = saved settings
            [~, nms] = withDist();
            build_ee_grid_model('name', ename.Value, 'buses', nms, 'units', u, ...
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
            lvplot(false);
        catch err
            say(['Run failed: ' err.message]);
        end
    end
    function results()
        try
            out = evalin('base', 'out');
            evalin('base', 'IsraelGrid_params;');       % full GP incl. distribution
            u = 'pu'; if strcmp(units, 'real'), u = 'kV'; end
            plot_ee_map(out, 'units', u);
        catch err
            say(['No results to show: ' err.message]);
        end
    end
    function lvplot(verbose)
        % LV voltages along the last simulation (only if the results have them)
        try
            out = evalin('base', 'out');
            if ~verbose && ~any(~cellfun(@isempty, regexp(out.who, '^V_.*_LV\d+$', 'once'))), return; end
            try                                  % GP of the simulated model (its load flow)
                mn = out.SimulationMetadata.ModelInfo.ModelName;
                if bdIsLoaded(mn), evalin('base', get_param(mn, 'InitFcn')); end
            catch
            end
            u = 'pu'; if strcmp(units, 'real'), u = 'kV'; end
            plot_lv_voltages(out, 'units', u);
        catch err
            if verbose, say(['LV voltages: ' err.message]); end
        end
    end
    function say(s)
        logbox.Value = [{sprintf('%s  %s', datestr(now, 'HH:MM:SS'), s)}; logbox.Value(:)];
        drawnow limitrate;
    end
    function closeOthers()
        % every figure (plots, result maps, scopes) except this GUI
        f = findall(groot, 'Type', 'figure');
        f = f(f ~= fig);
        n = numel(f);
        for h = f(:)'
            try, delete(h); catch, end
        end
        % Simulink model windows: hidden, not closed (models and their data stay loaded)
        m = 0;
        try
            bd = find_system('type', 'block_diagram', 'Open', 'on');
            for k = 1:numel(bd)
                if bdIsLibrary(bd{k}), continue; end
                set_param(bd{k}, 'Open', 'off'); m = m + 1;
            end
        catch
        end
        say(sprintf('Closed %d window(s), hid %d Simulink model window(s).', n, m));
        figure(fig);
    end
    function busy(b)
        if b, fig.Pointer = 'watch'; else, fig.Pointer = 'arrow'; end
        drawnow;
    end
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end

function h = place(h, r, c)
% put a component in row r, column(s) c of its grid layout
h.Layout.Row = r; h.Layout.Column = c;
end

function km = routeKm(la1, lo1, la2, lo2)
% line length: great-circle distance + 15 % (routing), at least 1 km
d = 6371*acos(min(1, sind(la1)*sind(la2) + cosd(la1)*cosd(la2)*cosd(lo1 - lo2)));
km = max(1, round(1.15*d*10)/10);
end

function [names, w] = headers(names, minw)
% column headers on two or more lines where needed ('Load P [MW]' -> 'Load P' / '[MW]',
% 'In service' -> 'In' / 'service') and column widths wide enough for every header line
names = regexprep(names, ' (\[|\()', '\n$1');            % units / remarks on their own line
names = regexprep(names, '^(\w+) (\w+)$', '$1\n$2');       % two words: one per line
names = strrep(names, '\n', newline);
w = cell(1, numel(names));
for k = 1:numel(names)
    L = strsplit(names{k}, newline);
    w{k} = max(minw(k), ceil(7.5*max(cellfun(@numel, L))) + 14);  % ~7.5 px per character
end
end
