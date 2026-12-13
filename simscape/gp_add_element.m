function GP = gp_add_element(GP, e)
%GP_ADD_ELEMENT  Add a new consumer / source / storage bus to a GP struct.
%
%   GP = gp_add_element(GP, e)
%
%   e.name    new bus name (letters, digits, _ ; must be new)
%   e.type    'load' | 'gen' | 'renew' | 'storage'
%   e.to      existing bus it is connected to (a line of the same voltage)
%   e.len_km  line length [km]
%   e.lat, e.lon  location (map)
%   e.P_MW    load / generation / storage power (storage: + discharge, - charge)
%   e.Q_MVAr  reactive load (type 'load')
%   e.Vset_pu voltage setpoint (sources / storage), default 1.01
%
%   The line takes the median per-km R, L, C of the existing lines of that
%   voltage.  Called by grid_settings('apply') for the elements added in grid_gui;
%   the load flow is solved afterwards (gp_powerflow) as for every other bus.
nm = char(e.name); to = char(e.to);
if isempty(regexp(nm, '^[A-Za-z][A-Za-z0-9_]{0,23}$', 'once'))
    error('gp_add_element: name ''%s'' - use letters, digits and _ (start with a letter).', nm);
end
if any(strcmpi(GP.bus, nm)), error('gp_add_element: bus %s already exists.', nm); end
t = find(strcmp(GP.bus, to), 1);
if isempty(t), error('gp_add_element: bus %s (connection of %s) not found.', to, nm); end
nb = numel(GP.bus);
if ~isfield(GP, 'lat') || numel(GP.lat) ~= nb
    [la, lo] = gp_coords(GP); GP.lat = la; GP.lon = lo;
end
P = fget(e, 'P_MW', 0); Q = fget(e, 'Q_MVAr', 0); vs = fget(e, 'Vset_pu', 1.01);
i = nb + 1;
GP.bus{i, 1} = nm;
GP.kv(i, 1) = GP.kv(t);
GP.Pload_MW(i, 1) = 0; GP.Qload_MVAr(i, 1) = 0; GP.shunt_MVAr(i, 1) = 0;
GP.Pgen_MW(i, 1) = 0; GP.Pres_MW(i, 1) = 0; GP.Pstor_MW(i, 1) = 0;
GP.Vset_pu(i, 1) = vs; GP.has_src(i, 1) = true;
switch lower(char(e.type))
    case 'load',    GP.Pload_MW(i) = max(P, 0); GP.Qload_MVAr(i) = max(Q, 0);
                    GP.has_src(i) = false; GP.Vset_pu(i) = 1;
    case 'gen',     GP.Pgen_MW(i) = P;
    case 'renew',   GP.Pres_MW(i) = P;
    case 'storage', GP.Pstor_MW(i) = P;
    otherwise, error('gp_add_element: type %s (load|gen|renew|storage).', char(e.type));
end
GP.lat(i, 1) = fget(e, 'lat', GP.lat(t) + 0.03);
GP.lon(i, 1) = fget(e, 'lon', GP.lon(t) + 0.03);
% the connecting line: typical per-km values of that voltage level
ln = ~GP.is_trafo(:) & GP.kv(GP.from(:)) == GP.kv(t);
if ~any(ln), ln = ~GP.is_trafo(:); end
k = numel(GP.branch) + 1;
GP.branch{k, 1} = [nm '-' to];
GP.from(k, 1) = i; GP.to(k, 1) = t;
GP.len_km(k, 1) = max(fget(e, 'len_km', 10), 0.1);
GP.R_ohm_km(k, 1) = median(GP.R_ohm_km(ln));
GP.L_H_km(k, 1) = median(GP.L_H_km(ln));
GP.C_F_km(k, 1) = median(GP.C_F_km(ln));
GP.Sn_MVA(k, 1) = 0; GP.R_pu(k, 1) = 0; GP.X_pu(k, 1) = 0;
GP.trip_s(k, 1) = 1e6; GP.in_service(k, 1) = true; GP.is_trafo(k, 1) = false;
if isfield(GP, 'tap'), GP = gp_tap_fields(GP); end      % new line: tap fields padded
end

function v = fget(e, f, d)
v = d;
if isfield(e, f) && ~isempty(e.(f)) && isfinite(double(e.(f))), v = double(e.(f)); end
end
