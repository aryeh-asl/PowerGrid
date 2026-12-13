function [GP, info] = gp_subset(GP, buses, quiet)
%GP_SUBSET  Reduce a GP parameter struct to a chosen set of substations.
%
%   GP = GP_SUBSET(GP, {'HAD400','HAG400',...})     % keep these buses
%   [GP, info] = GP_SUBSET(GP, keep)                % keep: logical mask over GP.bus
%
%   Keeps the chosen buses and the in-service branches between them, then only
%   the connected part that contains the swing bus (or, if the swing bus was
%   removed, the part with the most generation - its largest generator becomes
%   the swing bus).  Buses cut off from it are dropped and listed in
%   info.dropped.  The AC load flow is then solved again for the reduced
%   network (gp_powerflow), so sources and voltages are consistent with it.
%
%   info: .kept, .dropped (bus names), .slack, .converged, .losses_MW, .slack_MW
%
%   Used by build_ee_grid_model('buses', ...) and by grid_gui.
if nargin < 3, quiet = false; end
nb = numel(GP.bus); nl = numel(GP.branch);
if islogical(buses) || isnumeric(buses)
    keep = false(nb, 1); keep(buses) = true;
else
    keep = ismember(GP.bus(:), buses(:));
end
if ~any(keep), error('gp_subset: no bus selected.'); end

% connected components of the kept buses over the kept in-service branches
on = GP.in_service(:) & keep(GP.from(:)) & keep(GP.to(:));
comp = zeros(nb, 1); c = 0;
for s = find(keep)'
    if comp(s), continue; end
    c = c + 1; q = s; comp(s) = c;
    while ~isempty(q)
        b = q(1); q(1) = [];
        e = on & (GP.from(:) == b | GP.to(:) == b);
        nbr = unique([GP.from(e); GP.to(e)]);
        nbr = nbr(comp(nbr) == 0 & keep(nbr));
        comp(nbr) = c; q = [q; nbr]; %#ok<AGROW>
    end
end
pg = max(GP.Pgen_MW(:) + GP.Pres_MW(:) + GP.Pstor_MW(:), 0);
s0 = find(strcmp(GP.bus, GP.slack), 1);
if ~isempty(s0) && keep(s0)
    cm = comp(s0);
else
    gsum = accumarray(comp(keep), pg(keep));   % generation per component
    [~, cm] = max(gsum);
end
keep2 = keep & comp == cm;
info.dropped = GP.bus(keep & ~keep2)';

% reduce every per-bus / per-branch field
bmap = zeros(nb, 1); bmap(keep2) = 1:nnz(keep2);
bon = on & keep2(GP.from(:)) & keep2(GP.to(:));
f = fieldnames(GP);
G = GP;
for k = 1:numel(f)
    x = GP.(f{k});
    if ischar(x) || isscalar(x) || ~isvector(x), continue; end
    if numel(x) == nb, G.(f{k}) = x(keep2);
    elseif numel(x) == nl, G.(f{k}) = x(bon); end
end
G.from = bmap(GP.from(bon)); G.to = bmap(GP.to(bon));
G.bus = GP.bus(keep2); G.branch = GP.branch(bon);
if isempty(s0) || ~keep2(s0)                  % new swing bus: largest generator
    idx = find(keep2); [~, j] = max(pg(idx));
    G.slack = GP.bus{idx(j)};
    G.has_src(strcmp(G.bus, G.slack)) = true;
end
G = gp_powerflow(G);
G.Pload_eff_MW = max(G.Pload_MW + max(-(G.Pgen_MW + G.Pres_MW + G.Pstor_MW), 0), 0.1);
G.subset = G.bus;
GP = G;

info.kept = GP.bus(:)';
info.slack = GP.slack;
info.converged = GP.converged;
info.losses_MW = GP.losses_MW;
info.slack_MW = GP.Psrc_MW(strcmp(GP.bus, GP.slack));
if ~quiet
    fprintf('Subset: %d buses, %d branches, swing %s (%.0f MW), load flow converged=%d, losses %.0f MW\n', ...
        numel(GP.bus), numel(GP.branch), GP.slack, info.slack_MW, GP.converged, GP.losses_MW);
    if ~isempty(info.dropped)
        fprintf('  dropped (not connected to the swing bus): %s\n', strjoin(info.dropped, ', '));
    end
end
end
