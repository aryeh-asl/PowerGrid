function [Y, Yf, Yt] = make_ybus(net)
%MAKE_YBUS  Bus admittance matrix (pi model, off-nominal taps).
%   Yf/Yt give the from/to-end branch currents: If = Yf*V, It = Yt*V.
nb = numel(net.bus); nl = numel(net.branch);
f = bus_idx(net, {net.branch.from}); t = bus_idx(net, {net.branch.to});
on = [net.branch.inservice]';
ys = on ./ complex([net.branch.r]', [net.branch.x]');
bc = on .* [net.branch.b]';
tap = [net.branch.tap]';
Ytt = ys + 1j*bc/2;
Yff = Ytt ./ tap.^2;
Yft = -ys ./ tap;
Ytf = -ys ./ tap;
Yf = sparse([1:nl 1:nl], [f(:)' t(:)'], [Yff; Yft], nl, nb);
Yt = sparse([1:nl 1:nl], [f(:)' t(:)'], [Ytf; Ytt], nl, nb);
Cf = sparse(1:nl, f, 1, nl, nb); Ct = sparse(1:nl, t, 1, nl, nb);
Y = Cf'*Yf + Ct'*Yt + spdiags(1j*[net.bus.shunt_mvar]'/net.baseMVA, 0, nb, nb);
end
