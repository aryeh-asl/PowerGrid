function res = ac_powerflow(net, pgen_mw, pload_mw, varargin)
%AC_POWERFLOW  Full AC Newton-Raphson power flow.
%   res = AC_POWERFLOW(net, pgen_mw, pload_mw)
%   res = AC_POWERFLOW(net, pgen_mw, pload_mw, 'qload', q, 'pv', mask, 'vset', v)
%
%   pgen_mw, pload_mw : nb x 1 active generation / demand per bus [MW]
%   'qload' : nb x 1 reactive demand [MVAr] (default from load power factors)
%   'pv'    : nb x 1 logical, voltage-controlled buses (default: buses with
%             thermal generation or storage)
%   'vset'  : voltage setpoints (default 1.02 pu at 400 kV, 1.01 at 161 kV,
%             1.03 at the slack)
%   Generators are ideal voltage sources (reactive limits not enforced).
%
%   Result: converged, iterations, vm (pu), va_deg, pf/qf/pt/qt (MW/MVAr at
%   the from/to ends), loading (|S|/rate), losses_mw, slack_mw, qgen_mvar.
o = struct('qload', [], 'pv', [], 'vset', [], 'tol', 1e-8, 'maxit', 30);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
nb = numel(net.bus);
bm = net.baseMVA;
[Y, Yf, Yt] = make_ybus(net);

if isempty(o.qload)
    % power-factor weighted Q/P ratio of the loads at each bus
    lb = bus_idx(net, {net.load.bus});
    lp = [net.load.p]';
    num = accumarray(lb(:), lp .* tan(acos([net.load.pf]')), [nb 1]);
    den = accumarray(lb(:), lp, [nb 1]);
    ratio = tan(acos(0.95)) * ones(nb,1);
    ratio(den > 0) = num(den > 0) ./ den(den > 0);
    o.qload = pload_mw(:) .* ratio;
end
if isempty(o.pv)
    o.pv = false(nb,1);
    g = net.gen([net.gen.inservice] & ~ismember({net.gen.profile}, {'solar','wind'}));
    if ~isempty(g), o.pv(bus_idx(net, {g.bus})) = true; end
    s = net.stor([net.stor.inservice]);
    if ~isempty(s), o.pv(bus_idx(net, {s.bus})) = true; end
end
sl = bus_idx(net, net.slack);
kv = [net.bus.kv]';
V = ones(nb,1);
V(o.pv) = 1.01; V(o.pv & kv >= 300) = 1.02; V(sl) = 1.03;
if ~isempty(o.vset), V(o.pv | (1:nb)'==sl) = o.vset(o.pv | (1:nb)'==sl); end

Psp = (pgen_mw(:) - pload_mw(:)) / bm;
Qsp = -o.qload(:) / bm;
pv = find(o.pv & (1:nb)' ~= sl);
pq = find(~o.pv & (1:nb)' ~= sl);
ns = [pv; pq];
th = zeros(nb,1);
conv = false;
for it = 1:o.maxit
    Vc = V .* exp(1j*th);
    I = Y*Vc;
    S = Vc .* conj(I);
    mis = [Psp(ns) - real(S(ns)); Qsp(pq) - imag(S(pq))];
    if max(abs(mis)) < o.tol, conv = true; break; end
    dVa = 1j*diag(Vc) * conj(diag(I) - Y*diag(Vc));
    dVm = diag(Vc) * conj(Y*diag(Vc./V)) + conj(diag(I)) * diag(Vc./V);
    J = [real(dVa(ns,ns)) real(dVm(ns,pq)); imag(dVa(pq,ns)) imag(dVm(pq,pq))];
    dx = J \ mis;
    th(ns) = th(ns) + dx(1:numel(ns));
    V(pq) = V(pq) + dx(numel(ns)+1:end);
end
Vc = V .* exp(1j*th);
S = Vc .* conj(Y*Vc);
f = bus_idx(net, {net.branch.from}); t = bus_idx(net, {net.branch.to});
Sf = Vc(f(:)) .* conj(Yf*Vc) * bm;
St = Vc(t(:)) .* conj(Yt*Vc) * bm;
res.converged = conv;
res.iterations = it;
res.vm = V;
res.va_deg = th*180/pi;
res.pf = real(Sf); res.qf = imag(Sf); res.pt = real(St); res.qt = imag(St);
res.loading = max(abs(Sf), abs(St)) ./ [net.branch.rate]';
res.losses_mw = sum(real(Sf + St));
res.slack_mw = real(S(sl))*bm + pload_mw(sl);
res.qgen_mvar = (imag(S) - Qsp) * bm;
res.qgen_mvar(pq) = 0;
if ~conv, warning('ac_powerflow:noconv', 'AC power flow did not converge'); end
end
