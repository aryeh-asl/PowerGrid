function FP = freq_params(net, R, d, hour)
%FREQ_PARAMS  Parameters of the 3-area (North / Center / South) frequency model.
%
%   FP = FREQ_PARAMS()                    % Israel 2025, summer day, 20:00 (OPF)
%   FP = FREQ_PARAMS(net, R, d, hour)     % from any OPF snapshot
%
%   Derives from the network and dispatch:
%     Sb_MW    system base = total demand at that hour
%     H        inertia constant of each area [s] on Sb: synchronous thermal
%              units (5 s) + motor load (0.5 s); solar/batteries add none
%     Rmax     upward spinning reserve per area [pu of Sb]: headroom of
%              online units, at least 8 % of their capacity
%     D        load damping (pu P / pu f) per area
%     Kgov     primary (governor) gain per area = online capacity/Sb/droop
%     T12/T23/T13  synchronising coefficients of the inter-area ties
%              [pu P / rad] from the inter-region 400/161 kV branches
%     Pbess_MW battery power per area available for fast frequency response
%   plus time constants and an example disturbance (trip of the largest
%   unit, 575 MW at Orot Rabin in the North, at t = 1 s).
%
%   All fields can be edited before calling FREQ_SIM or
%   BUILD_FREQUENCY_MODEL (or later in the Simulink mask dialog).
if nargin < 1 || isempty(net)
    net = israel_grid('2025'); R = run_opf(net, 'seasons', {'summer'}); d = 1; hour = 20;
end
areas = {'north', 'center', 'south'};
FP.areas = areas;
FP.f0 = net.freq;
S = opf_snapshot(R, d, hour);
reg = {net.bus.region};
FP.Sb_MW = sum(S.p_load);
gen = net.gen([net.gen.inservice]);
gp = R.day(d).pg(:, hour);
H_unit = 5.0;        % s, typical thermal units on own rating
H_load = 0.5;        % s, inertia of directly connected motors, on load MW
res_frac = 0.08;     % minimum spinning reserve kept on online units (8 %)
loading = 0.80;      % online units assumed loaded to 80 % -> online capacity
droop = 0.05;
for a = 1:3
    inA = strcmp(reg, areas{a});
    FP.load_MW(a) = sum(S.p_load(inA));
    th = false(numel(gen),1); online = 0;
    for k = 1:numel(gen)
        if ~any(strcmp(gen(k).profile, {'solar','wind'})) && ...
           strcmp(net.bus(bus_idx(net, gen(k).bus)).region, areas{a}) && gp(k) > 1
            th(k) = true;
            online = online + min(gen(k).pmax, gp(k)/loading);
        end
    end
    FP.online_MW(a) = online;
    FP.H(a) = (H_unit * online + H_load * FP.load_MW(a)) / FP.Sb_MW;
    FP.D(a) = 1.5 * FP.load_MW(a) / FP.Sb_MW;      % 1.5 %/% load damping
    FP.Kgov(a) = online / FP.Sb_MW / droop;
    FP.Rmax(a) = max(online - sum(gp(th)), res_frac*online) / FP.Sb_MW;
    st = net.stor([net.stor.inservice] & strcmp({net.stor.kind}, 'battery'));
    pb = 0;
    for k = 1:numel(st)
        if strcmp(net.bus(bus_idx(net, st(k).bus)).region, areas{a}), pb = pb + st(k).p; end
    end
    FP.Pbess_MW(a) = pb;
end
% synchronising coefficients from inter-area AC branches (sum of 1/x)
pairs = [1 2; 2 3; 1 3];
f = bus_idx(net, {net.branch.from}); t = bus_idx(net, {net.branch.to});
for p = 1:3
    i = areas{pairs(p,1)}; j = areas{pairs(p,2)};
    m = [net.branch.inservice]' & ((strcmp(reg(f), i) & strcmp(reg(t), j))' | ...
                                   (strcmp(reg(f), j) & strcmp(reg(t), i))');
    Tmw = sum(1 ./ [net.branch(m).x]) * net.baseMVA;   % MW per rad
    FP.(sprintf('T%d%d', pairs(p,1), pairs(p,2))) = Tmw / FP.Sb_MW;
end
FP.Tg = 0.3;          % governor time constant [s]
FP.Tt = 6.0;          % turbine / reheat time constant [s]
FP.Tb = 0.15;         % battery inverter response [s]
FP.bess_full_Hz = 0.2;% battery reaches full power at this deviation
FP.Ki = 0.05;         % AGC integral gain
FP.dP_MW = [575 0 0]; % disturbance per area (+ = generation lost / load added)
FP.t_dist = 1.0;      % disturbance time [s]
FP.t_end = 60;        % simulation length [s]
end
