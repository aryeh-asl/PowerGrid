function d = element_defaults(kind)
%ELEMENT_DEFAULTS  Default field values of each network element type.
switch kind
    case 'bus'     % voltage level, coordinates, region, readable label
        d = struct('name','', 'kv',161, 'lat',0, 'lon',0, 'region','', 'label','', ...
                   'shunt_mvar',0);   % capacitor bank (+) / reactor (-) at 1 pu
    case 'branch'  % AC line / cable / transformer, pi-model in pu on baseMVA
        d = struct('name','', 'from','', 'to','', 'r',0, 'x',0.01, 'b',0, ...
                   'rate',9999, 'len',0, 'kind','line', 'tech','', 'tap',1, 'inservice',true);
    case 'hvdc'    % controllable point-to-point HVDC link
        d = struct('name','', 'from','', 'to','', 'pmax',1000, 'loss',0.03, ...
                   'len',0, 'tech','', 'inservice',true);
    case 'gen'     % generator; renewables have profile 'solar'/'wind'
        d = struct('name','', 'bus','', 'pmax',100, 'pmin',0, 'fuel','gas', ...
                   'cost',60, 'co2',0.4, 'profile','', 'ramp',inf, 'inservice',true);
    case 'load'    % peak demand [MW], power factor, profile name
        d = struct('name','', 'bus','', 'p',0, 'pf',0.95, 'profile','load');
    case 'stor'    % storage: power [MW], energy [MWh], round-trip efficiency
        d = struct('name','', 'bus','', 'p',100, 'e',400, 'eff',0.88, 'soc0',0.5, ...
                   'kind','battery', 'inservice',true);
    otherwise
        error('element_defaults:kind', 'unknown element type "%s"', kind);
end
end
