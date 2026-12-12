function out = run_ee_grid(varargin)
%RUN_EE_GRID  Run the Simscape Electrical grid model with a timing breakdown.
%
%   out = run_ee_grid                         % build if needed, then simulate
%   out = run_ee_grid('rebuild', true)        % rebuild first (build options below)
%   out = run_ee_grid('stop', 0.2, 'timeout', 600)
%   out = run_ee_grid('rebuild', true, 'breakers', 'none', 'formulation', 'time')
%
%   Stages, each timed with tic/toc:
%     1. build       build_ee_grid_model (only if the model is missing or 'rebuild')
%     2. compile     update diagram: Simscape checks the network and generates
%                    its equations
%     3. simulate    sim(); Simulink's own split into initialization (steady state)
%                    and execution is printed from SimulationMetadata.TimingInfo
%   The times are printed and written to results/ee_timing.txt.
%
%   'timeout' (s) stops the simulation if it runs longer (default: none).
%   'stop' overrides GP.stop_s for this run.
%   Any other name/value pair is passed to build_ee_grid_model.
o = struct('name', 'IsraelGridSimscape', 'rebuild', false, 'stop', [], 'timeout', []);
bopts = {};
for k = 1:2:numel(varargin)
    if isfield(o, varargin{k}), o.(varargin{k}) = varargin{k+1};
    else, bopts(end+1:end+2) = varargin(k:k+1); end %#ok<AGROW>
end
mdl = o.name;
t_all = tic;
T = struct('build', 0, 'compile', NaN, 'init', NaN, 'exec', NaN, 'sim', NaN);

% 1. build ------------------------------------------------------------------
if o.rebuild || ~isempty(bopts) || ~exist([mdl '.slx'], 'file')
    t = tic;
    build_ee_grid_model('name', mdl, bopts{:});
    T.build = toc(t);
    fprintf('[timing] build      %8.1f s\n', T.build);
end
load_system(mdl);
evalin('base', 'IsraelGrid_params;');
if ~isempty(o.stop), set_param(mdl, 'StopTime', num2str(o.stop)); end
nblk = numel(find_system(mdl, 'SearchDepth', 1, 'Type', 'Block'));
fprintf('[timing] model %s: %d blocks, StopTime %s s\n', mdl, nblk, get_param(mdl, 'StopTime'));

% 2. compile (update diagram) ----------------------------------------------
fprintf('[timing] compiling (update diagram) ...\n');
t = tic;
try
    set_param(mdl, 'SimulationCommand', 'update');
    T.compile = toc(t);
    fprintf('[timing] compile    %8.1f s\n', T.compile);
catch err
    T.compile = toc(t);
    fprintf(2, '[timing] compile failed after %.1f s: %s\n', T.compile, err.message);
    write_timing(mdl, T, toc(t_all), err.message); out = []; return
end

% 3. simulate ---------------------------------------------------------------
fprintf('[timing] simulating ...\n');
args = {'ReturnWorkspaceOutputs', 'on'};
if ~isempty(o.timeout), args = [args {'TimeOut', o.timeout}]; end
t = tic;
msg = '';
try
    out = sim(mdl, args{:});
catch err
    out = []; msg = err.message;
end
T.sim = toc(t);
if ~isempty(out)
    try
        ti = out.SimulationMetadata.TimingInfo;
        T.init = ti.InitializationElapsedWallTime;
        T.exec = ti.ExecutionElapsedWallTime;
    catch
    end
    if isempty(msg), msg = out.ErrorMessage; end
end
fprintf('[timing] simulate   %8.1f s   (initialization %.1f s, execution %.1f s)\n', ...
    T.sim, T.init, T.exec);
fprintf('[timing] total      %8.1f s\n', toc(t_all));
if ~isempty(msg), fprintf(2, '[timing] simulation message: %s\n', msg); end
write_timing(mdl, T, toc(t_all), msg);

% summary of the measured voltages ------------------------------------------
if ~isempty(out)
    v = out.who;
    v = v(strncmp(v, 'V_', 2));
    for k = 1:numel(v)
        s = out.get(v{k});
        y = s.signals.values;
        fprintf('  %-14s V = %.3f pu at t = 0+,  %.3f pu at the end\n', v{k}(3:end), ...
            max(abs(y(1,:))), max(abs(y(end,:))));
    end
end
end

function write_timing(mdl, T, total, msg)
out = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');
if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'ee_timing.txt'), 'a');
fprintf(fid, '%s  %s  MATLAB %s\n', datestr(now), mdl, version);
fprintf(fid, '  build %.1f s | compile %.1f s | sim %.1f s (init %.1f, exec %.1f) | total %.1f s\n', ...
    T.build, T.compile, T.sim, T.init, T.exec, total);
if ~isempty(msg), fprintf(fid, '  message: %s\n', msg); end
fclose(fid);
end
