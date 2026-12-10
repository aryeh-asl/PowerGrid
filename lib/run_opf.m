function R = run_opf(net, varargin)
%RUN_OPF  Multi-period DC optimal power flow with storage and HVDC.
%
%   R = RUN_OPF(net)                                  % one summer day
%   R = RUN_OPF(net, 'seasons', {'summer','winter','spring'})
%   R = RUN_OPF(net, 'co2_price', 80, 'line_margin', 0.9)
%   R = RUN_OPF(net, 'invest_storage', S)             % storage siting/sizing
%
%   Minimises production cost (+ CO2 cost + value of lost load) over 24 h
%   for every requested representative day, subject to:
%     * nodal power balance (DC load flow, all 400/161 kV branches)
%     * branch thermal limits (x line_margin, e.g. 0.8 to emulate N-1)
%     * generator limits, coal ramp limits, solar/wind availability
%       (curtailment allowed)
%     * storage power, energy and state-of-charge (cyclic over the day)
%     * HVDC links as controllable flows with losses
%
%   Options
%     'seasons'        cellstr of days: 'summer' | 'winter' | 'spring'
%     'weights'        days per year represented by each season
%                      (default: 365 split equally)
%     'co2_price'      $/tCO2 added to generation cost (default 0)
%     'voll'           value of lost load $/MWh (default 5000)
%     'line_margin'    fraction of branch rating usable (default 1.0)
%     'invest_storage' struct to let the optimiser BUILD storage:
%         .buses        cellstr of candidate buses
%         .duration_h   energy/power ratio (default 4)
%         .cost_mw_yr   annualised cost per MW incl. its energy [$ / MW-yr]
%                       (default 70,000 $/MW-yr: 4 h battery at ~150 $/kWh
%                       -> 0.6 M$/MW capex, 15 y, 7 %, + O&M)
%         .max_mw       cap per bus (default inf)
%         .eff          round-trip efficiency (default 0.88)
%
%   Result R: total_cost (annual if weights given), and per day R.day(d):
%     pg (ng x 24), flow (nl x 24), loading, ch/dis/soc (ns x 24),
%     shed (nb x 24), hvdc (nh x 24), lmp (nb x 24), cost, co2_t,
%     curtail_mwh, res_share, congested (branch names at limit).
%   R.invest (if requested): built MW per candidate bus.
%
%   Solver: linprog (MATLAB Optimization Toolbox) or glpk (GNU Octave).

o = struct('seasons', {{'summer'}}, 'weights', [], 'co2_price', 0, 'voll', 5000, ...
           'line_margin', 1.0, 'invest_storage', [], 'verbose', false);
for k = 1:2:numel(varargin)
    if ~isfield(o, varargin{k}), error('run_opf: unknown option "%s"', varargin{k}); end
    o.(varargin{k}) = varargin{k+1};
end
if ischar(o.seasons), o.seasons = {o.seasons}; end
D = numel(o.seasons);
if isempty(o.weights), o.weights = 365/D * ones(1,D); end

T = 24; bm = net.baseMVA;
nb = numel(net.bus); nl = numel(net.branch);
gen = net.gen([net.gen.inservice]); ng = numel(gen);
hv = net.hvdc([net.hvdc.inservice]); nh = numel(hv);
st = net.stor([net.stor.inservice]);

% candidate storage (investment)
inv = o.invest_storage; nc = 0;
if ~isempty(inv)
    inv = fill_defaults(inv, struct('duration_h',4,'cost_mw_yr',70e3,'max_mw',inf,'eff',0.88));
    nc = numel(inv.buses);
    for k = 1:nc
        st(end+1,1) = element_defaults('stor'); %#ok<AGROW>
        st(end).name = ['NEW ' inv.buses{k}]; st(end).bus = inv.buses{k};
        st(end).p = inf; st(end).e = inf; st(end).eff = inv.eff;
    end
end
ns = numel(st); ns0 = ns - nc;

gbus = bus_idx(net, {gen.bus}); sbus = []; hf = []; ht = [];
if ns, sbus = bus_idx(net, {st.bus}); end
if nh, hf = bus_idx(net, {hv.from}); ht = bus_idx(net, {hv.to}); end
[Bbus, Bf] = dc_matrices(net);
on = logical([net.branch.inservice]');
rate = [net.branch.rate]' * o.line_margin;
sl = bus_idx(net, net.slack);
lbus = bus_idx(net, {net.load.bus});
gcost = [gen.cost]' + o.co2_price * [gen.co2]';
eta = sqrt([st.eff]');

% ---- variable layout of one day
nv.th = nb*T; nv.pg = ng*T; nv.ch = ns*T; nv.dis = ns*T; nv.soc = ns*T;
nv.shed = nb*T; nv.hp = nh*T; nv.hn = nh*T;
names = fieldnames(nv); off = struct(); n1 = 0;
for k = 1:numel(names), off.(names{k}) = n1; n1 = n1 + nv.(names{k}); end
N = D*n1 + nc;                       % total variables (+ investment at the end)
ic = D*n1 + (1:nc);                  % investment variable indices
% index helpers (element i, hour t, day d) - column-major (element fastest)
ix = @(f, n, i, t, d) (d-1)*n1 + off.(f) + (t-1)*n + i;

c = zeros(N,1); lb = zeros(N,1); ub = inf(N,1);
Ae = {}; be = {}; Ai = {}; bi = {};
dayload = cell(D,1); avail = cell(D,1);

for d = 1:D
    s = o.seasons{d}; w = o.weights(d);
    % demand per bus and hour
    Pl = zeros(nb, T);
    for k = 1:numel(net.load)
        Pl(lbus(k),:) = Pl(lbus(k),:) + net.load(k).p * get_profile(s, net.load(k).profile);
    end
    dayload{d} = Pl;
    % generator bounds
    pmax = zeros(ng,T); pmin = zeros(ng,T);
    for g = 1:ng
        if any(strcmp(gen(g).profile, {'solar','wind'}))
            pmax(g,:) = gen(g).pmax * get_profile(s, gen(g).profile);
        else
            pmax(g,:) = gen(g).pmax; pmin(g,:) = gen(g).pmin;
        end
    end
    avail{d} = pmax;
    for t = 1:T
        ii = ix('th', nb, 1:nb, t, d); lb(ii) = -inf; lb(ii(sl)) = 0; ub(ii(sl)) = 0;
        ii = ix('pg', ng, 1:ng, t, d); lb(ii) = pmin(:,t); ub(ii) = pmax(:,t);
        c(ii) = w * gcost;
        if ns
            ii = ix('ch', ns, 1:ns, t, d);  ub(ii) = [st.p]'; c(ii) = w * 0.5;
            ii = ix('dis', ns, 1:ns, t, d); ub(ii) = [st.p]'; c(ii) = w * 0.5;
            ii = ix('soc', ns, 1:ns, t, d); ub(ii) = [st.e]';
        end
        ii = ix('shed', nb, 1:nb, t, d); ub(ii) = Pl(:,t); c(ii) = w * o.voll;
        if nh
            ii = ix('hp', nh, 1:nh, t, d); ub(ii) = [hv.pmax]'; c(ii) = w * 0.1;
            ii = ix('hn', nh, 1:nh, t, d); ub(ii) = [hv.pmax]'; c(ii) = w * 0.1;
        end
    end

    % ---- nodal balance: Cg pg + Cs(dis-ch) + shed + hvdc - Bbus*th*bm = load
    for t = 1:T
        A = sparse(nb, N);
        A(:, ix('th', nb, 1:nb, t, d)) = -Bbus * bm;
        A = A + sparse(gbus, ix('pg', ng, 1:ng, t, d), 1, nb, N);
        if ns
            A = A + sparse(sbus, ix('dis', ns, 1:ns, t, d), 1, nb, N) ...
                  - sparse(sbus, ix('ch', ns, 1:ns, t, d), 1, nb, N);
        end
        A = A + sparse(1:nb, ix('shed', nb, 1:nb, t, d), 1, nb, N);
        if nh
            loss = [hv.loss]';
            A = A + sparse(hf, ix('hp', nh, 1:nh, t, d), -1, nb, N) ...
                  + sparse(ht, ix('hp', nh, 1:nh, t, d), 1-loss, nb, N) ...
                  + sparse(ht, ix('hn', nh, 1:nh, t, d), -1, nb, N) ...
                  + sparse(hf, ix('hn', nh, 1:nh, t, d), 1-loss, nb, N);
        end
        Ae{end+1} = A; be{end+1} = Pl(:,t); %#ok<AGROW>
    end

    % ---- branch limits
    Bon = Bf(on,:) * bm;
    for t = 1:T
        A = sparse(nnz(on), N);
        A(:, ix('th', nb, 1:nb, t, d)) = Bon;
        Ai{end+1} = [A; -A]; bi{end+1} = [rate(on); rate(on)]; %#ok<AGROW>
    end

    % ---- ramp limits
    rg = find(isfinite([gen.ramp]'));
    for t = 2:T
        if isempty(rg), break; end
        A = sparse(1:numel(rg), ix('pg', ng, rg, t, d), 1, numel(rg), N) ...
          - sparse(1:numel(rg), ix('pg', ng, rg, t-1, d), 1, numel(rg), N);
        r = [gen(rg).ramp]';
        Ai{end+1} = [A; -A]; bi{end+1} = [r; r]; %#ok<AGROW>
    end

    % ---- storage state of charge (cyclic: ends where it started)
    for t = 1:T
        if ~ns, break; end
        A = sparse(1:ns, ix('soc', ns, 1:ns, t, d), 1, ns, N) ...
          - sparse(1:ns, ix('ch', ns, 1:ns, t, d), eta, ns, N) ...
          + sparse(1:ns, ix('dis', ns, 1:ns, t, d), 1./eta, ns, N);
        b = zeros(ns,1);
        if t > 1
            A = A - sparse(1:ns, ix('soc', ns, 1:ns, t-1, d), 1, ns, N);
        else
            b(1:ns0) = [st(1:ns0).soc0]' .* [st(1:ns0).e]';
            for k = 1:nc   % initial SOC of candidates scales with built size
                A(ns0+k, ic(k)) = -st(ns0+k).soc0 * inv.duration_h;
            end
        end
        Ae{end+1} = A; be{end+1} = b; %#ok<AGROW>
    end
    if ns   % end-of-day SOC >= initial
        A = -sparse(1:ns, ix('soc', ns, 1:ns, T, d), 1, ns, N);
        b = zeros(ns,1); b(1:ns0) = -[st(1:ns0).soc0]' .* [st(1:ns0).e]';
        for k = 1:nc, A(ns0+k, ic(k)) = st(ns0+k).soc0 * inv.duration_h; end
        Ai{end+1} = A; bi{end+1} = b;
    end

    % ---- candidate storage limited by built capacity
    for t = 1:T
        if ~nc, break; end
        k = (ns0+1):ns;
        for f = {'ch','dis'}
            A = sparse(1:nc, ix(f{1}, ns, k, t, d), 1, nc, N) - sparse(1:nc, ic, 1, nc, N);
            Ai{end+1} = A; bi{end+1} = zeros(nc,1); %#ok<AGROW>
        end
        A = sparse(1:nc, ix('soc', ns, k, t, d), 1, nc, N) - sparse(1:nc, ic, inv.duration_h, nc, N);
        Ai{end+1} = A; bi{end+1} = zeros(nc,1); %#ok<AGROW>
    end
end
if nc
    c(ic) = inv.cost_mw_yr * sum(o.weights)/365;
    ub(ic) = inv.max_mw;
end

Aeq = vertcat(Ae{:}); beq = vertcat(be{:});
Ain = vertcat(Ai{:}); bin = vertcat(bi{:});
[x, fval, lam, ok, msg] = solve_lp(c, Ain, bin, Aeq, beq, lb, ub, o.verbose);
if ~ok, error('run_opf: optimisation failed (%s)', msg); end

% ---- unpack
R.net = net; R.options = o; R.total_cost = fval; R.gen_names = {gen.name};
R.stor_names = {st.name}; R.hvdc_names = {hv.name};
nbal = nb*T;
for d = 1:D
    G = @(f, n) reshape(x((d-1)*n1 + off.(f) + (1:n*T)), n, T);
    day.season = o.seasons{d};
    day.weight = o.weights(d);
    day.load = dayload{d};
    day.pg = G('pg', ng);
    day.avail = avail{d};
    th = G('th', nb);
    day.flow = full(Bf * th) * bm;
    day.loading = abs(day.flow) ./ repmat([net.branch.rate]', 1, T);
    if ns, day.ch = G('ch', ns); day.dis = G('dis', ns); day.soc = G('soc', ns);
    else, day.ch = zeros(0,T); day.dis = day.ch; day.soc = day.ch; end
    day.shed = G('shed', nb);
    if nh, day.hvdc = G('hp', nh) - G('hn', nh); else, day.hvdc = zeros(0,T); end
    % nodal prices from the balance-constraint duals
    if ~isempty(lam)
        mu = lam((d-1)*nbal + (1:nbal));
        day.lmp = reshape(mu, nb, T) / o.weights(d);
    else
        day.lmp = nan(nb, T);
    end
    ren = ismember({gen.fuel}, {'solar','wind'})';
    day.cost = sum(gcost' * day.pg) + o.voll * sum(day.shed(:));
    day.co2_t = sum([gen.co2] * day.pg);
    day.curtail_mwh = sum(sum(day.avail(ren,:) - day.pg(ren,:)));
    day.res_share = sum(sum(day.pg(ren,:))) / sum(day.load(:));
    day.shed_mwh = sum(day.shed(:));
    day.congested = {net.branch(any(day.loading >= 0.999*o.line_margin, 2)).name};
    R.day(d) = day;
end
% sign convention of duals differs between solvers: prices must be mostly >= 0
allp = [R.day.lmp];
if median(allp(:)) < 0, for d = 1:D, R.day(d).lmp = -R.day(d).lmp; end, end
if nc
    R.invest.buses = inv.buses;
    R.invest.mw = x(ic)';
    R.invest.mwh = x(ic)' * inv.duration_h;
    R.invest.annual_cost = x(ic)' * inv.cost_mw_yr;
end
end

function s = fill_defaults(s, d)
f = fieldnames(d);
for k = 1:numel(f), if ~isfield(s, f{k}), s.(f{k}) = d.(f{k}); end, end
end
