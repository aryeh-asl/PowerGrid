function ok = ee_map_background(mdl, varargin)
%EE_MAP_BACKGROUND  Put a map of Israel behind the blocks of a grid model.
%
%   ee_map_background('IsraelGridSimscape')
%   ee_map_background(mdl, 'basemap', 'topographic')   % or 'satellite', 'streets-light',
%                                                      % 'landcover' (offline), ...
%   The map is drawn with MATLAB's geographic axes (geobasemap), saved to
%   models/israel_map_<basemap>.png and added to the model as an image
%   annotation, scaled with EE_MAP_XY - the same projection the builder uses
%   for the blocks.  Call it on an empty model, before the blocks are added,
%   so the blocks are drawn on top of the map (build_ee_grid_model does this).
%   On an existing model: select the map and use Arrange > Send to Back.  Online basemaps need internet; if
%   the download fails the built-in offline basemap 'landcover' is used.
o = struct('basemap', 'streets-light', 'latlim', [29.40 33.45], 'lonlim', [34.10 35.95], ...
           'width', 1400);
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k+1}; end
ok = false;
root = fileparts(fileparts(mfilename('fullpath')));

% figure whose aspect ratio matches the Mercator box, axes filling it
p1 = ee_map_xy(o.latlim(2), o.lonlim(1)); p2 = ee_map_xy(o.latlim(1), o.lonlim(2));
asp = (p2(2) - p1(2)) / (p2(1) - p1(1));
W = o.width; H = round(W*asp);
scr = get(0, 'ScreenSize'); s = min(1, 0.9*scr(4)/H); W = round(W*s); H = round(H*s);
fig = figure('Color', 'w', 'Position', [50 50 W H], 'MenuBar', 'none', 'ToolBar', 'none', ...
             'Name', 'map for Simulink', 'NumberTitle', 'off');
cleanup = onCleanup(@() close(fig));
gx = geoaxes(fig, 'Units', 'normalized', 'InnerPosition', [0 0 1 1]);
bm = o.basemap;
try
    geobasemap(gx, bm);
catch
    bm = 'landcover'; geobasemap(gx, bm);
end
geolimits(gx, o.latlim, o.lonlim);
gx.Grid = 'off';
try, gx.Scalebar.Visible = 'off'; catch, end
try, gx.LatitudeAxis.TickLabels = {}; gx.LongitudeAxis.TickLabels = {}; catch, end
try, gx.LatitudeLabel.String = ''; gx.LongitudeLabel.String = ''; catch, end
try, gx.TickDir = 'none'; catch, end
drawnow; pause(4); drawnow;                 % let the map tiles arrive
[la, lo] = geolimits(gx);                   % limits actually shown
F = getframe(gx);
if isempty(F.cdata) || all(F.cdata(:) == F.cdata(1))
    warning('ee_map_background: empty map image (no internet?) - trying ''landcover''.');
    geobasemap(gx, 'landcover'); drawnow; pause(2); F = getframe(gx); bm = 'landcover';
end
% place it on the canvas: corners in the builder's coordinates
tl = ee_map_xy(la(2), lo(1)); br = ee_map_xy(la(1), lo(2));
pos = round([tl(1) tl(2) br(1) br(2)]);
% resample the image to exactly its size on the canvas (1 image px = 1 canvas px)
img = F.cdata;
w = pos(3) - pos(1); h = pos(4) - pos(2);
ri = min(size(img,1), max(1, round(((1:h) - 0.5) * size(img,1) / h)));
ci = min(size(img,2), max(1, round(((1:w) - 0.5) * size(img,2) / w)));
img = img(ri, ci, :);
png = fullfile(root, 'models', sprintf('israel_map_%s.png', bm));
imwrite(img, png);

try                                          % replace an earlier map
    old = find_system(mdl, 'FindAll', 'on', 'SearchDepth', 1, 'Type', 'annotation', 'Tag', 'israel_map');
    for hh = old(:)', delete(hh); end
catch
end
note = Simulink.Annotation(mdl, 'Map');
try, note.Tag = 'israel_map'; catch, end
try
    setImage(note, png);
catch err
    warning('ee_map_background: setImage failed (%s).', err.message); return
end
note.FixedWidth = 'on'; note.FixedHeight = 'on';
note.Position = pos;
try, set_param(mdl, 'ZoomFactor', 'FitSystem'); catch, end
fprintf('Map (%s) added behind the blocks of %s: %s\n', bm, mdl, png);
ok = true;
end
