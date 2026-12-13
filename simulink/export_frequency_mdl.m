function export_frequency_mdl(FP, folder, name)
%EXPORT_FREQUENCY_MDL  Write the 3-area frequency model as a Simulink .mdl file.
%
%   EXPORT_FREQUENCY_MDL()                       % 2025 summer peak parameters
%   EXPORT_FREQUENCY_MDL(FP, folder, name)
%
%   Produces <folder>/<name>.mdl and the parameter script
%   <folder>/<name>_params.m.  The model's InitFcn runs the parameter
%   script, so: edit the script -> press Run.  Only standard Simulink
%   blocks are used.  Same equations as FREQ_SIM / BUILD_FREQUENCY_MODEL.
if nargin < 1 || isempty(FP), FP = freq_params(); end
if nargin < 2 || isempty(folder)
    folder = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'models');
end
if nargin < 3 || isempty(name), name = 'IsraelGridFrequency'; end
if ~exist(folder, 'dir'), mkdir(folder); end
write_params(fullfile(folder, [name '_params.m']), FP, name);

B = mdl_block('Gain', 'x', [0 0 1 1], []); B(1) = [];
Ln = mdl_line('a', 1, 'b', 1); Ln(1) = [];
    function add(varargin), B(end+1) = mdl_block(varargin{:}); end
    function ln(s, sp, d, dp), Ln(end+1) = mdl_line(s, sp, d, dp); end

A = {'N', 'C', 'S'};
for a = 1:3
    y = 40 + (a-1)*360; s = A{a}; ai = num2str(a);
    add('Step', ['dPL_' s], [20 y 50 y+30], [0 1], 'Time', 'FP.t_dist', 'Before', '0', ...
        'After', ['FP.dP_MW(' ai ')/FP.Sb_MW'], 'SampleTime', '0');
    add('Sum', ['Swing_' s], [200 y 220 y+100], [5 1], 'Inputs', '++---', 'IconShape', 'rectangular');
    add('Gain', ['invM_' s], [250 y+35 300 y+65], [1 1], 'Gain', ['1/(2*FP.H(' ai '))']);
    add('Integrator', ['w_' s], [330 y+35 360 y+65], [1 1], 'InitialCondition', '0');
    add('Gain', ['D_' s], [250 y+120 300 y+150], [1 1], 'Gain', ['FP.D(' ai ')']);
    add('Gain', ['Kgov_' s], [420 y+160 470 y+190], [1 1], 'Gain', ['FP.Kgov(' ai ')']);
    add('Sum', ['GovIn_' s], [500 y+155 520 y+195], [2 1], 'Inputs', '+-');
    add('TransferFcn', ['Gov_' s], [550 y+155 620 y+195], [1 1], 'Numerator', '[1]', 'Denominator', '[FP.Tg 1]');
    add('Sum', ['TurbErr_' s], [650 y+155 670 y+195], [2 1], 'Inputs', '+-');
    add('Gain', ['invTt_' s], [690 y+160 730 y+190], [1 1], 'Gain', '1/FP.Tt');
    add('Integrator', ['Pm_' s], [750 y+160 780 y+190], [1 1], 'InitialCondition', '0', ...
        'LimitOutput', 'on', 'UpperSaturationLimit', ['FP.Rmax(' ai ')'], 'LowerSaturationLimit', '-inf');
    add('Gain', ['Kb_' s], [420 y+235 480 y+265], [1 1], ...
        'Gain', ['-(FP.Pbess_MW(' ai ')/FP.Sb_MW)/(FP.bess_full_Hz/FP.f0)']);
    add('Saturate', ['BessLim_' s], [500 y+235 530 y+265], [1 1], ...
        'UpperLimit', ['FP.Pbess_MW(' ai ')/FP.Sb_MW'], 'LowerLimit', ['-FP.Pbess_MW(' ai ')/FP.Sb_MW']);
    add('TransferFcn', ['Bess_' s], [550 y+230 620 y+270], [1 1], 'Numerator', '[1]', 'Denominator', '[FP.Tb 1]');
    add('Gain', ['B_' s], [420 y+300 470 y+330], [1 1], 'Gain', ['FP.D(' ai ')+FP.Kgov(' ai ')']);
    add('Sum', ['ACE_' s], [500 y+295 520 y+335], [2 1], 'Inputs', '++');
    add('Gain', ['Ki_' s], [550 y+300 590 y+330], [1 1], 'Gain', '-FP.Ki');
    add('Integrator', ['u_' s], [610 y+300 640 y+330], [1 1], 'InitialCondition', '0');
    add('Sum', ['Ptie_' s], [120 y+60 140 y+100], [2 1], 'Inputs', pick(a, '++', '-+', '--'));

    ln(['Pm_' s], 1, ['Swing_' s], 1);   ln(['Bess_' s], 1, ['Swing_' s], 2);
    ln(['dPL_' s], 1, ['Swing_' s], 3);  ln(['Ptie_' s], 1, ['Swing_' s], 4);
    ln(['D_' s], 1, ['Swing_' s], 5);    ln(['Swing_' s], 1, ['invM_' s], 1);
    ln(['invM_' s], 1, ['w_' s], 1);     ln(['w_' s], 1, ['D_' s], 1);
    ln(['w_' s], 1, ['Kgov_' s], 1);     ln(['u_' s], 1, ['GovIn_' s], 1);
    ln(['Kgov_' s], 1, ['GovIn_' s], 2); ln(['GovIn_' s], 1, ['Gov_' s], 1);
    ln(['Gov_' s], 1, ['TurbErr_' s], 1); ln(['Pm_' s], 1, ['TurbErr_' s], 2);
    ln(['TurbErr_' s], 1, ['invTt_' s], 1); ln(['invTt_' s], 1, ['Pm_' s], 1);
    ln(['w_' s], 1, ['Kb_' s], 1);       ln(['Kb_' s], 1, ['BessLim_' s], 1);
    ln(['BessLim_' s], 1, ['Bess_' s], 1); ln(['Ptie_' s], 1, ['ACE_' s], 1);
    ln(['w_' s], 1, ['B_' s], 1);        ln(['B_' s], 1, ['ACE_' s], 2);
    ln(['ACE_' s], 1, ['Ki_' s], 1);     ln(['Ki_' s], 1, ['u_' s], 1);
end
P = {'12', 1, 2; '23', 2, 3; '13', 1, 3};
for p = 1:3
    y = 1120 + (p-1)*70; nm = P{p,1};
    add('Sum', ['dw_' nm], [820 y 840 y+40], [2 1], 'Inputs', '+-');
    add('Gain', ['T_' nm], [870 y+5 930 y+35], [1 1], 'Gain', ['2*pi*FP.f0*FP.T' nm]);
    add('Integrator', ['P_' nm], [960 y+5 990 y+35], [1 1], 'InitialCondition', '0');
    ln(['w_' A{P{p,2}}], 1, ['dw_' nm], 1); ln(['w_' A{P{p,3}}], 1, ['dw_' nm], 2);
    ln(['dw_' nm], 1, ['T_' nm], 1);        ln(['T_' nm], 1, ['P_' nm], 1);
end
ln('P_12', 1, 'Ptie_N', 1); ln('P_13', 1, 'Ptie_N', 2);
ln('P_12', 1, 'Ptie_C', 1); ln('P_23', 1, 'Ptie_C', 2);
ln('P_23', 1, 'Ptie_S', 1); ln('P_13', 1, 'Ptie_S', 2);

outs = {'Frequency [Hz]', 'w_', 'FP.f0', 'FP.f0', 'f_Hz'
        'Battery power [MW]', 'Bess_', 'FP.Sb_MW', '0', 'pbess_MW'
        'Governor power [MW]', 'Pm_', 'FP.Sb_MW', '0', 'pgov_MW'
        'Tie flows N-C C-S N-S [MW]', 'P_', 'FP.Sb_MW', '0', 'ptie_MW'};
for q = 1:size(outs,1)
    x = 1100; y = 60 + (q-1)*220; tag = outs{q,5};
    add('Mux', ['Mux_' tag], [x y x+5 y+90], [3 1], 'Inputs', '3');
    if q < 4
        for a = 1:3, ln([outs{q,2} A{a}], 1, ['Mux_' tag], a); end
    else
        ln('P_12', 1, ['Mux_' tag], 1); ln('P_23', 1, ['Mux_' tag], 2); ln('P_13', 1, ['Mux_' tag], 3);
    end
    add('Gain', ['Gain_' tag], [x+40 y+30 x+90 y+60], [1 1], 'Gain', outs{q,3});
    add('Bias', ['Bias_' tag], [x+110 y+30 x+150 y+60], [1 1], 'Bias', outs{q,4});
    add('Scope', outs{q,1}, [x+190 y+25 x+220 y+65], [1], 'NumInputPorts', '1');
    add('ToWorkspace', ['ToWs_' tag], [x+190 y+90 x+270 y+115], [1], ...
        'VariableName', tag, 'SaveFormat', 'Structure With Time');
    ln(['Mux_' tag], 1, ['Gain_' tag], 1); ln(['Gain_' tag], 1, ['Bias_' tag], 1);
    ln(['Bias_' tag], 1, outs{q,1}, 1);   ln(['Bias_' tag], 1, ['ToWs_' tag], 1);
end

pfile = [name '_params'];
mp = {'PreLoadFcn', sprintf(['try, %s; catch e, warning(''%s:params'', ' ...
          '''Parameters not loaded - run setup_powergrid first (%%s)'', e.message); end'], pfile, name), ...
      'InitFcn', pfile, ...
      'PostLoadFcn', sprintf(['try, set_param(bdroot, ''StopTime'', num2str(FP.t_end), ' ...
          '''Solver'', ''ode23t'', ''MaxStep'', ''0.01''); set_param(bdroot, ''Dirty'', ''off''); catch, end'])};
mdl_write(fullfile(folder, [name '.mdl']), name, B, Ln, mp);
fprintf('Wrote %s (%d blocks, %d connections)\n', fullfile(folder, [name '.mdl']), numel(B), numel(Ln));
end

function r = pick(i, varargin)
r = varargin{i};
end

function write_params(file, FP, name)
fid = fopen(file, 'w');
fprintf(fid, ['%%%s_PARAMS  Parameters of the %s Simulink model.\n' ...
    '%%   Edit the values below and press Run in Simulink (the model runs this\n' ...
    '%%   script in its InitFcn). Vectors are [North Center South].\n' ...
    '%%   Generated by PowerGrid export_frequency_mdl - regenerate with\n' ...
    '%%   FP = freq_params(net, R, d, hour); export_frequency_mdl(FP)\n\n'], upper(name), name);
rows = {
 'f0',           'nominal frequency [Hz]'
 't_end',        'simulation length [s]'
 'Sb_MW',        'system base = demand at the studied hour [MW]'
 'H',            'inertia constant [s] on Sb (thermal units 5 s + motors 0.5 s)'
 'D',            'load damping [pu P / pu f]'
 'Kgov',         'governor gain = online capacity / Sb / droop(5%)'
 'Rmax',         'upward spinning reserve [pu of Sb]'
 'Tg',           'governor time constant [s]'
 'Tt',           'turbine / reheat time constant [s]'
 'Pbess_MW',     'battery power available for fast frequency response [MW]'
 'bess_full_Hz', 'battery reaches full power at this frequency deviation [Hz]'
 'Tb',           'battery inverter response time [s]'
 'Ki',           'AGC integral gain'
 'T12',          'synchronising coefficient North-Center tie [pu/rad]'
 'T23',          'synchronising coefficient Center-South tie [pu/rad]'
 'T13',          'synchronising coefficient North-South tie [pu/rad]'
 'dP_MW',        'DISTURBANCE: generation lost (+) / load lost (-) per area [MW]'
 't_dist',       'disturbance time [s]'};
for k = 1:size(rows,1)
    fprintf(fid, 'FP.%-13s = %-30s %% %s\n', rows{k,1}, [mat2str(FP.(rows{k,1}), 5) ';'], rows{k,2});
end
fprintf(fid, '\n%% Examples:\n%%   FP.Pbess_MW = [0 500 0];   %% 500 MW battery in the centre\n');
fprintf(fid, '%%   FP.dP_MW    = [0 0 1000];  %% 1 GW of solar lost in the south\n');
fprintf(fid, '%%   FP.H        = FP.H/2;      %% half the inertia (more inverter-based generation)\n');
fclose(fid);
end
