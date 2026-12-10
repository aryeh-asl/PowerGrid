function [inv, R] = optimize_storage(net, buses, varargin)
%OPTIMIZE_STORAGE  Let the optimiser choose WHERE and HOW MUCH storage to build.
%
%   [inv, R] = OPTIMIZE_STORAGE(net)                       % all buses
%   [inv, R] = OPTIMIZE_STORAGE(net, {'TLV','PETAH','ASHALIM','ARAVA'}, ...
%                  'cost_mw_yr', 90e3, 'duration_h', 4, 'co2_price', 50)
%
%   Co-optimises storage investment and hourly dispatch over three
%   representative days (one year).  Storage is built at a bus only if its
%   annual savings exceed its annualised cost.
%   Options: 'cost_mw_yr' ($/MW-yr, default 70e3 = 4 h battery at
%   ~150 $/kWh, 15 y, 7 %), 'duration_h' (4),
%   'max_mw' (per bus, default inf), 'eff' (0.88); others go to RUN_OPF.
if nargin < 2 || isempty(buses), buses = {net.bus.name}; end
S = struct('buses', {buses});
rest = {};
for k = 1:2:numel(varargin)
    if any(strcmp(varargin{k}, {'cost_mw_yr','duration_h','max_mw','eff'}))
        S.(varargin{k}) = varargin{k+1};
    else
        rest(end+1:end+2) = varargin(k:k+1); %#ok<AGROW>
    end
end
R = run_opf(net, 'seasons', {'summer','winter','spring'}, 'weights', [122 121 122], ...
            'invest_storage', S, rest{:});
inv = R.invest;
[mw, ord] = sort(inv.mw, 'descend');
fprintf('\nOptimal storage build-out (%.0f h duration, %.0f $/MW-yr):\n', get_dur(S), ...
        get_cost(S));
any_built = false;
for k = ord(mw > 1)
    fprintf('  %-11s %-34s %7.0f MW / %7.0f MWh\n', inv.buses{k}, ...
        net.bus(bus_idx(net, inv.buses{k})).label, inv.mw(k), inv.mwh(k));
    any_built = true;
end
if ~any_built, fprintf('  none - storage is not economic at this cost\n'); end
fprintf('  total %.0f MW / %.0f MWh, annual cost %.1f M$\n', sum(inv.mw), sum(inv.mwh), ...
        sum(inv.annual_cost)/1e6);
end

function c = get_cost(S)
if isfield(S, 'cost_mw_yr'), c = S.cost_mw_yr; else, c = 70e3; end
end

function d = get_dur(S)
if isfield(S, 'duration_h'), d = S.duration_h; else, d = 4; end
end
