function opts = compare_corridor(power_mw, length_km, varargin)
%COMPARE_CORRIDOR  Rank transmission technologies for a power corridor.
%
%   opts = COMPARE_CORRIDOR(power_mw, length_km)
%   opts = COMPARE_CORRIDOR(1500, 120, 'allow_overhead', false, 'loss_price', 80)
%
%   For each technology in TECH_CATALOG computes the number of circuits
%   (incl. N-1 redundancy), capex, losses, O&M and the net present cost
%   (NPV) over the asset life, and returns them sorted - feasible options
%   first, cheapest first.  opts(1) is the recommendation.
%
%   Options
%     'load_factor'     average / peak transfer (default 0.55)
%     'n_minus_1'       add one redundant circuit (default true)
%     'loss_price'      value of lost energy $/MWh (default 70)
%     'discount'        discount rate (default 0.06)
%     'years'           economic life (default 40)
%     'allow_overhead'  false = urban / protected area: OHL infeasible
%     'env_cost_musd_km' shadow price for visual impact, per km and per
%                       visual-impact point (default 0)
%     'techs'           cellstr subset of technology keys
%     'print'           print a table (default true when no output)
%
%   Each option: key, label, circuits, feasible, note, capex, loss_peak_mw,
%   loss_gwh, npv, usd_mwh (levelised transmission cost), visual, row_m.
o = struct('load_factor',0.55,'n_minus_1',true,'loss_price',70,'discount',0.06, ...
           'years',40,'allow_overhead',true,'env_cost_musd_km',0,'techs',{{}}, ...
           'reactor_musd_mvar',0.025,'print',nargout==0);
for k = 1:2:numel(varargin)
    if ~isfield(o, varargin{k}), error('compare_corridor: unknown option "%s"', varargin{k}); end
    o.(varargin{k}) = varargin{k+1};
end
C = tech_catalog();
if ~isempty(o.techs), C = C(ismember({C.key}, o.techs)); end
crf = o.discount*(1+o.discount)^o.years / ((1+o.discount)^o.years - 1);
llf = 0.3*o.load_factor + 0.7*o.load_factor^2;     % loss load factor (Buller)

for k = 1:numel(C)
    T = C(k); note = {}; feas = true;
    n = max(1, ceil(power_mw / T.rating_mva)) + o.n_minus_1;
    capex = n * (T.cost_musd_km*length_km + T.fixed_musd);
    if strcmp(T.kind, 'cable')
        q = T.v_kv^2 * T.b_us_km*1e-6 * length_km;       % charging MVAr / circuit
        if q > 0.3*T.rating_mva
            capex = capex + n*q*o.reactor_musd_mvar;
            note{end+1} = sprintf('shunt reactors %.0f MVAr/circuit', q); %#ok<AGROW>
        end
        if length_km > T.max_len_km
            feas = false;
            note{end+1} = sprintf('AC cable > %.0f km needs intermediate compensation', T.max_len_km); %#ok<AGROW>
        end
    end
    if T.is_dc && length_km < 60, note{end+1} = 'HVDC rarely economic < 60 km'; end %#ok<AGROW>
    if ~o.allow_overhead && any(strcmp(T.kind, {'ohl','hvdc_ohl'}))
        feas = false; note{end+1} = 'overhead not allowed'; %#ok<AGROW>
    end
    capex = capex + o.env_cost_musd_km * length_km * T.visual;
    pe = power_mw / n;
    if T.is_dc
        line_pk = n * pe * hvdc_line_loss(T, length_km, pe);
        loss_pk = line_pk + T.conv_loss*power_mw;
        e_loss = (line_pk*llf + T.conv_loss*power_mw*o.load_factor) * 8760;
    else
        se = pe/0.95;
        loss_pk = n * se^2 * T.r_ohm_km * length_km / T.v_kv^2;
        e_loss = loss_pk * llf * 8760;
    end
    loss_cost = e_loss * o.loss_price / 1e6;          % M$/yr
    om = T.om_frac * capex;
    npv = capex + (loss_cost + om) / crf;
    annual = capex*crf + loss_cost + om;
    opts(k) = struct('key',T.key,'label',T.label,'circuits',n,'feasible',feas, ...
        'note',strjoin(note,'; '),'capex',capex,'loss_peak_mw',loss_pk, ...
        'loss_gwh',e_loss/1000,'loss_cost',loss_cost,'om',om,'npv',npv, ...
        'annual',annual,'usd_mwh',annual*1e6/(power_mw*o.load_factor*8760), ...
        'visual',T.visual,'row_m',T.row_m); %#ok<AGROW>
end
key = [~[opts.feasible]' [opts.npv]'];
[~, ord] = sortrows(key);
opts = opts(ord);
if o.print, print_options(opts, power_mw, length_km); end
end

function print_options(opts, p, L)
fprintf('\nTransmission options for %.0f MW over %.0f km\n', p, L);
fprintf('%-3s%-42s%3s%10s%9s%8s%9s%7s%4s  %s\n','#','technology','n','capex M$', ...
        'loss MW','GWh/yr','NPV M$','$/MWh','vis','note');
fprintf('%s\n', repmat('-',1,100));
for k = 1:numel(opts)
    x = opts(k); lab = x.label; if ~x.feasible, lab = [lab ' [X]']; end
    fprintf('%-3d%-42s%3d%10.0f%9.1f%8.1f%9.0f%7.2f%4d  %s\n', k, lab, x.circuits, ...
        x.capex, x.loss_peak_mw, x.loss_gwh, x.npv, x.usd_mwh, x.visual, x.note);
end
b = opts(find([opts.feasible], 1));
if ~isempty(b)
    fprintf('\n>> Recommended: %s x%d  (NPV %.0f M$, %.2f $/MWh)\n', b.label, b.circuits, b.npv, b.usd_mwh);
end
end
