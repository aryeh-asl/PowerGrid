function net = net_set(net, kind, name, varargin)
%NET_SET  Change fields of an existing element.
%   net = NET_SET(net, 'branch', 'ARAVA-EILAT', 'inservice', false)
%   net = NET_SET(net, 'gen', 'Eshkol', 'cost', 70)
k = find(strcmp({net.(kind).name}, name));
if isempty(k), error('net_set: no %s named "%s"', kind, name); end
for j = 1:2:numel(varargin)
    if ~isfield(net.(kind), varargin{j})
        error('net_set: no field "%s"', varargin{j});
    end
    net.(kind)(k).(varargin{j}) = varargin{j+1};
end
end
