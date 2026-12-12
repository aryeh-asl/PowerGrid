function ee_probe()
%EE_PROBE  Record parameter and port names of the Simscape Electrical blocks used.
%   Run once and send results/ee_probe.txt: it lets the model builder be
%   matched exactly to your MATLAB release.
blocks = {'ee_lib/Sources/Voltage Source (Three-Phase)'
          'ee_lib/Passive/Lines/Transmission Line (Three-Phase)'
          'ee_lib/Switches & Breakers/Circuit Breaker (Three-Phase)'
          'ee_lib/Passive/Transformers/Two-Winding Transformer (Three-Phase)'
          'ee_lib/Passive/RLC Assemblies/Wye-Connected Load'
          'ee_lib/Sensors & Transducers/Phase Voltage Sensor (Three-Phase)'
          'ee_lib/Connectors & References/Grounded Neutral (Three-Phase)'
          'ee_lib/Connectors & References/Electrical Reference'
          'nesl_utility/Solver Configuration'
          'nesl_utility/Simulink-PS Converter'
          'nesl_utility/PS-Simulink Converter'};
out = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results');
if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'ee_probe.txt'), 'w');
fprintf(fid, 'MATLAB %s\n', version);
v = ver; fprintf(fid, '%s %s\n', [{v.Name}; {v.Version}]);
m = 'ee_probe_tmp';
if bdIsLoaded(m), close_system(m, 0); end
new_system(m);
for k = 1:numel(blocks)
    fprintf(fid, '\n=== %s\n', blocks{k});
    try
        h = add_block(blocks{k}, sprintf('%s/b%d', m, k));
    catch err
        fprintf(fid, 'ADD FAILED: %s\n', err.message); continue
    end
    try
        P = simscape.connectionPortProperties(getfullname(h));
        for j = 1:numel(P)
            fprintf(fid, 'port name=%s label=%s type=%s\n', char(string(P(j).Name)), ...
                char(string(P(j).Label)), char(string(P(j).Type)));
        end
    catch err
        fprintf(fid, 'connectionPortProperties: %s\n', err.message);
    end
    ph = get_param(h, 'PortHandles');
    fprintf(fid, 'LConn=%d RConn=%d In=%d Out=%d\n', numel(ph.LConn), numel(ph.RConn), ...
            numel(ph.Inport), numel(ph.Outport));
    dp = get_param(h, 'DialogParameters');
    f = fieldnames(dp);
    for j = 1:numel(f)
        q = dp.(f{j}); val = '';
        try, val = get_param(h, f{j}); catch, end
        if ~ischar(val), val = mat2str(val); end
        fprintf(fid, 'param %-28s | %-45s | %-8s | %s', f{j}, q.Prompt, q.Type, val);
        if strcmpi(q.Type, 'enum')
            try
                op = get_param(h, ['options@' f{j}]);
                if iscell(op), op = strjoin(cellfun(@(x) char(string(x)), op(:)', 'UniformOutput', false), ' ; '); end
                fprintf(fid, ' | options: %s', char(string(op)));
            catch
            end
            if isfield(q, 'Enum'), fprintf(fid, ' | enum: %s', strjoin(q.Enum, ' ; ')); end
        end
        fprintf(fid, '\n');
    end
end
close_system(m, 0);
fclose(fid);
fprintf('Wrote %s - please send this file.\n', fullfile(out, 'ee_probe.txt'));
end
