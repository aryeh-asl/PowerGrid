function GP = gp_tap_fields(GP)
%GP_TAP_FIELDS  Make sure GP has the transformer tap fields, one per branch.
%   GP.tap        turns ratio of the from side, pu of nominal (1 = nominal).
%                 The to-side voltage goes roughly as V_from / tap, so a tap
%                 below 1 raises the secondary voltage.
%   GP.tap_vset   target voltage of the to bus [pu]; NaN = fixed tap (manual).
%                 With a target, gp_powerflow moves the tap (on-load tap changer).
%   GP.tap_step   tap step [pu]        (default 0.0125 = 1.25 %)
%   GP.tap_range  +- range of the tap  (default 0.10)
%   Missing fields / entries (e.g. branches added later) get the defaults.
nl = numel(GP.branch);
def = {'tap', 1; 'tap_vset', NaN; 'tap_step', 0.0125; 'tap_range', 0.10};
for k = 1:size(def, 1)
    f = def{k, 1};
    if ~isfield(GP, f), GP.(f) = repmat(def{k, 2}, nl, 1); end
    x = GP.(f)(:);
    if numel(x) < nl, x(end+1:nl, 1) = def{k, 2}; end
    GP.(f) = x(1:nl);
end
GP.tap(~isfinite(GP.tap) | GP.tap <= 0) = 1;
end
