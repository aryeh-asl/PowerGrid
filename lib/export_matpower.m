function mpc = export_matpower(net, fname, R, d, hour)
%EXPORT_MATPOWER  Export the network as a MATPOWER case.
%   mpc = EXPORT_MATPOWER(net)                    % peak demand, Pmax
%   mpc = EXPORT_MATPOWER(net, 'case_israel.m')   % also write case file
%   mpc = EXPORT_MATPOWER(net, fname, R, d, hour) % snapshot of an OPF hour
%
%   Then in MATPOWER:  results = runpf('case_israel');  or runopf(...)
%   HVDC links are exported as (lossless) dispatchable branches via
%   MATPOWER's convention of two generators (see mpc.dcline_note).
snap = nargin >= 5 && ~isempty(R);
nb = numel(net.bus);
Pd = zeros(nb,1); Qd = zeros(nb,1);
for k = 1:numel(net.load)
    i = bus_idx(net, net.load(k).bus);
    if snap, p = net.load(k).p * get_profile(R.day(d).season, net.load(k).profile);
             p = p(hour);
    else,    p = net.load(k).p; end
    Pd(i) = Pd(i) + p; Qd(i) = Qd(i) + p*tan(acos(net.load(k).pf));
end
gen = net.gen([net.gen.inservice]);
gb = bus_idx(net, {gen.bus});
type = ones(nb,1);
type(gb(~ismember({gen.fuel}, {'solar','wind'}))) = 2;
type(bus_idx(net, net.slack)) = 3;
kv = [net.bus.kv]';
area = ones(nb,1); reg = {net.bus.region};
area(strcmp(reg,'center')) = 2; area(strcmp(reg,'south')) = 3;
mpc.version = '2';
mpc.baseMVA = net.baseMVA;
mpc.bus = [(1:nb)' type Pd Qd zeros(nb,1) [net.bus.shunt_mvar]' area ones(nb,1) zeros(nb,1) kv ones(nb,1) ...
           1.05*ones(nb,1) 0.95*ones(nb,1)];
ng = numel(gen);
pmax = [gen.pmax]'; pg = zeros(ng,1);
if snap
    pg = R.day(d).pg(:, hour);
    for k = 1:ng
        if any(strcmp(gen(k).profile, {'solar','wind'})), pmax(k) = R.day(d).avail(k, hour); end
    end
end
mpc.gen = [gb(:) pg zeros(ng,1) 0.6*pmax -0.4*pmax ones(ng,1) 100*ones(ng,1) ...
           ones(ng,1) pmax [gen.pmin]' zeros(ng,11)];
% storage at the snapshot hour as fixed injection (+dis / -ch) via generators
st = net.stor([net.stor.inservice]);
for k = 1:numel(st)
    i = bus_idx(net, st(k).bus);
    p = 0; if snap, p = R.day(d).dis(k,hour) - R.day(d).ch(k,hour); end
    mpc.gen(end+1,:) = [i p 0 st(k).p -st(k).p 1 100 1 st(k).p -st(k).p zeros(1,11)];
    gen(end+1).cost = 0; %#ok<AGROW>
end
nl = numel(net.branch);
f = bus_idx(net, {net.branch.from}); t = bus_idx(net, {net.branch.to});
ratio = [net.branch.tap]'; ratio(strcmp({net.branch.kind}, 'trafo')) = 1;
mpc.branch = [f(:) t(:) [net.branch.r]' [net.branch.x]' [net.branch.b]' ...
              repmat([net.branch.rate]', 1, 3) ratio .* strcmp({net.branch.kind}, 'trafo')' ...
              zeros(nl,1) [net.branch.inservice]' -360*ones(nl,1) 360*ones(nl,1)];
c = [gen.cost]';
mpc.gencost = [2*ones(numel(c),1) zeros(numel(c),2) 2*ones(numel(c),1) c zeros(numel(c),1)];
mpc.bus_name = {net.bus.name}';
mpc.gen_name = [{net.gen([net.gen.inservice]).name} {st.name}]';
if ~isempty(net.hvdc)
    h = net.hvdc;
    % MATPOWER dcline format: F T BR_STATUS PF PT QF QT VF VT PMIN PMAX QMINF QMAXF QMINT QMAXT LOSS0 LOSS1
    mpc.dcline = [bus_idx(net,{h.from})' bus_idx(net,{h.to})' [h.inservice]' zeros(numel(h),4) ...
                  ones(numel(h),2) -[h.pmax]' [h.pmax]' repmat([-500 500 -500 500], numel(h), 1) ...
                  zeros(numel(h),1) [h.loss]'];
    mpc.dcline_note = 'use MATPOWER toggle_dcline(mpc, ''on'') to include HVDC links';
end
if nargin >= 2 && ~isempty(fname)
    write_case(mpc, fname, net);
end
end

function write_case(mpc, fname, net)
[~, fn] = fileparts(fname);
fid = fopen(fname, 'w');
fprintf(fid, 'function mpc = %s\n%%%s  MATPOWER case exported from PowerGrid (%s)\n', fn, upper(fn), net.name);
fprintf(fid, 'mpc.version = ''2'';\nmpc.baseMVA = %g;\n', mpc.baseMVA);
flds = {'bus','gen','branch','gencost'};
if isfield(mpc, 'dcline'), flds{end+1} = 'dcline'; end
for k = 1:numel(flds)
    M = mpc.(flds{k});
    fprintf(fid, 'mpc.%s = [\n', flds{k});
    for r = 1:size(M,1), fprintf(fid, '  %s;\n', sprintf('%.6g ', M(r,:))); end
    fprintf(fid, '];\n');
end
fprintf(fid, 'mpc.bus_name = {\n'); fprintf(fid, '  ''%s'';\n', mpc.bus_name{:}); fprintf(fid, '};\n');
fprintf(fid, 'end\n');
fclose(fid);
fprintf('MATPOWER case written to %s\n', fname);
end
