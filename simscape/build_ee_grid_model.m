function mdl = build_ee_grid_model(varargin)
%BUILD_EE_GRID_MODEL  Simscape Electrical (ee_lib) model of the Israel grid - R2025b/R2026a+.
%
%   build_ee_grid_model                       % operating point of models/IsraelGrid_params.m
%   build_ee_grid_model(net, R, d, hour)      % first re-export the parameters for an OPF hour
%   build_ee_grid_model(..., 'name', 'IsraelGridSimscape', 'breakers', 'trip', ...
%                       'formulation', 'freqtime', ...
%                       'measure', {'TLV','JERUSALEM','EILAT'})
%
%   Specialized Power Systems (powerlib) was removed in R2026a; this builds
%   the same network from current Simscape Electrical blocks:
%     lines          Transmission Line (Three-Phase), positive/zero-sequence data
%     breakers       Circuit Breaker (Three-Phase), opened by a Step at GP.trip_s
%     transformers   Two-Winding Transformer (Three-Phase), Yg-Yg
%     loads          Wye-Connected Load (parallel RLC: demand + capacitor bank)
%     generation     Voltage Source (Three-Phase) behind short-circuit impedance,
%                    EMF/angle from the AC load flow (gp_powerflow)
%     measurements   Phase Voltage Sensor (Three-Phase) at selected buses -> scope
%     solver         Solver Configuration, "Frequency and time" (phasor-speed)
%                    equations, starting from steady state
%
%   PARAMETERS: every block value is an expression of the struct GP, created
%   by models/IsraelGrid_params.m (bus and branch tables).  The model runs
%   that script in its InitFcn: edit the tables -> press Run.
%
%   The builder sets each parameter by its dialog label and connects ports by
%   their labels, so it adapts to small naming differences between releases.
%   Anything it could not set is listed at the end and written to
%   results/ee_build_report.txt.  If that happens, run EE_PROBE and send the
%   file results/ee_probe.txt.
%   'breakers'    'trip' (default) - only on lines whose GP.trip_s < 1e5
%                 '400'  - on every 400 kV line,  'all' - on every line,  'none'
%                 Each breaker adds a switch, a converter and a Step block, and
%                 makes the equation system larger: change GP.trip_s of a line
%                 and rebuild, or build with 'all' to trip lines freely.
%   'formulation' 'freqtime' (default, phasor-speed) or 'time' (instantaneous)
%   'steadystate' false (default) - start from zero and let the start-up transient
%                 die out (tens of ms); true - Simscape first solves the steady
%                 state (DoDC), which failed to converge on larger networks in R2026a
%   'map'         true (default when the model is opened) - map of Israel behind the
%                 blocks (EE_MAP_BACKGROUND); 'basemap' chooses it ('streets-light',
%                 'topographic', 'satellite', 'landcover' = offline, ...)
%   'fade'        0..1, how much of the map colour is kept (default 0.45 = light map)
%   'blockscale'  block size factor (default 2), blocks get a black frame,
%                 coloured fill by type and bold names
%   'measure'     bus names with a voltage sensor, or 'all'
%   'buses'       substations that take part (cell of names); the others are left
%                 out and the load flow is re-solved for the reduced network
%                 (GP_SUBSET, also run by the model's InitFcn).  Used by GRID_GUI.
%   'units'       'pu' (default) - scopes show voltage in pu of rated phase peak;
%                 'kV' - scopes show the instantaneous phase voltage in kV
%   'nbus'        N - build only the first N buses reached from the swing bus
%                 (breadth-first, so the part is connected) and the branches
%                 between them; for size/memory tests (run_ee_grid 'ladder')
t_build = tic;
o = struct('name', 'IsraelGridSimscape', 'breakers', 'trip', 'save', true, 'open', true, ...
           'formulation', 'freqtime', 'nbus', inf, 'steadystate', false, ...
           'map', [], 'basemap', 'streets-light', 'fade', 0.45, 'blockscale', 2, ...
           'buses', {{}}, 'units', 'pu', ...
           'measure', {{'HAD400','TLV','JERUSALEM','HAIFA','BEERSHEVA','ASHALIM','EILAT'}});
args = varargin;
if ~isempty(args) && isstruct(args{1})            % build_ee_grid_model(net, R, d, hour, ...)
    net = args{1}; R = args{2}; d = args{3}; hour = args{4}; args = args(5:end);
    export_grid_mdl(net, R, d, hour);              % rewrites models/IsraelGrid_params.m
end
for k = 1:2:numel(args), o.(args{k}) = args{k+1}; end
if ~exist('IsraelGrid_params', 'file')
    run(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'setup_powergrid.m'));
end
evalin('base', 'IsraelGrid_params;');
GP = evalin('base', 'GP');
initcmd = 'IsraelGrid_params';
if ~isempty(o.buses)                         % chosen substations only
    GP = gp_subset(GP, o.buses);
    assignin('base', 'GP', GP);
    initcmd = sprintf('IsraelGrid_params; GP = gp_subset(GP, {%s}, true);', ...
        strjoin(strcat('''', GP.bus(:)', ''''), ','));
end
nb = numel(GP.bus); nl = numel(GP.branch);
if ischar(o.measure) && strcmpi(o.measure, 'all'), o.measure = GP.bus; end
if isempty(o.map), o.map = o.open; end
S = o.blockscale;                            % block size / spacing factor (map view)
keep = true(nb, 1);                          % 'nbus': connected subset around the swing bus
if isfinite(o.nbus) && o.nbus < nb
    s0 = find(strcmp(GP.bus, GP.slack), 1); if isempty(s0), s0 = 1; end
    order = s0; q = s0;
    while ~isempty(q) && numel(order) < o.nbus
        b = q(1); q(1) = [];
        on = find(GP.in_service(:) & (GP.from(:) == b | GP.to(:) == b));
        nbr = setdiff([GP.from(on); GP.to(on)], order, 'stable');
        nbr = nbr(:);
        order = [order; nbr]; q = [q; nbr]; %#ok<AGROW>
    end
    order = order(1:min(end, o.nbus));
    keep = false(nb, 1); keep(order) = true;
    fprintf('Partial model: %d of %d buses (%s)\n', nnz(keep), nb, strjoin(GP.bus(keep)', ', '));
end
report = {};
n_brk = 0;

L.src   = 'ee_lib/Sources/Voltage Source (Three-Phase)';
L.line  = 'ee_lib/Passive/Lines/Transmission Line (Three-Phase)';
L.brk   = 'ee_lib/Switches & Breakers/Circuit Breaker (Three-Phase)';
L.trafo = 'ee_lib/Passive/Transformers/Two-Winding Transformer (Three-Phase)';
L.load  = 'ee_lib/Passive/RLC Assemblies/Wye-Connected Load';
L.vsens = 'ee_lib/Sensors & Transducers/Phase Voltage Sensor (Three-Phase)';
L.gndn  = 'ee_lib/Connectors & References/Grounded Neutral (Three-Phase)';
L.ref   = 'ee_lib/Connectors & References/Electrical Reference';
L.solv  = 'nesl_utility/Solver Configuration';
L.s2ps  = 'nesl_utility/Simulink-PS Converter';
L.ps2s  = 'nesl_utility/PS-Simulink Converter';
load_system('ee_lib'); load_system('nesl_utility');

mdl = o.name;
if bdIsLoaded(mdl), close_system(mdl, 0); end
slx = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'models', [mdl '.slx']);
if o.save && exist(slx, 'file'), delete(slx); end   % rebuilt below; avoids the "shadowing" warning
new_system(mdl);
if o.open, open_system(mdl); end
set_param(mdl, 'Solver', 'ode23t', 'StopTime', num2str(GP.stop_s), 'MaxStep', '1e-3', ...
    'PreLoadFcn', ['try, ' initcmd '; catch e, warning(e.message); end'], ...
    'InitFcn', initcmd);
if o.map                                     % map first: blocks are drawn on top of it
    try
        ee_map_background(mdl, 'basemap', o.basemap, 'fade', o.fade);
    catch err
        fprintf(2, 'Map background skipped: %s\n', err.message);
    end
end

lat = zeros(nb,1); lon = zeros(nb,1);
netb = israel_grid_coords();
for i = 1:nb
    j = find(strcmp(netb.name, GP.bus{i}), 1);
    if isempty(j), lat(i) = 31.5; lon(i) = 34.9; else, lat(i) = netb.lat(j); lon(i) = netb.lon(j); end
end
pos = @(i) round(ee_map_xy(lat(i), lon(i)));   % Web Mercator, matches the map image
anchor = cell(nb,1);                         % {block handle, port label} of each bus node
    function [h] = add(lib, nm, p, w, hgt)
        w = w*S; hgt = hgt*S;
        h = add_block(lib, [mdl '/' nm], 'Position', round([p(1) p(2) p(1)+w p(2)+hgt]));
        style(h, lib);
    end
    function g = vgain(is)                   % sensor [V] -> scope units
        if strcmpi(o.units, 'kV'), g = '1e-3';
        else, g = ['1/(GP.kv(' is ')*1e3*sqrt(2/3))']; end
    end
    function style(h, lib)                   % visible on top of the map
        col = 'white';
        if contains(lib, 'Voltage Source'), col = 'green';
        elseif contains(lib, 'Load'), col = 'orange';
        elseif contains(lib, 'Transformer'), col = 'yellow';
        elseif contains(lib, 'Transmission Line'), col = 'lightBlue';
        elseif contains(lib, 'Breaker'), col = 'magenta';
        elseif contains(lib, 'Sensor'), col = 'cyan';
        end
        try
            set_param(h, 'ForegroundColor', 'black', 'BackgroundColor', col, ...
                'FontSize', round(10*S^0.5), 'FontWeight', 'bold', 'DropShadow', 'on');
        catch
        end
    end
    function setp(h, prompt, val, unit)
        if nargin < 4, unit = ''; end
        [okk, m] = ee_set(h, prompt, val, unit);
        if ~okk, report{end+1} = m; end
    end
    function conn(h1, p1, h2, p2)
        [okk, m] = ee_connect(h1, p1, h2, p2);
        if ~okk, report{end+1} = m; end
    end
    function attach(i, h, p)                 % connect a three-phase port to bus i
        if isempty(anchor{i}), anchor{i} = {h, p}; else, conn(h, p, anchor{i}{1}, anchor{i}{2}); end
    end
    function ground(h, p, where)
        g = add(L.ref, sprintf('GND_%d', gcount()), where, 20, 20);
        conn(h, p, g, 'V');
        if ~solver_linked                    % the Solver Configuration must sit on
            set_param(hs, 'Position', round(where([1 2 1 2]) + S*[-90 -10 -30 30]));
            conn(hs, 'port', g, 'V');        % the grid's own physical network
            solver_linked = true;
        end
    end

% ---------------------------------------------------------------- solver
hs = add(L.solv, 'Solver Configuration', [20 20], 60, 40);
try
    onoff = {'off', 'on'};
    if strcmpi(o.formulation, 'time'), ef = 'NE_TIME_EF'; else, ef = 'NE_FREQUENCY_TIME_EF'; end
    set_param(hs, 'EquationFormulation', ef, 'DoDC', onoff{1 + logical(o.steadystate)});
catch err
    report{end+1} = ['Solver Configuration: ' err.message];
end
solver_linked = false;                       % joined to the first grid ground below

% ----------------------------------------------------------------- buses
for i = 1:nb
    if ~keep(i), continue; end
    p = pos(i); is = num2str(i); nm = GP.bus{i};
    if GP.Pload_MW(i) > 0 || GP.shunt_MVAr(i) > 0 || GP.has_src(i)
        h = add(L.load, ['Load_' nm], p + S*[30 30], 40, 40);
        setp(h, 'Parameterization', {'rated|power', 'component'});
        setp(h, 'Component structure', {'parallel.*rlc|rlc.*parallel', 'series'});
        setp(h, 'Rated voltage', ['GP.V_pu(' is ')*GP.kv(' is ')*1e3'], 'V');
        setp(h, 'Rated electrical frequency|Rated frequency', 'GP.f0', 'Hz');
        setp(h, '^Real power|Active power', ['GP.Pload_eff_MW(' is ')*1e6'], 'W');
        setp(h, 'Inductive reactive power', ['max(GP.Qload_MVAr(' is '),0.01)*1e6']);
        setp(h, 'Capacitive reactive power', ['-max(GP.shunt_MVAr(' is ')*GP.V_pu(' is ')^2,1e-3)*1e6']);
        attach(i, h, '~');
        ground(h, 'n', p + S*[80 40]);
    end
    if GP.has_src(i)
        h = add(L.src, ['Src_' nm], p + S*[-90 30], 40, 50);
        setp(h, 'Rated voltage', ['GP.Esrc_pu(' is ')*GP.kv(' is ')*1e3'], 'V');
        setp(h, 'Phase shift', ['GP.Esrc_deg(' is ')'], 'deg');
        setp(h, '^Frequency', 'GP.f0', 'Hz');
        % 'Source impedance' is left at its default, 'X/R Ratio' (in R2026a the
        % drop-down exposes only the codes 0..4, not their labels).
        setp(h, 'Short-circuit', ['GP.Ssc_MVA(' is ')*1e6'], 'V*A');
        setp(h, 'X/R', ['GP.XR(' is ')']);
        attach(i, h, '~');
        ground(h, 'n', p + S*[-90 90]);
    end
    if any(strcmp(o.measure, nm))
        h = add(L.vsens, ['Vsens_' nm], p + S*[40 -80], 40, 40);
        attach(i, h, '~1');
        g = add(L.gndn, ['VsensGnd_' nm], p + S*[100 -80], 20, 20);
        conn(h, '~2', g, '~');
        c = add(L.ps2s, ['V_' nm], p + S*[40 -130], 30, 20);
        conn(h, 'V', c, 'input');
        k = add_block('simulink/Math Operations/Gain', [mdl '/Vpu_' nm], ...
            'Position', round(p([1 2 1 2]) + S*[90 -130 130 -110]), ...
            'Gain', vgain(is));
        add_line(mdl, ['V_' nm '/1'], ['Vpu_' nm '/1']);
        add_block('simulink/Sinks/Scope', [mdl '/Scope_' nm], ...
            'Position', round(p([1 2 1 2]) + S*[150 -135 180 -105]));
        add_line(mdl, ['Vpu_' nm '/1'], ['Scope_' nm '/1']);
        add_block('simulink/Sinks/To Workspace', [mdl '/ToWs_' nm], ...
            'Position', round(p([1 2 1 2]) + S*[150 -95 220 -75]), ...
            'VariableName', ['V_' nm], 'SaveFormat', 'Structure With Time');
        add_line(mdl, ['Vpu_' nm '/1'], ['ToWs_' nm '/1']);
        set_param(k, 'BackgroundColor', 'cyan');
    end
end

% -------------------------------------------------------------- branches
for k = 1:nl
    f = GP.from(k); t = GP.to(k); ks = num2str(k);
    if ~GP.in_service(k) || ~keep(f) || ~keep(t), continue; end
    p = (pos(f) + pos(t))/2; bn = regexprep(GP.branch{k}, '[^A-Za-z0-9_\-]', '_');
    if GP.is_trafo(k)
        h = add(L.trafo, bn, p, 50, 50);
        setp(h, 'Rated apparent power', ['GP.Sn_MVA(' ks ')*1e6'], 'V*A');
        setp(h, 'Rated electrical frequency', 'GP.f0', 'Hz');
        setp(h, 'Winding 1 connection', {'grounded|\.Yg$', ''});
        setp(h, 'Winding 2 connection', {'grounded|\.Yg$', ''});
        setp(h, 'Primary rated voltage', sprintf('GP.kv(%d)*1e3', f), 'V');
        setp(h, 'Secondary rated voltage', sprintf('GP.kv(%d)*1e3', t), 'V');
        setp(h, 'Primary winding resistance', ['GP.R_pu(' ks ')/2']);
        setp(h, 'Secondary winding resistance', ['GP.R_pu(' ks ')/2']);
        setp(h, '^Leakage reactance', {'include', 'exclude'});
        setp(h, 'Primary leakage', ['GP.X_pu(' ks ')/2']);
        setp(h, 'Secondary leakage', ['GP.X_pu(' ks ')/2']);
        % Magnetizing branch: both default to Exclude in R2026a, which leaves the
        % core's magnetic circuit without a path - with two or more transformers
        % Simscape then cannot solve for the core flux/MMF.  500 pu each.
        setp(h, '^Magnetizing reactance', {'include', 'exclude'});
        setp(h, '^Magnetic saturation', {'none|exclude', 'table|include'});
        setp(h, 'Shunt magnetizing reactance', 500);
        setp(h, '^Magnetizing resistance', {'include', 'exclude'});
        setp(h, 'Shunt magnetizing resistance', 500);
        attach(f, h, '~1');
        attach(t, h, '~2');
    else
        h = add(L.line, bn, p, 50, 30);
        setp(h, '^Parameterization', {'sequence|SeqParam', ''});
        setp(h, 'Line length', ['GP.len_km(' ks ')'], 'km');
        setp(h, 'Frequency used', 'GP.f0', 'Hz');
        setp(h, 'Positive-sequence resistance', ['GP.R_ohm_km(' ks ')'], 'Ohm/km');
        setp(h, 'Zero-sequence resistance', ['3*GP.R_ohm_km(' ks ')'], 'Ohm/km');
        setp(h, 'Positive-sequence inductance', ['GP.L_H_km(' ks ')'], 'H/km');
        setp(h, 'Zero-sequence inductance', ['3*GP.L_H_km(' ks ')'], 'H/km');
        setp(h, 'Positive-sequence capacitance', ['GP.C_F_km(' ks ')'], 'F/km');
        setp(h, 'Zero-sequence capacitance', ['0.6*GP.C_F_km(' ks ')'], 'F/km');
        setp(h, 'Number of segments', 1);
        gl = add(L.ref, ['GND_' bn], p + S*[10 45], 20, 20);
        conn(h, 'g1', gl, 'V'); conn(h, 'g2', gl, 'V');
        use_brk = strcmp(o.breakers, 'all') || ...
                  (strcmp(o.breakers, '400') && GP.kv(f) >= 300) || ...
                  (strcmp(o.breakers, 'trip') && GP.trip_s(k) < 1e5);
        n_brk = n_brk + use_brk;
        if use_brk
            b = add(L.brk, [bn '_CB'], p + S*[-80 0], 40, 30);
            setp(b, 'Breaker behavior', {'threshold|CrossingDisable', 'zero.*current|CrossingEnable'});
            setp(b, '^Threshold', 0.5);
            st = add_block('simulink/Sources/Step', [mdl '/' bn '_trip'], ...
                'Position', round(p([1 2 1 2]) + S*[-160 -45 -130 -25]), ...
                'Time', ['GP.trip_s(' ks ')'], 'Before', '0', 'After', '1', 'SampleTime', '0');
            cv = add(L.s2ps, [bn '_S2PS'], p + S*[-115 -45], 25, 20);
            try, set_param(cv, 'FilteringAndDerivatives', 'zero'); catch, end
            add_line(mdl, [get_param(st, 'Name') '/1'], [get_param(cv, 'Name') '/1']);
            conn(cv, 'output', b, 'vT');
            attach(f, b, '~1');
            conn(b, '~2', h, '~1');
        else
            attach(f, h, '~1');
        end
        attach(t, h, '~2');
    end
end

% ---------------------------------------------------------------- report
out = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');
if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'ee_build_report.txt'), 'w');
fprintf(fid, 'build_ee_grid_model %s, MATLAB %s\n', datestr(now), version);
fprintf(fid, '%s\n', report{:});
fclose(fid);
if isempty(report)
    fprintf('Model built without warnings.\n');
else
    fprintf(2, ['%d parameter(s)/connection(s) could not be set - see results/ee_build_report.txt.\n' ...
        'Please run  ee_probe  and send results/ee_probe.txt.\n'], numel(report));
    fprintf('  %s\n', report{1:min(10, end)});
end
try, set_param(mdl, 'ZoomFactor', 'FitSystem'); catch, end
if o.save
    f = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'models', [mdl '.slx']);
    save_system(mdl, f);
    fprintf('Saved %s\n', f);
end
nblk = numel(find_system(mdl, 'SearchDepth', 1, 'Type', 'Block'));
fprintf('Build time %.1f s: %d blocks, %d breakers, formulation %s, steady-state start %d.\n', ...
    toc(t_build), nblk, n_brk, o.formulation, logical(o.steadystate));
fprintf('Run it with  run_ee_grid  (timed)  or  sim(''%s'')  - parameters: models/IsraelGrid_params.m\n', mdl);
end

function n = gcount()
persistent c
if isempty(c), c = 0; end
c = c + 1; n = c;
end

function b = israel_grid_coords()
net = israel_grid('2025');
b.name = {net.bus.name}; b.lat = [net.bus.lat]; b.lon = [net.bus.lon];
end
