function net = israel_grid(scenario, varargin)
%ISRAEL_GRID  Simplified model of the Israeli transmission grid (400/161 kV).
%
%   net = ISRAEL_GRID()                 % scenario '2025'
%   net = ISRAEL_GRID('2030')
%   net = ISRAEL_GRID('2025', 'solar_mw', 10000, 'peak_mw', 18500)
%
%   Options (override the scenario): peak_mw, solar_mw, wind_mw,
%   coal (true/false), batteries (true/false).
%
%   Scenarios
%     '2025'  ~today: coal at Orot Rabin & Rutenberg, ~6.5 GW solar,
%             ~17 GW summer peak, pumped storage Gilboa + Kokhav HaYarden.
%     '2030'  coal phased out (gas conversion + new CCGT), ~15 GW solar,
%             ~2.5 GW / 10 GWh batteries, ~20 GW peak.
%
%   IMPORTANT: approximate, educational model compiled from public
%   information (approximate plant capacities, population-based demand
%   shares, schematic transmission corridors). It is NOT the official
%   Noga / IEC network model; calibrate before engineering use.

if nargin < 1 || isempty(scenario), scenario = '2025'; end
switch scenario
    case '2025', p = struct('peak_mw',17000,'solar_mw',6500, 'wind_mw',350,'coal',true, 'batteries',false);
    case '2030', p = struct('peak_mw',20000,'solar_mw',15000,'wind_mw',800,'coal',false,'batteries',true);
    otherwise, error('israel_grid: unknown scenario "%s" (use ''2025'' or ''2030'')', scenario);
end
for k = 1:2:numel(varargin)
    if ~isfield(p, varargin{k}), error('israel_grid: unknown option "%s"', varargin{k}); end
    p.(varargin{k}) = varargin{k+1};
end

net = new_network(['Israel ' scenario], 100);
net.slack = 'HAD400';
net.scenario = p;

% ------------------------------------------------------------------ buses
% name        kV   lat     lon     region    label
B = {
 'HAD400',   400, 32.472, 34.885, 'north',  'Orot Rabin (Hadera) 400'
 'HAG400',   400, 32.640, 35.080, 'north',  'Hagit 400'
 'TAV400',   400, 32.680, 35.360, 'north',  'Alon Tavor 400'
 'KES400',   400, 32.110, 34.960, 'center', 'Kesem (Rosh HaAyin) 400'
 'GEZ400',   400, 31.880, 34.920, 'center', 'Gezer 400'
 'ASD400',   400, 31.830, 34.655, 'south',  'Eshkol (Ashdod) 400'
 'RUT400',   400, 31.625, 34.540, 'south',  'Rutenberg (Ashkelon) 400'
 'TZF400',   400, 31.610, 34.770, 'south',  'Tzafit (Kiryat Gat) 400'
 'RHV400',   400, 31.140, 34.800, 'south',  'Ramat Hovav 400'
 'HAD161',   161, 32.462, 34.900, 'north',  'Hadera 161'
 'HAG161',   161, 32.650, 35.090, 'north',  'Hagit / Yokneam 161'
 'TAV161',   161, 32.690, 35.340, 'north',  'Nazareth / Tavor 161'
 'HAIFA',    161, 32.800, 35.020, 'north',  'Haifa & Krayot'
 'GALIL',    161, 32.920, 35.300, 'north',  'Galilee (Karmiel)'
 'GOLAN',    161, 33.000, 35.680, 'north',  'Golan / Kinneret'
 'KOKHAV',   161, 32.590, 35.520, 'north',  'Beit Shean / Kokhav HaYarden'
 'AFULA',    161, 32.580, 35.300, 'north',  'Jezreel (Afula) / Gilboa'
 'NETANYA',  161, 32.320, 34.870, 'center', 'Netanya / Sharon'
 'HERZLIYA', 161, 32.165, 34.830, 'center', 'Herzliya / Raanana'
 'TLV',      161, 32.100, 34.790, 'center', 'Tel Aviv (Reading)'
 'PETAH',    161, 32.090, 34.880, 'center', 'Petah Tikva / Bnei Brak'
 'HOLON',    161, 32.000, 34.780, 'center', 'Holon / Bat Yam / Rishon'
 'KES161',   161, 32.100, 34.950, 'center', 'Rosh HaAyin / Kfar Saba'
 'GEZ161',   161, 31.900, 34.900, 'center', 'Ramla / Lod'
 'MODIIN',   161, 31.900, 35.010, 'center', 'Modiin'
 'JERUSALEM',161, 31.780, 35.200, 'center', 'Jerusalem'
 'BSHEMESH', 161, 31.750, 34.990, 'center', 'Beit Shemesh'
 'SHOMRON',  161, 32.100, 35.180, 'center', 'Samaria'
 'JUDEA',    161, 31.530, 35.100, 'center', 'Judea (Hebron area)'
 'REHOVOT',  161, 31.890, 34.810, 'center', 'Rehovot / Ness Ziona'
 'ASD161',   161, 31.800, 34.650, 'south',  'Ashdod'
 'RUT161',   161, 31.660, 34.570, 'south',  'Ashkelon'
 'TZF161',   161, 31.610, 34.760, 'south',  'Kiryat Gat'
 'SDEROT',   161, 31.450, 34.600, 'south',  'Sderot / Netivot / W. Negev'
 'BEERSHEVA',161, 31.250, 34.790, 'south',  'Beer Sheva'
 'RHV161',   161, 31.130, 34.810, 'south',  'Ramat Hovav 161'
 'ROTEM',    161, 31.060, 35.150, 'south',  'Mishor Rotem / Dimona / Dead Sea'
 'ASHALIM',  161, 30.960, 34.700, 'south',  'Ashalim solar zone'
 'ARAVA',    161, 30.500, 35.170, 'south',  'Arava solar zone'
 'EILAT',    161, 29.560, 34.950, 'south',  'Eilat'
};
for k = 1:size(B,1)
    net = net_add(net,'bus','name',B{k,1},'kv',B{k,2},'lat',B{k,3},'lon',B{k,4}, ...
                  'region',B{k,5},'label',B{k,6});
end

% ------------------------------------------------------------------ lines
% from, to, length [km], circuits
% Each corridor aggregates the parallel 161 kV circuits of a region; circuit
% counts were calibrated so that the 2025 system is secure at peak.
L400 = {
 'HAD400','HAG400',28,2;  'HAG400','TAV400',30,1;  'HAD400','KES400',45,2
 'TAV400','KES400',75,1;  'KES400','GEZ400',30,2;  'GEZ400','ASD400',32,2
 'ASD400','RUT400',25,2;  'RUT400','TZF400',25,2;  'GEZ400','TZF400',35,1
 'TZF400','RHV400',60,2
};
L161 = {
 % north
 'HAIFA','HAG161',20,4;   'HAIFA','GALIL',30,2;    'HAIFA','HAD161',45,1
 'GALIL','GOLAN',40,2;    'GALIL','TAV161',35,2;   'GOLAN','KOKHAV',45,1
 'KOKHAV','AFULA',30,2;   'AFULA','TAV161',15,3;   'AFULA','HAG161',25,2
 'HAG161','HAD161',30,1;  'HAD161','NETANYA',20,5
 % center
 'NETANYA','HERZLIYA',18,2; 'HERZLIYA','TLV',12,2;  'HERZLIYA','KES161',15,4
 'TLV','PETAH',10,3;      'TLV','HOLON',10,2;      'PETAH','KES161',10,5
 'PETAH','GEZ161',20,2;   'HOLON','REHOVOT',15,4;  'HOLON','GEZ161',20,3
 'KES161','SHOMRON',25,3; 'GEZ161','MODIIN',15,5;  'MODIIN','JERUSALEM',30,3
 'GEZ161','BSHEMESH',25,2; 'BSHEMESH','JERUSALEM',25,2; 'JERUSALEM','JUDEA',25,3
 'SHOMRON','JERUSALEM',45,1; 'REHOVOT','ASD161',20,5; 'REHOVOT','GEZ161',15,2
 % south
 'ASD161','RUT161',25,2;  'RUT161','SDEROT',20,2;  'RUT161','TZF161',25,1
 'TZF161','BSHEMESH',35,3; 'TZF161','BEERSHEVA',45,1; 'SDEROT','BEERSHEVA',40,1
 'JUDEA','BEERSHEVA',50,2; 'BEERSHEVA','RHV161',12,4; 'RHV161','ROTEM',30,2
 'RHV161','ASHALIM',25,4; 'ROTEM','ARAVA',90,3;    'ARAVA','EILAT',120,1
 'ROTEM','JUDEA',45,3
};
% reactive support (capacitor banks) at weak 161 kV load centres [MVAr]
SH = {'JERUSALEM',250; 'JUDEA',150; 'SHOMRON',80; 'BSHEMESH',60; 'EILAT',40; 'GALIL',60};
for k = 1:size(SH,1), net.bus(bus_idx(net, SH{k,1})).shunt_mvar = SH{k,2}; end

net = add_lines(net, L400, 'ohl400');
net = add_lines(net, L161, 'ohl161');

% 400/161 kV transformers: HV bus, LV bus, number of 500 MVA units (x=13%)
TR = {'HAD400','HAD161',4; 'HAG400','HAG161',4; 'TAV400','TAV161',3; 'KES400','KES161',7
      'GEZ400','GEZ161',7; 'ASD400','ASD161',4; 'RUT400','RUT161',3; 'TZF400','TZF161',2
      'RHV400','RHV161',3};
for k = 1:size(TR,1)
    n = TR{k,3};
    x = 0.13 * net.baseMVA / 500 / n;
    net = net_add(net,'branch','name',['T-' TR{k,1}],'from',TR{k,1},'to',TR{k,2}, ...
                  'r',x/40,'x',x,'b',0,'rate',500*n,'kind','trafo');
end

% ------------------------------------------------------------------ loads
LW = {'HAIFA',1100;'GALIL',650;'GOLAN',300;'KOKHAV',150;'AFULA',550;'HAG161',350
      'TAV161',450;'HAD161',600;'NETANYA',800;'HERZLIYA',900;'TLV',1600;'PETAH',1000
      'HOLON',1100;'KES161',700;'GEZ161',650;'MODIIN',450;'JERUSALEM',1300
      'BSHEMESH',350;'SHOMRON',500;'JUDEA',650;'REHOVOT',700;'ASD161',650
      'RUT161',450;'TZF161',350;'SDEROT',300;'BEERSHEVA',650;'RHV161',250
      'ROTEM',350;'ASHALIM',80;'ARAVA',100;'EILAT',230};
w = sum([LW{:,2}]);
for k = 1:size(LW,1)
    net = net_add(net,'load','name',['L-' LW{k,1}],'bus',LW{k,1}, ...
                  'p',round(10*p.peak_mw*LW{k,2}/w)/10);
end

% --------------------------------------------------------- thermal plants
% name, bus, MW, fuel, $/MWh, tCO2/MWh, pmin fraction, scenario ('' = both)
TH = {
 'Orot Rabin coal 1-4',  'HAD400',1440,'coal',      32,0.95,0.4,'coal'
 'Orot Rabin coal 5-6',  'HAD400',1150,'coal',      30,0.92,0.4,'coal'
 'Orot Rabin CCGT',      'HAD400',1260,'gas',       50,0.36,0.0,'nocoal'
 'Orot Rabin 5-6 (gas)', 'HAD400',1150,'gas',       62,0.50,0.0,'nocoal'
 'Rutenberg coal',       'RUT400',2200,'coal',      31,0.92,0.4,'coal'
 'Rutenberg (gas conv.)','RUT400',2200,'gas',       62,0.50,0.0,'nocoal'
 'Eshkol',               'ASD400',1600,'gas',       55,0.40,0.0,''
 'Reading',              'TLV',    450,'gas',       65,0.45,0.0,''
 'Haifa',                'HAIFA',  500,'gas',       62,0.42,0.0,''
 'Hagit CCGT',           'HAG400',1000,'gas',       54,0.37,0.0,''
 'Hagit peakers',        'HAG161', 400,'gas_peaker',110,0.55,0.0,''
 'Gezer CCGT',           'GEZ400',1300,'gas',       55,0.37,0.0,''
 'Gezer peakers',        'GEZ161', 300,'gas_peaker',112,0.55,0.0,''
 'Alon Tavor CCGT',      'TAV400', 700,'gas',       56,0.38,0.0,''
 'Alon Tavor peakers',   'TAV161', 300,'gas_peaker',112,0.55,0.0,''
 'Ramat Hovav CCGT',     'RHV400', 700,'gas',       56,0.38,0.0,''
 'Ramat Hovav peakers',  'RHV161', 400,'gas_peaker',115,0.55,0.0,''
 'Tzafit peakers',       'TZF161', 450,'gas_peaker',110,0.55,0.0,''
 'Dorad',                'RUT400', 840,'gas',       52,0.36,0.0,''
 'OPC Rotem',            'ROTEM',  440,'gas',       52,0.36,0.0,''
 'OPC Hadera',           'HAD161', 140,'gas',       58,0.40,0.0,''
 'OPC Kesem',            'KES161', 610,'gas',       52,0.36,0.0,''
 'Eilat backup',         'EILAT',  100,'gas_peaker',160,0.70,0.0,''
 'Dalia Power',          'TZF400', 870,'gas',       51,0.36,0.0,''
 'OPC Tzomet',           'TZF161', 396,'gas_peaker', 95,0.50,0.0,''
 'Cogeneration Haifa Bay','HAIFA', 300,'gas',       60,0.40,0.0,''
 'Cogeneration Dead Sea','ROTEM',  300,'gas',       60,0.40,0.0,''
 'Sorek 2 CCGT (new)',   'REHOVOT',870,'gas',       49,0.35,0.0,'nocoal'
 'Hagit East CCGT (new)','HAG400', 800,'gas',       49,0.35,0.0,'nocoal'
};
for k = 1:size(TH,1)
    s = TH{k,8};
    if (strcmp(s,'coal') && ~p.coal) || (strcmp(s,'nocoal') && p.coal), continue; end
    ramp = inf;
    if strcmp(TH{k,4},'coal'), ramp = 0.15*TH{k,3}; end
    net = net_add(net,'gen','name',TH{k,1},'bus',TH{k,2},'pmax',TH{k,3}, ...
        'pmin',TH{k,7}*TH{k,3},'fuel',TH{k,4},'cost',TH{k,5},'co2',TH{k,6},'ramp',ramp);
end

% -------------------------------------------------------------- renewables
SW = {'ASHALIM',1200;'ARAVA',900;'ROTEM',600;'RHV161',300;'BEERSHEVA',400
      'SDEROT',350;'TZF161',300;'JUDEA',150;'TLV',250;'HOLON',250;'PETAH',200
      'REHOVOT',300;'GEZ161',300;'GALIL',300;'GOLAN',250;'AFULA',450;'HAD161',200
      'HAIFA',150;'KOKHAV',250;'EILAT',100};
w = sum([SW{:,2}]);
for k = 1:size(SW,1)
    net = net_add(net,'gen','name',['PV-' SW{k,1}],'bus',SW{k,1}, ...
        'pmax',round(10*p.solar_mw*SW{k,2}/w)/10,'fuel','solar','cost',0,'co2',0,'profile','solar');
end
net = net_add(net,'gen','name','Wind-Golan','bus','GOLAN','pmax',p.wind_mw, ...
              'fuel','wind','cost',0,'co2',0,'profile','wind');

% ------------------------------------------------------------------ storage
net = net_add(net,'stor','name','PSH Gilboa','bus','AFULA','p',300,'e',1650, ...
              'eff',0.78,'kind','pumped_hydro');
net = net_add(net,'stor','name','PSH Kokhav HaYarden','bus','KOKHAV','p',344,'e',1900, ...
              'eff',0.78,'kind','pumped_hydro');
if p.batteries
    BS = {'ASHALIM',700;'ARAVA',500;'ROTEM',400;'BEERSHEVA',300;'SDEROT',200;'AFULA',200;'GOLAN',200};
    for k = 1:size(BS,1)
        net = net_add(net,'stor','name',['BESS ' BS{k,1}],'bus',BS{k,1}, ...
                      'p',BS{k,2},'e',4*BS{k,2},'eff',0.88);
    end
end
end

function net = add_lines(net, L, tech)
for k = 1:size(L,1)
    [r,x,b,rate] = branch_params(tech, L{k,3}, L{k,4}, net.baseMVA);
    net = net_add(net,'branch','name',[L{k,1} '-' L{k,2}],'from',L{k,1},'to',L{k,2}, ...
        'r',r,'x',x,'b',b,'rate',rate,'len',L{k,3},'kind','line','tech',tech);
end
end
