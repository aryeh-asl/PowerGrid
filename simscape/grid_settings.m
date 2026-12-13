function varargout = grid_settings(cmd, varargin)
%GRID_SETTINGS  User settings of the grid model, edited in GRID_GUI and kept between sessions.
%
%   S  = grid_settings('load')          % struct (empty fields if no file yet)
%        grid_settings('save', S)
%   GP = grid_settings('apply', GP)     % overwrite GP fields with the saved values
%        grid_settings('reset')         % delete the file -> back to the defaults
%   f  = grid_settings('file')          % models/grid_settings.json
%
%   Saved per substation (by name): include, Pload_MW, Qload_MVAr, shunt_MVAr,
%   Pgen_MW, Pres_MW, Pstor_MW, Vset_pu, has_src;  per branch: in_service, trip_s,
%   transformer taps (tap, tap_vset, tap_step, tap_range - see gp_tap_fields);
%   new elements added in the GUI (S.added: consumer / source / storage buses with
%   their connecting line, see gp_add_element), and the simulation options of the
%   GUI (stop time, units, model name, ...), and the distribution network below the
%   161 kV substations (S.dist, see gp_distribution; applied last).
%   models/IsraelGrid_params.m calls 'apply' before the load flow, so the
%   Simscape model uses the same values on every run.  Without the file
%   nothing changes.
f = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'models', 'grid_settings.json');
switch lower(cmd)
    case 'file'
        varargout{1} = f;
    case 'load'
        varargout{1} = load_s(f);
    case 'save'
        S = varargin{1};
        S.saved = datestr(now, 'yyyy-mm-dd HH:MM:SS');
        txt = jsonencode(S);
        try, txt = jsonencode(S, 'PrettyPrint', true); catch, end
        fid = fopen(f, 'w');
        if fid < 0, error('grid_settings: cannot write %s', f); end
        fwrite(fid, txt, 'char'); fclose(fid);
    case 'apply'
        varargout{1} = apply_s(varargin{1}, load_s(f));
    case 'reset'
        if exist(f, 'file'), delete(f); end
    otherwise
        error('grid_settings: unknown command %s', cmd);
end
end

% ---------------------------------------------------------------------------
function S = load_s(f)
S = struct('bus', [], 'branch', [], 'sim', [], 'added', [], 'dist', []);
if ~exist(f, 'file'), return; end
try
    J = jsondecode(fileread(f));
catch err
    warning('grid_settings: %s unreadable (%s) - ignored.', f, err.message); return
end
for k = {'bus', 'branch', 'sim', 'saved', 'added', 'dist'}
    if isfield(J, k{1}), S.(k{1}) = J.(k{1}); end
end
for k = {'bus', 'branch'}                    % names always a cell column
    if isstruct(S.(k{1})) && isfield(S.(k{1}), 'name')
        S.(k{1}).name = cellstr(S.(k{1}).name);
        S.(k{1}).name = S.(k{1}).name(:);
    end
end
end

function GP = apply_s(GP, S)
if isfield(S, 'added') && (isstruct(S.added) || iscell(S.added))   % new buses + lines, in the order added
    A = S.added;
    if iscell(A), A = [A{:}]; end
    for k = 1:numel(A)
        try
            GP = gp_add_element(GP, A(k));
        catch err
            warning('grid_settings: element not added - %s', err.message);
        end
    end
end
if isstruct(S.bus) && isfield(S.bus, 'name')
    [tf, i] = ismember(S.bus.name, GP.bus);
    for fld = {'Pload_MW', 'Qload_MVAr', 'shunt_MVAr', 'Pgen_MW', 'Pres_MW', 'Pstor_MW', 'Vset_pu'}
        if isfield(S.bus, fld{1}) && numel(S.bus.(fld{1})) == numel(tf)
            v = S.bus.(fld{1})(:);
            GP.(fld{1})(i(tf)) = v(tf);
        end
    end
    if isfield(S.bus, 'has_src') && numel(S.bus.has_src) == numel(tf)
        v = logical(S.bus.has_src(:)); GP.has_src(i(tf)) = v(tf);
    end
end
if isstruct(S.branch) && isfield(S.branch, 'name')
    [tf, i] = ismember(S.branch.name, GP.branch);
    if isfield(S.branch, 'in_service') && numel(S.branch.in_service) == numel(tf)
        v = logical(S.branch.in_service(:)); GP.in_service(i(tf)) = v(tf);
    end
    if isfield(S.branch, 'trip_s') && numel(S.branch.trip_s) == numel(tf)
        v = S.branch.trip_s(:); GP.trip_s(i(tf)) = v(tf);
    end
    if any(isfield(S.branch, {'tap', 'tap_vset', 'tap_step', 'tap_range'}))
        GP = gp_tap_fields(GP);                  % transformer taps (NaN target = fixed tap)
        for fld = {'tap', 'tap_vset', 'tap_step', 'tap_range'}
            if isfield(S.branch, fld{1}) && numel(S.branch.(fld{1})) == numel(tf)
                v = double(S.branch.(fld{1})(:)); GP.(fld{1})(i(tf)) = v(tf);
            end
        end
        GP = gp_tap_fields(GP);
    end
end
if isstruct(S.sim) && isfield(S.sim, 'stop_s') && isscalar(S.sim.stop_s)
    GP.stop_s = S.sim.stop_s;
end
% distribution network last: it moves the (edited) station demand down to MV / LV.
% grid_gui works on the transmission level and sets 'grid_settings_nodist'.
nodist = isappdata(0, 'grid_settings_nodist') && getappdata(0, 'grid_settings_nodist');
if ~nodist && isfield(S, 'dist') && (isstruct(S.dist) || iscell(S.dist))
    GP = gp_distribution(GP, S.dist);
end
end
