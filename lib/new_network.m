function net = new_network(name, baseMVA)
%NEW_NETWORK  Create an empty network struct.
%   net = NEW_NETWORK(name, baseMVA)
%   Element tables (struct arrays): bus, branch, hvdc, gen, load, stor.
%   Add elements with NET_ADD.
if nargin < 1, name = 'grid'; end
if nargin < 2, baseMVA = 100; end
net.name = name;
net.baseMVA = baseMVA;
net.freq = 50;
net.slack = '';
kinds = {'bus','branch','hvdc','gen','load','stor'};
for k = 1:numel(kinds)
    d = element_defaults(kinds{k});
    net.(kinds{k}) = repmat(d, 0, 1);
end
end
