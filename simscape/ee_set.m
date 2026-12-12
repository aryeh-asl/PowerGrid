function [ok, msg] = ee_set(blk, prompt, value, unit)
%EE_SET  Set a Simscape block parameter by its dialog label (prompt).
%
%   ok = EE_SET(blk, prompt, value)          % value: number or string
%   ok = EE_SET(blk, prompt, value, unit)    % also set the unit, e.g. 'km'
%
%   The internal (programmatic) names of Simscape Electrical parameters are
%   not all documented and change between releases, but the dialog labels
%   are.  EE_SET finds the parameter whose prompt matches PROMPT (a regular
%   expression, case-insensitive), then:
%     * numeric value  -> set_param(blk, name, num2str(value)) and, if UNIT is
%                         given and a companion '<name>_unit' exists, the unit
%     * text value for a drop-down -> the option whose label or internal value
%                         matches VALUE (regular expression; or {include, exclude})
%     * other text     -> set as an expression, e.g. 'GP.kv(3)*1e3'
%   Returns ok=false and a message instead of throwing, so a model can still
%   be built when one name differs; the caller collects the messages.
if nargin < 4, unit = ''; end
ok = false; msg = '';
try
    dp = get_param(blk, 'DialogParameters');
catch err
    msg = sprintf('%s: no dialog parameters (%s)', get_param(blk, 'Name'), err.message); return
end
names = fieldnames(dp);
hit = {};
for k = 1:numel(names)
    p = dp.(names{k});
    if isfield(p, 'Prompt') && ~isempty(regexpi(strtrim(p.Prompt), prompt, 'once')) ...
            && isempty(regexp(names{k}, '_unit$|_conf$|_priority$|_specify$', 'once'))
        hit{end+1} = names{k}; %#ok<AGROW>
    end
end
if isempty(hit)
    msg = sprintf('%s: no parameter with label /%s/', get_param(blk, 'Name'), prompt); return
end
name = hit{1};
p = dp.(name);
try
    if iscell(value) || (ischar(value) && isfield(p, 'Type') && strcmpi(p.Type, 'enum'))
        opts = enum_options(blk, name, p);
        j = match_option(opts, value);
        if isempty(j)
            msg = sprintf('%s.%s: no option /%s/ in {%s}', get_param(blk, 'Name'), name, char(strjoin(cellstr(value), ' / ')), ...
                          strjoin(opts(:,1)', ' | '));
            return
        end
        set_param(blk, name, opts{j,2});
    else
        if isnumeric(value) || islogical(value)
            value = mat2str(double(value), 10);
        end
        set_param(blk, name, value);
        if ~isempty(unit) && isfield(dp, [name '_unit'])
            set_param(blk, [name '_unit'], unit);
        end
    end
    ok = true;
catch err
    msg = sprintf('%s.%s (/%s/): %s', get_param(blk, 'Name'), name, prompt, err.message);
end
end

function j = match_option(opts, value)
% value: regexp, or {include_regexp, exclude_regexp}; matched on label or value
if ischar(value), value = {value, ''}; end
txt = strcat(opts(:,1), ' :: ', opts(:,2));
ok = ~cellfun(@isempty, regexpi(txt, value{1}, 'once'));
if numel(value) > 1 && ~isempty(value{2})
    ok = ok & cellfun(@isempty, regexpi(txt, value{2}, 'once'));
end
j = find(ok, 1);
end

function opts = enum_options(blk, name, p)
% {label, value} pairs of a drop-down parameter.
opts = {};
try   % documented 'options@<param>' query (label/value pairs where available)
    o = get_param(blk, ['options@' name]);
    if isstruct(o)
        f = fieldnames(o);
        lf = f(~cellfun(@isempty, regexpi(f, 'label|display|name', 'once')));
        vf = f(~cellfun(@isempty, regexpi(f, 'value|enum', 'once')));
        for k = 1:numel(o)
            lab = o(k).(f{1}); val = lab;
            if ~isempty(lf), lab = o(k).(lf{1}); end
            if ~isempty(vf), val = o(k).(vf{1}); end
            opts(end+1,:) = {char(string(lab)), char(string(val))}; %#ok<AGROW>
        end
    elseif iscell(o)
        if size(o,2) == 2 && size(o,1) > 1
            opts = cellfun(@(x) char(string(x)), o, 'UniformOutput', false);
        else
            v = cellfun(@(x) char(string(x)), o(:), 'UniformOutput', false);
            lab = v;
            if isfield(p, 'Enum') && numel(p.Enum) == numel(v), lab = p.Enum(:); end
            opts = [lab v];
        end
    end
catch
end
if isempty(opts) && isfield(p, 'Enum')
    opts = [p.Enum(:) p.Enum(:)];
end
end
