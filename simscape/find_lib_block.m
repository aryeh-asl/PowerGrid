function path = find_lib_block(name)
%FIND_LIB_BLOCK  Locate a Specialized Power Systems block by its name.
%   Library paths changed between MATLAB releases (powerlib/... vs
%   sps_lib/...); this searches the installed libraries instead of
%   relying on a hard-coded path.
persistent cache
if isempty(cache), cache = struct('k', {{}}, 'v', {{}}); end
k = find(strcmp(cache.k, name), 1);
if ~isempty(k), path = cache.v{k}; return; end
libs = {'sps_lib', 'powerlib', 'spsPowerguiLib'};
path = '';
for i = 1:numel(libs)
    try
        load_system(libs{i});
    catch
        continue
    end
    % library names may contain line breaks (e.g. 'Three-Phase Transformer\n(Two
    % Windings)'), so match with any whitespace between words
    pat = ['^' strrep(regexptranslate('escape', name), ' ', '\s+') '$'];
    hit = find_system(libs{i}, 'LookUnderMasks', 'all', 'FollowLinks', 'on', ...
                      'SearchDepth', 4, 'RegExp', 'on', 'Name', pat);
    hit = hit(~strcmp(hit, libs{i}));
    if ~isempty(hit)
        [~, j] = min(cellfun(@numel, hit));   % shortest = the library block itself
        path = hit{j}; break
    end
end
if isempty(path)
    error('find_lib_block:notfound', ['Block "%s" not found. Simscape Electrical ' ...
          '(Specialized Power Systems) is required.'], name);
end
cache.k{end+1} = name; cache.v{end+1} = path;
end
