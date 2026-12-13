function out = run_ee_grid(varargin)
%RUN_EE_GRID  Run the Simscape Electrical grid model with a timing breakdown.
%
%   out = run_ee_grid                         % build if needed, then simulate
%   out = run_ee_grid('rebuild', true)        % rebuild first (build options below)
%   out = run_ee_grid('stop', 0.2, 'timeout', 600)
%   out = run_ee_grid('rebuild', true, 'breakers', 'none', 'formulation', 'time')
%   run_ee_grid('ladder', [5 10 20 40])       % size test: 5, 10, 20, 40 buses
%
%   Stages, each timed with tic/toc:
%     1. build       build_ee_grid_model (only if the model is missing or 'rebuild')
%     2. compile     update diagram: Simscape checks the network and generates
%                    its equations
%     3. simulate    sim(); Simulink's own split into initialization (steady state)
%                    and execution is printed from SimulationMetadata.TimingInfo
%
%   LOG: every stage is written to results/ee_timing.txt BEFORE it starts and
%   again when it ends (with MATLAB's memory use on Windows), so if MATLAB
%   crashes the last line of the file shows the stage it crashed in.
%
%   'ladder' builds and runs partial models of growing size (the first N buses
%   around the swing bus, see build_ee_grid_model 'nbus'), stop time 0.2 s,
%   to see how compile/initialization time and memory grow with the network.
%   'timeout' (s) stops the simulation if it runs longer (default: none).
%   'stop' overrides GP.stop_s for this run.
%   Any other name/value pair is passed to build_ee_grid_model.
o = struct('name', 'IsraelGridSimscape', 'rebuild', false, 'stop', [], 'timeout', [], 'ladder', []);
bopts = {};
for k = 1:2:numel(varargin)
    if isfield(o, varargin{k}), o.(varargin{k}) = varargin{k+1};
    else, bopts(end+1:end+2) = varargin(k:k+1); end %#ok<AGROW>
end

if ~isempty(o.ladder)
    logline('==== ladder %s ====', mat2str(o.ladder));
    out = cell(numel(o.ladder), 1);
    for n = o.ladder(:)'
        stop = o.stop; if isempty(stop), stop = 0.2; end
        out{n == o.ladder} = run_one(sprintf('%s_%d', o.name, n), true, stop, o.timeout, ...
            [bopts {'nbus', n, 'open', false, 'save', false}]);
        bdclose(sprintf('%s_%d', o.name, n));
    end
    logline('==== ladder done ====');
    return
end
out = run_one(o.name, o.rebuild || ~isempty(bopts), o.stop, o.timeout, bopts);
end

% ---------------------------------------------------------------------------
function out = run_one(mdl, rebuild, stop, timeout, bopts)
t_all = tic; out = [];
logline('---- %s  (MATLAB %s) ----', mdl, version);

% 1. build
if rebuild || ~exist([mdl '.slx'], 'file')
    logline('build: started  %s', mem());
    t = tic;
    try
        build_ee_grid_model('name', mdl, bopts{:});
    catch err
        logline('build: FAILED after %.1f s: %s', toc(t), err.message); return
    end
    logline('build: done     %8.1f s  %s', toc(t), mem());
end
load_system(mdl);
evalin('base', 'IsraelGrid_params;');
if ~isempty(stop), set_param(mdl, 'StopTime', num2str(stop)); end
nblk = numel(find_system(mdl, 'SearchDepth', 1, 'Type', 'Block'));
logline('model: %d blocks, StopTime %s s', nblk, get_param(mdl, 'StopTime'));

% 2. compile (update diagram)
logline('compile: started  %s', mem());
t = tic;
try
    set_param(mdl, 'SimulationCommand', 'update');
catch err
    logline('compile: FAILED after %.1f s: %s', toc(t), err.message); return
end
logline('compile: done     %8.1f s  %s', toc(t), mem());

% 3. simulate
args = {'ReturnWorkspaceOutputs', 'on'};
if ~isempty(timeout), args = [args {'TimeOut', timeout}]; end
logline('simulate: started  %s', mem());
t = tic; msg = '';
try
    out = sim(mdl, args{:});
catch err
    msg = err.message;
end
ts = toc(t); ti = [NaN NaN];
if ~isempty(out)
    try
        T = out.SimulationMetadata.TimingInfo;
        ti = [T.InitializationElapsedWallTime T.ExecutionElapsedWallTime];
    catch
    end
    if isempty(msg), msg = out.ErrorMessage; end
end
logline('simulate: done    %8.1f s  (initialization %.1f s, execution %.1f s)  %s', ...
    ts, ti(1), ti(2), mem());
if ~isempty(msg), logline('simulate: message: %s', msg); end
logline('total %.1f s', toc(t_all));

% measured voltages: per-phase amplitude over the last 50 Hz cycle (pu of
% the rated phase peak), and over the first cycle for comparison
try
    if ~isempty(out)
        v = out.who; v = v(strncmp(v, 'V_', 2));
        if ~isempty(v)
            fprintf('  bus           first cycle [a b c] pu   last cycle [a b c] pu   load flow V pu\n');
            GP = evalin('base', 'GP');
        end
        for k = 1:numel(v)
            s = out.get(v{k}); y = s.signals.values; tt = s.time;
            if ndims(y) == 3, y = reshape(y, [], size(y, 3)).'; end   % 3x1xN -> Nx3
            if size(y, 2) ~= 3 && size(y, 1) == 3, y = y.'; end
            T = 1/50;
            a1 = max(abs(y(tt <= tt(1) + T, :)), [], 1);
            a2 = max(abs(y(tt >= tt(end) - T, :)), [], 1);
            vlf = GP.V_pu(strcmp(GP.bus, v{k}(3:end)));
            fs = ee_vscale(mdl, v{k}(3:end), GP.kv(strcmp(GP.bus, v{k}(3:end))));
            a1 = a1*fs; a2 = a2*fs;                  % always printed in pu
            fprintf('  %-12s  %s    %s    %6.3f\n', v{k}(3:end), sprintf('%6.3f', a1), sprintf('%6.3f', a2), vlf);
            logline('V %-10s first cycle %s | last cycle %s | load flow %.3f pu', v{k}(3:end), ...
                sprintf('%6.3f', a1), sprintf('%6.3f', a2), vlf);
        end
    end
catch err
    logline('voltage summary failed: %s (line %d)', err.message, err.stack(1).line);
end
end

% ---------------------------------------------------------------------------
function logline(fmt, varargin)
% print and append to results/ee_timing.txt at once (survives a crash)
s = sprintf(fmt, varargin{:});
fprintf('[timing] %s\n', s);
d = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');
if ~exist(d, 'dir'), mkdir(d); end
fid = fopen(fullfile(d, 'ee_timing.txt'), 'a');
if fid > 0
    fprintf(fid, '%s  %s\n', datestr(now, 'HH:MM:SS'), s);
    fclose(fid);
end
end

function s = mem()
% MATLAB memory use and free physical memory (Windows only)
s = '';
try
    [u, sys] = memory;
    s = sprintf('[MATLAB %.2f GB, free RAM %.2f GB]', u.MemUsedMATLAB/2^30, ...
        sys.PhysicalMemory.Available/2^30);
catch
end
end
