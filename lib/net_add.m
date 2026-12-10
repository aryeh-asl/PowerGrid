function net = net_add(net, kind, varargin)
%NET_ADD  Add an element to a network.
%   net = NET_ADD(net, kind, 'field', value, ...)
%   kind: 'bus' | 'branch' | 'hvdc' | 'gen' | 'load' | 'stor'
%
%   Examples:
%     net = net_add(net,'bus','name','TLV','kv',161,'lat',32.1,'lon',34.79);
%     net = net_add(net,'stor','name','BESS TLV','bus','TLV','p',500,'e',2000);
%
%   See also ELEMENT_DEFAULTS, ADD_CORRIDOR, NET_REMOVE.
e = element_defaults(kind);
if mod(numel(varargin), 2), error('net_add: name/value pairs expected'); end
for k = 1:2:numel(varargin)
    f = varargin{k};
    if ~isfield(e, f), error('net_add: "%s" has no field "%s"', kind, f); end
    e.(f) = varargin{k+1};
end
if isempty(e.name), error('net_add: name is required'); end
if any(strcmp({net.(kind).name}, e.name))
    error('net_add: duplicate %s name "%s"', kind, e.name);
end
busnames = {net.bus.name};
switch kind
    case {'branch','hvdc'}, refs = {e.from, e.to};
    case {'gen','load','stor'}, refs = {e.bus};
    otherwise, refs = {};
end
for k = 1:numel(refs)
    if ~any(strcmp(busnames, refs{k}))
        error('net_add: unknown bus "%s" (element %s)', refs{k}, e.name);
    end
end
net.(kind)(end+1, 1) = e;
end
