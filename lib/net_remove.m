function net = net_remove(net, kind, name)
%NET_REMOVE  Remove an element by name (or set inservice=false instead).
%   net = NET_REMOVE(net, 'stor', 'BESS ASHALIM')
k = find(strcmp({net.(kind).name}, name));
if isempty(k), error('net_remove: no %s named "%s"', kind, name); end
net.(kind)(k) = [];
end
