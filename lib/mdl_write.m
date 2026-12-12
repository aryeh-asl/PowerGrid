function mdl_write(file, name, blocks, lines, model_params)
%MDL_WRITE  Write a Simulink model in the text (.mdl) format.
%
%   MDL_WRITE(file, name, blocks, lines, model_params)
%   blocks : struct array with fields
%              type   BlockType ('Gain', 'Sum', ...) or 'Reference' for a
%                     library block (then params must contain SourceBlock)
%              name, pos ([l t r b]), ports ([] or Ports vector),
%              params (cell {'Param', 'value', ...})
%   lines  : struct array with fields src, sport, dst, dport. Ports are
%            numbers (signal ports) or strings 'LConn1' / 'RConn2'
%            (physical ports). Connections sharing the same source port
%            are written as one line with branches.
%   model_params : cell {'Param', 'value', ...} of model-level settings
%            (e.g. callbacks PreLoadFcn / InitFcn / PostLoadFcn).
fid = fopen(file, 'w');
if fid < 0, error('mdl_write: cannot open %s', file); end
c = onCleanup(@() fclose(fid));
fprintf(fid, 'Model {\n  Name\t\t\t"%s"\n', name);
for k = 1:2:numel(model_params)
    fprintf(fid, '  %s\t\t"%s"\n', model_params{k}, esc(model_params{k+1}));
end
fprintf(fid, '  System {\n    Name\t\t"%s"\n    Location\t\t[50, 50, 1400, 900]\n', name);
fprintf(fid, '    ZoomFactor\t\t"100"\n');
for b = blocks(:)'
    fprintf(fid, '    Block {\n      BlockType\t\t%s\n      Name\t\t"%s"\n', b.type, esc(b.name));
    if ~isempty(b.ports), fprintf(fid, '      Ports\t\t[%s]\n', join_num(b.ports)); end
    fprintf(fid, '      Position\t\t[%s]\n', join_num(round(b.pos)));
    for k = 1:2:numel(b.params)
        v = b.params{k+1};
        if any(strcmp(b.params{k}, {'LimitOutput','SwitchA','SwitchB','SwitchC'})) && ...
                any(strcmp(v, {'on','off'}))
            fprintf(fid, '      %s\t\t%s\n', b.params{k}, v);
        else
            fprintf(fid, '      %s\t\t"%s"\n', b.params{k}, esc(v));
        end
    end
    fprintf(fid, '    }\n');
end
% group connections by source port -> one line with branches
key = arrayfun(@(l) [l.src '|' port_str(l.sport)], lines, 'UniformOutput', false);
ukey = {}; g = zeros(numel(key),1);            % stable grouping (portable)
for k = 1:numel(key)
    j = find(strcmp(ukey, key{k}), 1);
    if isempty(j), ukey{end+1} = key{k}; j = numel(ukey); end %#ok<AGROW>
    g(k) = j;
end
for u = 1:numel(ukey)
    L = lines(g == u);
    fprintf(fid, '    Line {\n      SrcBlock\t\t"%s"\n      SrcPort\t\t%s\n', esc(L(1).src), port_str(L(1).sport));
    if numel(L) == 1
        fprintf(fid, '      DstBlock\t\t"%s"\n      DstPort\t\t%s\n', esc(L(1).dst), port_str(L(1).dport));
    else
        for k = 1:numel(L)
            fprintf(fid, '      Branch {\n\tDstBlock\t\t"%s"\n\tDstPort\t\t%s\n      }\n', ...
                    esc(L(k).dst), port_str(L(k).dport));
        end
    end
    fprintf(fid, '    }\n');
end
fprintf(fid, '  }\n}\n');
end

function s = port_str(p)
if ischar(p), s = p; else, s = sprintf('%d', p); end
end

function s = join_num(v)
s = strjoin(arrayfun(@(x) sprintf('%g', x), v, 'UniformOutput', false), ', ');
end

function s = esc(s)
s = strrep(s, '\', '\\');
s = strrep(s, '"', '\"');
s = strrep(s, sprintf('\n'), '\n');
end
