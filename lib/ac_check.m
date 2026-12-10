function a = ac_check(R, d, hour, varargin)
%AC_CHECK  Validate an OPF hour with a full AC power flow.
%   a = AC_CHECK(R, d, hour)  prints losses, voltage range and overloads.
S = opf_snapshot(R, d, hour);
net = R.net;
a = ac_powerflow(net, S.pgen, S.p_load, varargin{:});
fprintf('\nAC check - %s day, hour %d: converged=%d, losses %.0f MW (%.2f%% of demand)\n', ...
    R.day(d).season, hour, a.converged, a.losses_mw, 100*a.losses_mw/sum(S.p_load));
fprintf('  voltage range %.3f - %.3f pu\n', min(a.vm), max(a.vm));
lo = find(a.vm < 0.95 | a.vm > 1.05);
for k = lo', fprintf('  voltage violation: %-10s %.3f pu\n', net.bus(k).name, a.vm(k)); end
ov = find(a.loading > 1.0);
for k = ov', fprintf('  overload: %-22s %5.0f%%\n', net.branch(k).name, 100*a.loading(k)); end
if isempty(ov), fprintf('  no branch overloads\n'); end
end
