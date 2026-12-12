function [ok, msg] = ee_connect(b1, port1, b2, port2)
%EE_CONNECT  Connect two Simscape physical ports given by their canvas labels.
%   ok = EE_CONNECT(blk1, '~2', blk2, '~')     labels as shown on the blocks,
%   e.g. '~', '~1', '~2', 'n', 'g1', 'vT', or a port name such as 'port'.
%   Uses simscape.connectionPortProperties / simscape.addConnection
%   (R2025a+) to translate labels into port names; falls back to the
%   block's port handles if those functions are not available.
ok = false; msg = '';
try
    [n1, h1] = ee_port(b1, port1);
    [n2, h2] = ee_port(b2, port2);
    if ~isempty(which('simscape.addConnection'))
        simscape.addConnection(getfullname(b1), n1, getfullname(b2), n2, 'autorouting', 'off');
    else
        add_line(bdroot(getfullname(b1)), h1, h2);
    end
    ok = true;
catch err
    msg = sprintf('connect %s/%s -> %s/%s: %s', get_param(b1, 'Name'), port1, ...
                  get_param(b2, 'Name'), port2, err.message);
end
end

function [name, h] = ee_port(blk, label)
% port name (for simscape.addConnection) and handle (fallback) of a label
ph = get_param(blk, 'PortHandles');
allh = [ph.LConn ph.RConn];
name = label; h = [];
try
    P = simscape.connectionPortProperties(getfullname(blk));
catch
    P = [];
end
if isempty(P)
    % no port API: guess by position in [LConn RConn]
    order = {'~', '~1', 'n', 'n1', 'g1', 'vT', 'V', '~2', 'n2', 'g2', 'port'};
    k = find(strcmp(order, label));
    if ~isempty(k) && k <= numel(allh), h = allh(min(k, numel(allh))); end
    return
end
names = arrayfun(@(p) char(string(p.Name)), P, 'UniformOutput', false);
labs = cell(size(names));
for k = 1:numel(P)
    l = string(P(k).Label);
    if ismissing(l), labs{k} = ''; else, labs{k} = char(l); end
end
k = find(strcmp(labs, label) | strcmp(names, label), 1);
if isempty(k)    % labels unavailable: identify composite three-phase ports by type
    typ = arrayfun(@(p) lower(char(string(p.Type))), P, 'UniformOutput', false);
    comp = find(~cellfun(@isempty, regexp(typ, 'three|composite', 'once')));
    switch label
        case {'~', '~1'}, if numel(comp) >= 1, k = comp(1); end
        case '~2',        if numel(comp) >= 2, k = comp(2); end
        otherwise
            k = find(strcmpi(names, label) | strcmpi(names, regexprep(label, '[^A-Za-z0-9]', '')), 1);
    end
end
if isempty(k)
    error('port "%s" not found (ports: %s / labels: %s)', label, strjoin(names, ','), strjoin(labs, ','));
end
name = names{k};
if k <= numel(allh), h = allh(k); end
end
