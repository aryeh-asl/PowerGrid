function T = tech_catalog(key)
%TECH_CATALOG  Transmission technology catalogue.
%   T = TECH_CATALOG()      returns a struct array of all technologies.
%   T = TECH_CATALOG(key)   returns one technology, e.g. 'ohl400'.
%
%   Fields:
%     key, label, kind ('ohl' | 'cable' | 'hvdc_ohl' | 'hvdc_cable'),
%     v_kv        line-to-line voltage (AC) or pole voltage (DC)
%     rating_mva  thermal rating per circuit (AC) / per bipole (DC)
%     r_ohm_km    resistance per phase (AC) / per pole (DC) [ohm/km]
%     x_ohm_km    series reactance [ohm/km]           (AC only)
%     b_us_km     shunt susceptance [uS/km]           (AC only)
%     cost_musd_km  line cost per circuit-km [M$]
%     fixed_musd    terminal cost per circuit (bays / converter pair) [M$]
%     conv_loss     converter losses, both ends, fraction of P (HVDC)
%     max_len_km    practical length limit w/o intermediate compensation
%     row_m         right-of-way width [m]
%     visual        visual / land-use impact 1 (low) .. 5 (high)
%     om_frac       yearly O&M as fraction of capex
%
%   Costs are indicative international benchmarks (USD 2024); edit them to
%   match local (IEC / Noga) data.

c = {
% key          label                                     kind         kV   MVA   R      X     B     M$/km fixed  convL  maxL  ROW vis
 'ohl161',    '161 kV AC overhead line',                 'ohl',       161, 280, 0.065, 0.40, 2.85, 0.55,  6,    0,     inf,  40, 4
 'ohl400',    '400 kV AC overhead line',                 'ohl',       400,1500, 0.025, 0.31, 3.70, 1.40, 20,    0,     inf,  60, 5
 'cable161',  '161 kV AC underground cable (XLPE)',      'cable',     161, 250, 0.030, 0.12, 78.0, 2.80,  8,    0,     60,    8, 1
 'cable400',  '400 kV AC underground cable (XLPE)',      'cable',     400,1000, 0.012, 0.12, 63.0, 7.50, 30,    0,     50,   12, 1
 'hvdc_ohl',  '+/-500 kV HVDC VSC overhead line',        'hvdc_ohl',  500,2000, 0.012, 0,    0,    0.95, 440,   0.016, inf,  50, 4
 'hvdc_cable','+/-320 kV HVDC VSC cable (land/subsea)',  'hvdc_cable',320,1000, 0.015, 0,    0,    2.20, 280,   0.018, inf,   8, 1
};
f = {'key','label','kind','v_kv','rating_mva','r_ohm_km','x_ohm_km','b_us_km', ...
     'cost_musd_km','fixed_musd','conv_loss','max_len_km','row_m','visual'};
T = cell2struct(c, f, 2);
for k = 1:numel(T)
    T(k).om_frac = 0.015;
    T(k).is_dc = strncmp(T(k).kind, 'hvdc', 4);
end
if nargin > 0
    k = find(strcmp({T.key}, key));
    if isempty(k)
        error('tech_catalog:unknown', 'Unknown technology "%s". Options: %s', key, ...
              strjoin({T.key}, ', '));
    end
    T = T(k);
end
end
