function res = dc_powerflow(net, inj_mw)
%DC_POWERFLOW  Linear (lossless) DC power flow.
%   res = DC_POWERFLOW(net, inj_mw)
%   inj_mw: nb x 1 vector of net injections (generation - load) [MW],
%           ordered as net.bus. The mismatch is taken by net.slack.
%   res.theta_deg, res.flow_mw (per branch, 0 for out-of-service),
%   res.loading (|flow|/rate), res.slack_mw
nb = numel(net.bus);
[Bbus, Bf] = dc_matrices(net);
s = bus_idx(net, net.slack);
keep = setdiff(1:nb, s);
P = inj_mw(:) / net.baseMVA;
th = zeros(nb,1);
th(keep) = Bbus(keep,keep) \ P(keep);
res.theta_deg = th * 180/pi;
res.flow_mw = full(Bf * th) * net.baseMVA;
res.loading = abs(res.flow_mw) ./ [net.branch.rate]';
res.slack_mw = full(Bbus(s,:) * th) * net.baseMVA;   % net injection at the slack
end
