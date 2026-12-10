function mdl = build_simscape_model(net, R, d, hour, varargin)
%BUILD_SIMSCAPE_MODEL  Generate a parameterised Simulink / Simscape Electrical grid model.
%
%   build_simscape_model                       % Israel 2025, summer day, 20:00 (OPF)
%   build_simscape_model('2030')               % scenario 2030, same hour
%   build_simscape_model(net)                  % peak demand, proportional dispatch
%   build_simscape_model(net, R, d, hour)      % any OPF hour
%   build_simscape_model(..., 'name', 'IsraelGrid', 'breakers', true, 'loadflow', true)
%
%   Builds a three-phase phasor model (50 Hz) with Simscape Electrical -
%   Specialized Power Systems blocks, placed by geographic coordinates:
%     AC lines          -> Three-Phase PI Section Line (+ Three-Phase Breaker)
%     400/161 kV trafos -> Three-Phase Transformer (Two Windings)
%     demand, capacitor banks -> Three-Phase Series RLC Load
%     thermal plants    -> Three-Phase Source, PV bus (swing at Hadera 400)
%     solar/wind/HVDC   -> Three-Phase Source, PQ bus   (RES_<bus>)
%     storage           -> Three-Phase Source, PQ bus   (STOR_<bus>)
%     bus voltages      -> Three-Phase V-I Measurement  (V_<bus>, in pu)
%
%   *** Changing parameters ***  All block values are expressions of the
%   struct GP stored in the MODEL WORKSPACE (see GRID_PARAMS), e.g. the
%   Tel Aviv load is  GP.Pload_MW(20)*1e6.  Change parameters with
%     grid_model_set(mdl, 'Pload_MW', 'TLV', 2200)       % demand
%     grid_model_set(mdl, 'Pstor_MW', 'TLV', 500)        % storage output
%     grid_model_set(mdl, 'trip_s', 'TZF400-RHV400', 0.3) % trip a line
%   or edit GP in Model Explorer (Ctrl+H > model workspace), then run the
%   load flow (powergui > Load Flow) and simulate.
%
%   Requires Simulink + Simscape Electrical (Specialized Power Systems).
o = struct('name', 'IsraelGrid', 'loadflow', true, 'save', true, 'measure', true, ...
           'breakers', true, 'open', true);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
if ~exist('israel_grid', 'file')
    run(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'setup_powergrid.m'));
end
if nargin < 1 || isempty(net), net = '2025'; end
if nargin < 2, R = []; end
if ischar(net)                                   % scenario name -> OPF snapshot
    net = israel_grid(net);
    if nargin < 2
        try
            fprintf('Running OPF (summer day) for the dispatch snapshot...\n');
            R = run_opf(net, 'seasons', {'summer'});
        catch err
            warning('build_simscape_model:opf', ...
                'OPF failed (%s) - using a proportional peak dispatch instead.', err.message);
            R = [];
        end
    end
end
if ~isempty(R)
    if nargin < 3 || isempty(d), d = 1; end
    if nargin < 4 || isempty(hour), hour = 20; end
    GP = grid_params(net, R, d, hour);
else
    GP = grid_params(net);
end

% ------------------------------------------------------------- new model
mdl = o.name;
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl);
if o.open, open_system(mdl); end
set_param(mdl, 'StopTime', num2str(GP.stop_s));
mws = get_param(mdl, 'ModelWorkspace');
assignin(mws, 'GP', GP);
fail = {};
pg = add_block(find_lib_block('powergui'), [mdl '/powergui'], 'Position', [20 20 100 60]);
fail = try_set(pg, fail, 'SimulationMode', 'Phasor');
fail = try_set(pg, fail, 'frequency', num2str(GP.f0));
try
    a = Simulink.Annotation(mdl, sprintf(['%s - %s\nParameters: struct GP in the model ' ...
        'workspace (grid_model_set / Model Explorer). Approximate educational model.'], ...
        net.name, GP.case));
    a.Position = [150 20 700 60];
catch
end

K = 1600;                                            % px per degree
pos = @(i) [(net.bus(i).lon - 34.2)*K, (33.4 - net.bus(i).lat)*K];
nb = numel(net.bus);
anchor = cell(nb,1);                                 % 3 port handles per bus

lib.line  = find_lib_block('Three-Phase PI Section Line');
lib.trafo = find_lib_block('Three-Phase Transformer (Two Windings)');
lib.load  = find_lib_block('Three-Phase Series RLC Load');
lib.src   = find_lib_block('Three-Phase Source');
lib.meas  = find_lib_block('Three-Phase V-I Measurement');
if o.breakers, lib.brk = find_lib_block('Three-Phase Breaker'); end

% ------------------------------------------------------- bus measurements
for i = 1:nb
    if ~o.measure, break; end
    p = pos(i);
    h = add_block(lib.meas, sprintf('%s/V_%s', mdl, net.bus(i).name), ...
                  'Position', [p(1)-15 p(2)-25 p(1)+15 p(2)+25]);
    fail = try_set(h, fail, 'VoltageMeasurement', 'phase-to-ground');
    fail = try_set(h, fail, 'CurrentMeasurement', 'no');
    fail = try_set(h, fail, 'SetLabelV', 'on');
    fail = try_set(h, fail, 'LabelV', ['V_' net.bus(i).name]);
    fail = try_set(h, fail, 'Vpu', 'on');
    fail = try_set(h, fail, 'VpuBase', sprintf('GP.kv(%d)*1e3', i));
    ph = get_param(h, 'PortHandles');
    anchor{i} = ph.LConn(1:3);
end

% ------------------------------------------------------------- branches
f = bus_idx(net, {net.branch.from}); t = bus_idx(net, {net.branch.to});
for k = 1:numel(net.branch)
    b = net.branch(k);
    if ~b.inservice, continue; end
    p = (pos(f(k)) + pos(t(k)))/2;
    nm = sprintf('%s/%s', mdl, safe(b.name));
    ks = num2str(k);
    if strcmp(b.kind, 'trafo')
        h = add_block(lib.trafo, nm, 'Position', [p(1)-20 p(2)-20 p(1)+20 p(2)+20]);
        fail = try_set(h, fail, 'NominalPower', ['[GP.Sn_MVA(' ks ')*1e6 GP.f0]']);
        fail = try_set(h, fail, 'Winding1Connection', 'Yg');
        fail = try_set(h, fail, 'Winding2Connection', 'Yg');
        fail = try_set(h, fail, 'Winding1', sprintf('[GP.kv(%d)*1e3 GP.R_pu(%s)/2 GP.X_pu(%s)/2]', f(k), ks, ks));
        fail = try_set(h, fail, 'Winding2', sprintf('[GP.kv(%d)*1e3 GP.R_pu(%s)/2 GP.X_pu(%s)/2]', t(k), ks, ks));
        [anchor, fail] = connect(mdl, h, 'L', anchor, f(k), fail);
    else
        h = add_block(lib.line, nm, 'Position', [p(1)-20 p(2)-12 p(1)+20 p(2)+12]);
        fail = try_set(h, fail, 'Frequency', 'GP.f0');
        fail = try_set(h, fail, 'Resistances', ['[1 3]*GP.R_ohm_km(' ks ')']);
        fail = try_set(h, fail, 'Inductances', ['[1 3]*GP.L_H_km(' ks ')']);
        fail = try_set(h, fail, 'Capacitances', ['[1 0.6]*GP.C_F_km(' ks ')']);
        fail = try_set(h, fail, 'Length', ['GP.len_km(' ks ')']);
        if o.breakers   % breaker at the sending end: bus -> breaker -> line
            hb = add_block(lib.brk, [nm '_CB'], 'Position', [p(1)-70 p(2)-12 p(1)-45 p(2)+12]);
            fail = try_set(hb, fail, 'InitialState', 'closed');
            fail = try_set(hb, fail, 'SwitchA', 'on');
            fail = try_set(hb, fail, 'SwitchB', 'on');
            fail = try_set(hb, fail, 'SwitchC', 'on');
            fail = try_set(hb, fail, 'External', 'off');
            fail = try_set(hb, fail, 'SwitchTimes', ['[GP.trip_s(' ks ')]']);
            [anchor, fail] = connect(mdl, hb, 'L', anchor, f(k), fail);
            pb = get_param(hb, 'PortHandles'); pl = get_param(h, 'PortHandles');
            fail = wire(mdl, pb.RConn, pl.LConn, fail, b.name);
        else
            [anchor, fail] = connect(mdl, h, 'L', anchor, f(k), fail);
        end
    end
    [anchor, fail] = connect(mdl, h, 'R', anchor, t(k), fail);
end

% ------------------------------------------------------ loads & sources
gen = net.gen([net.gen.inservice]);
isres = ismember({gen.fuel}, {'solar','wind'});
thermal_bus = unique(bus_idx(net, {gen(~isres).bus}));
res_bus = unique([bus_idx(net, {gen(isres).bus}) find(GP.Pres_MW' ~= 0)]);
st = net.stor([net.stor.inservice]);
stor_bus = []; if ~isempty(st), stor_bus = unique(bus_idx(net, {st.bus})); end
sl = bus_idx(net, net.slack);
for i = 1:nb
    p = pos(i); nm = safe(net.bus(i).name); is = num2str(i);
    % demand + capacitor bank (+ charging storage / negative injections)
    if GP.Pload_MW(i) > 0 || GP.shunt_MVAr(i) > 0 || any(i == [res_bus stor_bus])
        h = add_block(lib.load, sprintf('%s/Load_%s', mdl, nm), ...
                      'Position', [p(1)+30 p(2)+30 p(1)+60 p(2)+60]);
        fail = try_set(h, fail, 'Configuration', 'Y (grounded)');
        fail = try_set(h, fail, 'NominalVoltage', ['GP.kv(' is ')*1e3']);
        fail = try_set(h, fail, 'NominalFrequency', 'GP.f0');
        fail = try_set(h, fail, 'ActivePower', sprintf(['max(GP.Pload_MW(%s)+max(-GP.Pres_MW(%s),0)' ...
            '+max(-GP.Pstor_MW(%s),0),0.1)*1e6'], is, is, is));
        fail = try_set(h, fail, 'InductivePower', ['max(GP.Qload_MVAr(' is '),0.1)*1e6']);
        fail = try_set(h, fail, 'CapacitivePower', ['GP.shunt_MVAr(' is ')*1e6']);
        fail = try_set(h, fail, 'LoadType', 'constant PQ');
        [anchor, fail] = connect(mdl, h, 'L', anchor, i, fail);
    end
    if any(i == thermal_bus) || i == sl
        h = add_source(mdl, lib.src, sprintf('%s/Gen_%s', mdl, nm), [p(1)-70 p(2)+30], is);
        typ = 'PV'; if i == sl, typ = 'swing'; end
        fail = try_set(h, fail, 'BusType', typ);
        fail = try_set(h, fail, 'Pref', ['GP.Pgen_MW(' is ')*1e6']);
        fail = try_set(h, fail, 'Voltage', ['GP.Vset_pu(' is ')*GP.kv(' is ')*1e3']);
        fail = try_set(h, fail, 'Qmin', ['-0.5*max(GP.Pgen_MW(' is '),200)*1e6']);
        fail = try_set(h, fail, 'Qmax', ['0.6*max(GP.Pgen_MW(' is '),200)*1e6']);
        [anchor, fail] = connect(mdl, h, 'R', anchor, i, fail);
    end
    if any(i == res_bus)
        h = add_source(mdl, lib.src, sprintf('%s/RES_%s', mdl, nm), [p(1)-70 p(2)-70], is);
        fail = try_set(h, fail, 'BusType', 'PQ');
        fail = try_set(h, fail, 'Pref', ['max(GP.Pres_MW(' is '),0)*1e6']);
        fail = try_set(h, fail, 'Qref', '0');
        [anchor, fail] = connect(mdl, h, 'R', anchor, i, fail);
    end
    if any(i == stor_bus)
        h = add_source(mdl, lib.src, sprintf('%s/STOR_%s', mdl, nm), [p(1)+30 p(2)-70], is);
        fail = try_set(h, fail, 'BusType', 'PQ');
        fail = try_set(h, fail, 'Pref', ['max(GP.Pstor_MW(' is '),0)*1e6']);
        fail = try_set(h, fail, 'Qref', '0');
        [anchor, fail] = connect(mdl, h, 'R', anchor, i, fail);
    end
end

% ----------------------------------------------------------- finish up
if ~isempty(fail)
    warning('build_simscape_model:params', ['Some block parameters / connections could not ' ...
        'be set (names differ in this release?):\n  %s'], strjoin(unique(fail), '\n  '));
end
assignin('base', 'GP', GP);   % a copy for reference; the model uses its own workspace
if o.save
    out = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');
    if ~exist(out, 'dir'), mkdir(out); end
    save_system(mdl, fullfile(out, [mdl '.slx']));
    fprintf('Model saved to %s\n', fullfile(out, [mdl '.slx']));
end
if o.loadflow
    try
        LF = power_loadflow('-v2', mdl, 'solve');
        fprintf('Simscape load flow solved (%d buses).\n', numel(LF.bus));
        assignin('base', 'LF', LF);
    catch err
        warning('build_simscape_model:loadflow', ...
            'Load flow not run automatically (%s). Open powergui > Load Flow.', err.message);
    end
end
fprintf(['Change parameters with grid_model_set(''%s'', field, name, value) ' ...
         'or in Model Explorer (model workspace, GP).\n'], mdl);
end

% =====================================================================
function h = add_source(mdl, lib, nm, p, is)
h = add_block(lib, nm, 'Position', [p(1) p(2) p(1)+30 p(2)+40]);
try_set(h, {}, 'InternalConnection', 'Yg');
try_set(h, {}, 'Frequency', 'GP.f0');
try_set(h, {}, 'BaseVoltage', ['GP.kv(' is ')*1e3']);
try_set(h, {}, 'SpecifyImpedance', 'on');
try_set(h, {}, 'ShortCircuitLevel', '5000e6');
try_set(h, {}, 'XRratio', '10');
end

function [anchor, fail] = connect(mdl, h, side, anchor, i, fail)
ph = get_param(h, 'PortHandles');
pp = ph.([side 'Conn']);
if numel(pp) < 3, pp = [ph.LConn ph.RConn]; end    % single-sided blocks
pp = pp(1:3);
if isempty(anchor{i}), anchor{i} = pp; return; end
fail = wire(mdl, pp, anchor{i}, fail, get_param(h, 'Name'));
end

function fail = wire(mdl, a, b, fail, what)
for k = 1:3
    try
        add_line(mdl, a(k), b(k), 'autorouting', 'on');
    catch err
        fail{end+1} = sprintf('connect %s: %s', what, err.message); %#ok<AGROW>
    end
end
end

function fail = try_set(h, fail, prm, val)
try
    set_param(h, prm, val);
catch
    fail{end+1} = sprintf('%s.%s', get_param(h, 'MaskType'), prm);
end
end

function s = safe(s)
s = regexprep(s, '[^A-Za-z0-9_\-]', '_');
end
