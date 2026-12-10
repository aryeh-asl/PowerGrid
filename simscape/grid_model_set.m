function GP = grid_model_set(mdl, field, which, value, varargin)
%GRID_MODEL_SET  Change a parameter of the generated Simscape grid model.
%
%   grid_model_set(mdl, field, which, value)
%     field : a field of GP (see GRID_PARAMS), e.g. 'Pload_MW', 'Pstor_MW',
%             'len_km', 'trip_s', 'Pgen_MW', 'shunt_MVAr'
%     which : bus / branch name, index, or ':' (all)
%     value : new value (scalar or vector)
%   Options: 'loadflow' (re-run the load flow, default true)
%
%   Examples
%     mdl = 'IsraelGrid';
%     grid_model_set(mdl, 'Pload_MW', 'TLV', 2200);          % more demand in Tel Aviv
%     grid_model_set(mdl, 'Pstor_MW', 'TLV', 500);           % 500 MW battery discharging
%     grid_model_set(mdl, 'trip_s', 'TZF400-RHV400', 0.3);    % trip a 400 kV line at 0.3 s
%     sim(mdl);
o = struct('loadflow', true);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
mws = get_param(mdl, 'ModelWorkspace');
GP = evalin(mws, 'GP');
if ~isfield(GP, field), error('grid_model_set: GP has no field "%s"', field); end
n = numel(GP.(field));
if ischar(which) && ~strcmp(which, ':')
    if n == numel(GP.bus), names = GP.bus; else, names = GP.branch; end
    idx = find(strcmp(names, which));
    if isempty(idx), error('grid_model_set: "%s" not found', which); end
else
    idx = which;
end
GP.(field)(idx) = value;
assignin(mws, 'GP', GP);
if strcmp(field, 'stop_s'), set_param(mdl, 'StopTime', num2str(value)); end
if o.loadflow
    try
        LF = power_loadflow('-v2', mdl, 'solve'); %#ok<NASGU>
        fprintf('Load flow re-solved.\n');
    catch err
        warning('grid_model_set:lf', 'Load flow not re-run (%s)', err.message);
    end
end
end
