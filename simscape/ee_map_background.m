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
%   On an existing model: select the map and use Arrange > Send to Back.
%   'fade'    0..1 - share of the map colour kept (default 0.45: light map)
%   'network' true - draw the 400 kV (thick red) and 161 kV (blue) lines and the
%             substations of GP (models/IsraelGrid_params.m) on the map  Online basemaps need internet; if
%   the download fails the built-in offline basemap 'landcover' is used.
o = struct('basemap', 'streets-light', 'latlim', [29.40 33.45], 'lonlim', [34.10 35.95], ...
           'width', 1400, 'fade', 0.45, 'network', true);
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
% lighter map: keep only 'fade' of the colour, the rest goes to white
img = uint8(255 - (255 - double(img)) * o.fade);
% the transmission network drawn on the map in thick lines
if o.network
    try
        img = draw_network(img, pos);
    catch err
        warning('ee_map_background: network not drawn (%s).', err.message);
    end
end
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

% ---------------------------------------------------------------------------
function img = draw_network(img, pos)
% thick lines / dots straight into the RGB image (canvas pixel coordinates)
GP = evalin('base', 'GP');
[la, lo] = gp_coords(GP);                     % incl. buses added in grid_gui
names = GP.bus(:)';
xy = ee_map_xy(la, lo) - pos([1 2]);         % image px (x, y)
bi = @(n) find(strcmp(names, n), 1);
red = [200 20 20]; blue = [20 70 200]; dark = [40 40 40];
for pass = 1:2                                % 161 kV first, 400 kV on top
    for k = 1:numel(GP.branch)
        if GP.is_trafo(k) || ~GP.in_service(k), continue; end
        is400 = GP.kv(GP.from(k)) >= 300;
        if is400 ~= (pass == 2), continue; end
        f = bi(GP.bus{GP.from(k)}); t = bi(GP.bus{GP.to(k)});
        if isempty(f) || isempty(t), continue; end
        if is400, img = seg(img, xy(f,:), xy(t,:), 16, red);
        else,     img = seg(img, xy(f,:), xy(t,:), 10, blue); end
    end
end
for i = 1:size(xy, 1)
    img = seg(img, xy(i,:), xy(i,:), 24, dark);
end
end

function img = seg(img, a, b, r, col)
% paint a segment a->b of half-width r (filled disks along the segment)
[H, W, ~] = size(img);
n = max(1, ceil(norm(b - a) / max(1, r/2)));
[dx, dy] = meshgrid(-r:r); m = dx.^2 + dy.^2 <= r^2; dx = dx(m); dy = dy(m);
t = (0:n) / n;
cx = round(a(1) + (b(1) - a(1)) * t); cy = round(a(2) + (b(2) - a(2)) * t);
x = dx + cx; y = dy + cy;                    % all disk pixels (implicit expansion)
ok = x >= 1 & x <= W & y >= 1 & y <= H;
idx = unique(y(ok) + (x(ok) - 1) * H);
for ch = 1:3
    img(idx + (ch - 1) * H * W) = col(ch);
end
end
