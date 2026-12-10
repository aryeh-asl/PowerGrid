function [Bbus, Bf, A] = dc_matrices(net)
%DC_MATRICES  DC power-flow matrices (sparse, per unit).
%   Bbus (nb x nb), Bf (nl x nb, flow = Bf*theta), A incidence (nl x nb).
%   Out-of-service branches get zero rows.
nb = numel(net.bus); nl = numel(net.branch);
f = bus_idx(net, {net.branch.from}); t = bus_idx(net, {net.branch.to});
on = [net.branch.inservice]';
b = on ./ ([net.branch.x]' .* [net.branch.tap]');
A = sparse([1:nl 1:nl], [f(:)' t(:)'], [ones(1,nl) -ones(1,nl)], nl, nb);
Bf = spdiags(b, 0, nl, nl) * A;
Bbus = A' * Bf;
end
