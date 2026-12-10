function net_summary(net)
%NET_SUMMARY  Print a short description of the network.
fprintf('\nNetwork "%s"\n', net.name);
fprintf('  buses %d | branches %d | HVDC %d | generators %d | loads %d | storage %d\n', ...
    numel(net.bus), numel(net.branch), numel(net.hvdc), numel(net.gen), ...
    numel(net.load), numel(net.stor));
fprintf('  peak demand: %8.0f MW\n', sum([net.load.p]));
g = net.gen([net.gen.inservice]);
fuels = unique({g.fuel});
cap = zeros(size(fuels));
for k = 1:numel(fuels), cap(k) = sum([g(strcmp({g.fuel}, fuels{k})).pmax]); end
[cap, o] = sort(cap, 'descend');
fprintf('  installed capacity:\n');
for k = 1:numel(o), fprintf('    %-12s %8.0f MW\n', fuels{o(k)}, cap(k)); end
s = net.stor([net.stor.inservice]);
if ~isempty(s)
    fprintf('  storage: %.0f MW / %.0f MWh (%d units)\n', sum([s.p]), sum([s.e]), numel(s));
end
end
