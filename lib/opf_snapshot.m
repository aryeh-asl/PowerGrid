function S = opf_snapshot(R, d, hour)
%OPF_SNAPSHOT  Per-bus injections of one OPF hour (for AC / Simscape).
%   S = OPF_SNAPSHOT(R, d, hour) returns nb x 1 vectors [MW]:
%     S.p_thermal  dispatchable generation       S.p_res   solar + wind
%     S.p_stor     storage (+discharge/-charge)  S.p_hvdc  HVDC (+in/-out)
%     S.p_load     demand                         S.pgen   all injections
net = R.net; D = R.day(d); nb = numel(net.bus);
gen = net.gen([net.gen.inservice]);
S.p_thermal = zeros(nb,1); S.p_res = zeros(nb,1); S.p_stor = zeros(nb,1); S.p_hvdc = zeros(nb,1);
for k = 1:numel(gen)
    i = bus_idx(net, gen(k).bus);
    if any(strcmp(gen(k).profile, {'solar','wind'})), S.p_res(i) = S.p_res(i) + D.pg(k,hour);
    else, S.p_thermal(i) = S.p_thermal(i) + D.pg(k,hour); end
end
for k = 1:numel(R.stor_names)
    i = bus_idx(net, storage_bus(net, R.stor_names{k}));
    S.p_stor(i) = S.p_stor(i) + D.dis(k,hour) - D.ch(k,hour);
end
hv = net.hvdc([net.hvdc.inservice]);
for k = 1:numel(hv)
    f = D.hvdc(k,hour); a = bus_idx(net, hv(k).from); b = bus_idx(net, hv(k).to);
    if f >= 0, S.p_hvdc(a) = S.p_hvdc(a) - f; S.p_hvdc(b) = S.p_hvdc(b) + f*(1-hv(k).loss);
    else,      S.p_hvdc(b) = S.p_hvdc(b) + f; S.p_hvdc(a) = S.p_hvdc(a) - f*(1-hv(k).loss); end
end
S.p_load = D.load(:,hour);
S.pgen = S.p_thermal + S.p_res + S.p_stor + S.p_hvdc;
end

function b = storage_bus(net, name)
k = find(strcmp({net.stor.name}, name));
if ~isempty(k), b = net.stor(k).bus; else, b = strrep(name, 'NEW ', ''); end
end
