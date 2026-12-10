function i = bus_idx(net, names)
%BUS_IDX  Index of bus name(s) in net.bus.
if ischar(names), names = {names}; end
all = {net.bus.name};
i = zeros(size(names));
for k = 1:numel(names)
    j = find(strcmp(all, names{k}));
    if isempty(j), error('bus_idx: unknown bus "%s"', names{k}); end
    i(k) = j;
end
end
