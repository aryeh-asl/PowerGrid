function mdl = build_frequency_model(FP, varargin)
%BUILD_FREQUENCY_MODEL  Simulink model of Israel grid frequency dynamics (3 areas).
%
%   build_frequency_model                    % parameters: 2025 summer peak
%   build_frequency_model(FP)                % FP from FREQ_PARAMS (edit first)
%   build_frequency_model(FP, 'name', 'MyModel', 'open', true, 'simulate', true)
%
%   Creates a Simulink model (standard Simulink blocks only - no toolbox
%   needed) of the North / Center / South areas connected by tie lines:
%   swing equation with inertia and load damping, governor + turbine with
%   spinning-reserve limit, battery fast frequency response, AGC and
%   synchronising tie lines.  Same equations as FREQ_SIM.
%
%   *** Changing parameters ***  Double-click the block
%   "Israel Grid - 3-area frequency model" and edit any field (inertia,
%   droop, battery MW per area, disturbance size / area / time, ...),
%   then press Run.  Vectors are [North Center South].
%   Scopes inside the block show frequency, tie flows, battery and governor
%   power; results are also logged to the workspace (f_Hz, ptie_MW,
%   pbess_MW, pgov_MW).
%
%   Example: effect of 500 MW batteries in the centre on a 1 GW trip in the south
%     FP = freq_params();  FP.Pbess_MW = [0 500 0];  FP.dP_MW = [0 0 1000];
%     build_frequency_model(FP, 'simulate', true);
o = struct('name', 'IsraelGridFrequency', 'open', true, 'simulate', false, 'save', true);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
if ~exist('israel_grid', 'file')
    run(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'setup_powergrid.m'));
end
if nargin < 1 || isempty(FP), FP = freq_params(); end

mdl = o.name;
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl);
set_param(mdl, 'StopTime', num2str(FP.t_end), 'Solver', 'ode23t', 'MaxStep', '0.01');
sub = [mdl '/Israel Grid - 3-area frequency model'];
add_block('simulink/Ports & Subsystems/Subsystem', sub, 'Position', [100 80 360 220]);
% empty the default subsystem contents
delete_line(sub, 'In1/1', 'Out1/1');
delete_block([sub '/In1']); delete_block([sub '/Out1']);

A = {'N', 'C', 'S'};
L = 'simulink/';
for a = 1:3
    y = 60 + (a-1)*330; s = A{a}; ai = num2str(a);
    blk(sub, ['dPL_' s], [L 'Sources/Step'], [20 y 50 y+30], 'Time', 't_dist', ...
        'Before', '0', 'After', ['dP_MW(' ai ')/Sb_MW'], 'SampleTime', '0');
    blk(sub, ['Swing_' s], [L 'Math Operations/Sum'], [200 y 220 y+100], 'Inputs', '++---', ...
        'IconShape', 'rectangular');
    blk(sub, ['invM_' s], [L 'Math Operations/Gain'], [250 y+35 290 y+65], 'Gain', ['1/(2*H(' ai '))']);
    blk(sub, ['w_' s], [L 'Continuous/Integrator'], [320 y+35 350 y+65]);
    blk(sub, ['D_' s], [L 'Math Operations/Gain'], [250 y+110 290 y+140], 'Gain', ['D(' ai ')'], ...
        'Orientation', 'left');
    % governor + turbine with reserve limit
    blk(sub, ['Kgov_' s], [L 'Math Operations/Gain'], [420 y+150 460 y+180], 'Gain', ['Kgov(' ai ')']);
    blk(sub, ['GovIn_' s], [L 'Math Operations/Sum'], [490 y+150 510 y+190], 'Inputs', '+-');
    blk(sub, ['Gov_' s], [L 'Continuous/Transfer Fcn'], [540 y+150 600 y+190], ...
        'Numerator', '1', 'Denominator', '[Tg 1]');
    blk(sub, ['TurbErr_' s], [L 'Math Operations/Sum'], [630 y+150 650 y+190], 'Inputs', '+-');
    blk(sub, ['invTt_' s], [L 'Math Operations/Gain'], [670 y+155 700 y+185], 'Gain', '1/Tt');
    blk(sub, ['Pm_' s], [L 'Continuous/Integrator'], [720 y+155 750 y+185], 'LimitOutput', 'on', ...
        'UpperSaturationLimit', ['Rmax(' ai ')'], 'LowerSaturationLimit', '-inf');
    % battery fast frequency response
    blk(sub, ['Kb_' s], [L 'Math Operations/Gain'], [420 y+230 470 y+260], ...
        'Gain', ['-(Pbess_MW(' ai ')/Sb_MW)/(bess_full_Hz/f0)']);
    blk(sub, ['BessLim_' s], [L 'Discontinuities/Saturation'], [490 y+230 520 y+260], ...
        'UpperLimit', ['Pbess_MW(' ai ')/Sb_MW'], 'LowerLimit', ['-Pbess_MW(' ai ')/Sb_MW']);
    blk(sub, ['Bess_' s], [L 'Continuous/Transfer Fcn'], [540 y+225 600 y+265], ...
        'Numerator', '1', 'Denominator', '[Tb 1]');
    % AGC
    blk(sub, ['B_' s], [L 'Math Operations/Gain'], [420 y+290 460 y+320], 'Gain', ['D(' ai ')+Kgov(' ai ')']);
    blk(sub, ['ACE_' s], [L 'Math Operations/Sum'], [490 y+285 510 y+325], 'Inputs', '++');
    blk(sub, ['Ki_' s], [L 'Math Operations/Gain'], [540 y+290 580 y+320], 'Gain', '-Ki');
    blk(sub, ['u_' s], [L 'Continuous/Integrator'], [600 y+290 630 y+320]);
    blk(sub, ['Ptie_' s], [L 'Math Operations/Sum'], [120 y+60 140 y+100], 'Inputs', ...
        choose(a, '++', '-+', '--'));

    ln(sub, ['Pm_' s '/1'], ['Swing_' s '/1']);
    ln(sub, ['Bess_' s '/1'], ['Swing_' s '/2']);
    ln(sub, ['dPL_' s '/1'], ['Swing_' s '/3']);
    ln(sub, ['Ptie_' s '/1'], ['Swing_' s '/4']);
    ln(sub, ['D_' s '/1'], ['Swing_' s '/5']);
    ln(sub, ['Swing_' s '/1'], ['invM_' s '/1']);
    ln(sub, ['invM_' s '/1'], ['w_' s '/1']);
    ln(sub, ['w_' s '/1'], ['D_' s '/1']);
    ln(sub, ['w_' s '/1'], ['Kgov_' s '/1']);
    ln(sub, ['u_' s '/1'], ['GovIn_' s '/1']);
    ln(sub, ['Kgov_' s '/1'], ['GovIn_' s '/2']);
    ln(sub, ['GovIn_' s '/1'], ['Gov_' s '/1']);
    ln(sub, ['Gov_' s '/1'], ['TurbErr_' s '/1']);
    ln(sub, ['Pm_' s '/1'], ['TurbErr_' s '/2']);
    ln(sub, ['TurbErr_' s '/1'], ['invTt_' s '/1']);
    ln(sub, ['invTt_' s '/1'], ['Pm_' s '/1']);
    ln(sub, ['w_' s '/1'], ['Kb_' s '/1']);
    ln(sub, ['Kb_' s '/1'], ['BessLim_' s '/1']);
    ln(sub, ['BessLim_' s '/1'], ['Bess_' s '/1']);
    ln(sub, ['Ptie_' s '/1'], ['ACE_' s '/1']);
    ln(sub, ['w_' s '/1'], ['B_' s '/1']);
    ln(sub, ['B_' s '/1'], ['ACE_' s '/2']);
    ln(sub, ['ACE_' s '/1'], ['Ki_' s '/1']);
    ln(sub, ['Ki_' s '/1'], ['u_' s '/1']);
end
% tie lines: P12 (N-C), P23 (C-S), P13 (N-S)
P = {'12', 1, 2; '23', 2, 3; '13', 1, 3};
for p = 1:3
    y = 1050 + (p-1)*80; nm = P{p,1};
    blk(sub, ['dw_' nm], [L 'Math Operations/Sum'], [820 y 840 y+40], 'Inputs', '+-');
    blk(sub, ['T_' nm], [L 'Math Operations/Gain'], [870 y+5 920 y+35], 'Gain', ['2*pi*f0*T' nm]);
    blk(sub, ['P_' nm], [L 'Continuous/Integrator'], [950 y+5 980 y+35]);
    ln(sub, ['w_' A{P{p,2}} '/1'], ['dw_' nm '/1']);
    ln(sub, ['w_' A{P{p,3}} '/1'], ['dw_' nm '/2']);
    ln(sub, ['dw_' nm '/1'], ['T_' nm '/1']);
    ln(sub, ['T_' nm '/1'], ['P_' nm '/1']);
end
ln(sub, 'P_12/1', 'Ptie_N/1'); ln(sub, 'P_13/1', 'Ptie_N/2');
ln(sub, 'P_12/1', 'Ptie_C/1'); ln(sub, 'P_23/1', 'Ptie_C/2');
ln(sub, 'P_23/1', 'Ptie_S/1'); ln(sub, 'P_13/1', 'Ptie_S/2');

% outputs: scopes + workspace logging
outs = {'Frequency [Hz]', 'w_', 'f0', 'f0', 'f_Hz'
        'Battery power [MW]', 'Bess_', 'Sb_MW', '0', 'pbess_MW'
        'Governor power [MW]', 'Pm_', 'Sb_MW', '0', 'pgov_MW'};
for q = 1:size(outs,1)
    x = 1100; y = 80 + (q-1)*200; tag = outs{q,5};
    blk(sub, ['Mux_' tag], [L 'Signal Routing/Mux'], [x y 1105 y+90], 'Inputs', '3');
    for a = 1:3, ln(sub, [outs{q,2} A{a} '/1'], sprintf('Mux_%s/%d', tag, a)); end
    blk(sub, ['Gain_' tag], [L 'Math Operations/Gain'], [x+40 y+30 x+80 y+60], 'Gain', outs{q,3});
    blk(sub, ['Bias_' tag], [L 'Math Operations/Bias'], [x+100 y+30 x+140 y+60], 'Bias', outs{q,4});
    blk(sub, outs{q,1}, [L 'Sinks/Scope'], [x+180 y+25 x+210 y+65]);
    blk(sub, ['ToWs_' tag], [L 'Sinks/To Workspace'], [x+180 y+90 x+260 y+115], ...
        'VariableName', tag, 'SaveFormat', 'Structure With Time');
    ln(sub, ['Mux_' tag '/1'], ['Gain_' tag '/1']);
    ln(sub, ['Gain_' tag '/1'], ['Bias_' tag '/1']);
    ln(sub, ['Bias_' tag '/1'], [outs{q,1} '/1']);
    ln(sub, ['Bias_' tag '/1'], ['ToWs_' tag '/1']);
end
blk(sub, 'Mux_ptie', [L 'Signal Routing/Mux'], [1100 700 1105 790], 'Inputs', '3');
ln(sub, 'P_12/1', 'Mux_ptie/1'); ln(sub, 'P_23/1', 'Mux_ptie/2'); ln(sub, 'P_13/1', 'Mux_ptie/3');
blk(sub, 'Gain_ptie', [L 'Math Operations/Gain'], [1140 730 1180 760], 'Gain', 'Sb_MW');
blk(sub, 'Tie flows N-C C-S N-S [MW]', [L 'Sinks/Scope'], [1280 725 1310 765]);
blk(sub, 'ToWs_ptie', [L 'Sinks/To Workspace'], [1280 790 1360 815], ...
    'VariableName', 'ptie_MW', 'SaveFormat', 'Structure With Time');
ln(sub, 'Mux_ptie/1', 'Gain_ptie/1');
ln(sub, 'Gain_ptie/1', 'Tie flows N-C C-S N-S [MW]/1');
ln(sub, 'Gain_ptie/1', 'ToWs_ptie/1');

% ---------------------------------------------------- mask = parameter dialog
M = {'f0',           'Nominal frequency [Hz]',                         FP.f0
     'Sb_MW',        'System base = demand [MW]',                      FP.Sb_MW
     'H',            'Inertia constant H [s] on Sb  [N C S]',          FP.H
     'D',            'Load damping [pu/pu]  [N C S]',                  FP.D
     'Kgov',         'Governor gain = capacity/Sb/droop  [N C S]',     FP.Kgov
     'Rmax',         'Spinning reserve [pu of Sb]  [N C S]',           FP.Rmax
     'Pbess_MW',     'Battery power for frequency response [MW]  [N C S]', FP.Pbess_MW
     'bess_full_Hz', 'Battery full output at deviation [Hz]',          FP.bess_full_Hz
     'Tb',           'Battery response time [s]',                      FP.Tb
     'Tg',           'Governor time constant [s]',                     FP.Tg
     'Tt',           'Turbine time constant [s]',                      FP.Tt
     'Ki',           'AGC integral gain',                              FP.Ki
     'T12',          'Tie North-Center synchronising coeff. [pu/rad]', FP.T12
     'T23',          'Tie Center-South synchronising coeff. [pu/rad]', FP.T23
     'T13',          'Tie North-South synchronising coeff. [pu/rad]',  FP.T13
     'dP_MW',        'Disturbance: generation lost [MW]  [N C S]',     FP.dP_MW
     't_dist',       'Disturbance time [s]',                           FP.t_dist};
vv = [M(:,1)'; num2cell(1:size(M,1))];
vars = sprintf('%s=@%d;', vv{:});
vals = cellfun(@(v) mat2str(v, 5), M(:,3), 'UniformOutput', false);
set_param(sub, 'Mask', 'on', 'MaskPrompts', M(:,2)', 'MaskVariables', vars, ...
    'MaskValues', vals', 'MaskStyles', repmat({'edit'}, 1, size(M,1)), ...
    'MaskDescription', ['Israel grid - aggregated 3-area frequency model (North / ' ...
    'Center / South). Edit the parameters and run. Vectors are [North Center South].'], ...
    'MaskDisplay', 'disp(''Israel grid\n3-area frequency model\n(double-click to edit)'')');
set_param(sub, 'BackgroundColor', 'lightBlue');
try
    a = Simulink.Annotation(mdl, ['Double-click the block to change parameters ' ...
        '(inertia, batteries, disturbance...). Open it (right-click > Mask > Look Under Mask) ' ...
        'to see the scopes. Generated by PowerGrid build_frequency_model.']);
    a.Position = [80 260 600 300];
catch
end

if o.save
    out = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');
    if ~exist(out, 'dir'), mkdir(out); end
    save_system(mdl, fullfile(out, [mdl '.slx']));
    fprintf('Model saved to %s\n', fullfile(out, [mdl '.slx']));
end
if o.open, open_system(mdl); end
if o.simulate
    so = sim(mdl, 'ReturnWorkspaceOutputs', 'on');
    f = so.get('f_Hz');
    fprintf('Frequency nadir: %.3f Hz (min over areas)\n', min(f.signals.values(:)));
end
end

% ---------------------------------------------------------------- helpers
function blk(sys, name, lib, pos, varargin)
add_block(lib, [sys '/' name], 'Position', pos, varargin{:});
end

function ln(sys, a, b)
add_line(sys, a, b, 'autorouting', 'on');
end

function r = choose(i, varargin)
r = varargin{i};
end
