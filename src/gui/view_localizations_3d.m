function fig = view_localizations_3d(x, y, z, varargin)
% VIEW_LOCALIZATIONS_3D rotatable 3D view of localizations, coloured by z
%    FIG = VIEW_LOCALIZATIONS_3D(X, Y, Z) shows the points in a new figure,
%    with equal scales on all axes (camera y downwards, as in the images).
%    Drag to rotate; Ctrl + scroll wheel to zoom; "Save view as PNG...".
%
%    Options (name, value):
%      'Units'     units of X, Y, Z (default 'nm'; nm are shown in um)
%      'Colormap'  colormap name or matrix (default 'parula')
%      'CLim'      colour range for z (default: 1st-99th percentile)
%      'MaxPoints' at most this many points are drawn, a random subset, so
%                  rotating stays smooth (default 200000)
%      'Title'     title text
%
%    Used by inspect_STORMdata ("View in 3D..."). Based on Yuhan's
%    cnn_3d_viewer (2026).

p = inputParser;
p.addParameter('Units', 'nm');
p.addParameter('Colormap', 'parula');
p.addParameter('CLim', []);
p.addParameter('MaxPoints', 2e5);
p.addParameter('Title', '');
p.parse(varargin{:});
o = p.Results;

x = double(x(:)); y = double(y(:)); z = double(z(:));
ok = isfinite(x) & isfinite(y) & isfinite(z);
x = x(ok); y = y(ok); z = z(ok);
if isempty(x)
    error('view_localizations_3d:empty', 'No localizations with finite x, y and z.');
end
n = numel(x);
shown = n;
if n > o.MaxPoints
    k = randperm(n, o.MaxPoints);
    x = x(k); y = y(k); z = z(k);
    shown = o.MaxPoints;
end
clim = o.CLim;
if isempty(clim) || ~(clim(2) > clim(1))
    s = sort(z);
    clim = s(max(1, round([0.01 0.99]*numel(s))))';
    if ~(clim(2) > clim(1)), clim = clim + [-1 1]; end
end
fac = 1; u = o.Units;
if strcmp(o.Units, 'nm')
    fac = 1e-3; u = [char(181) 'm'];
end

fig = figure('Name', ['3D view' title_suffix(o.Title)], 'NumberTitle', 'off', 'Color', 'w', ...
    'Tag', 'view_localizations_3d');
ax = axes(fig, 'Units', 'normalized', 'Position', [0.1 0.2 0.7 0.7]);
h = scatter3(ax, x*fac, y*fac, z*fac, 4, z, '.');
axis(ax, 'tight'); axis(ax, 'vis3d'); daspect(ax, [1 1 1]); ax.YDir = 'reverse'; grid(ax, 'on');
xlabel(ax, ['x (' u ')']); ylabel(ax, ['y (' u ')']); zlabel(ax, ['z (' u ')']);
colormap(ax, o.Colormap); caxis(ax, clim);
cb = colorbar(ax); cb.Label.String = sprintf('z (%s)', o.Units);
if shown < n
    t = sprintf('%d of %d localizations (random subset)', shown, n);
else
    t = sprintf('%d localizations', n);
end
if ~isempty(o.Title), t = {o.Title, t}; end
title(ax, t, 'Interpreter', 'none');
view(ax, [-32 28]);

% drag to rotate and Ctrl + wheel to zoom (MATLAB's rotate mode would take
% over the scroll wheel)
disableDefaultInteractivity(ax);
ax.ButtonDownFcn = @start_drag;
h.ButtonDownFcn = @start_drag;
fig.WindowScrollWheelFcn = @(src, evt) wheel_zoom(src.CurrentModifier, evt.VerticalScrollCount);
uicontrol(fig, 'Style', 'text', 'Units', 'normalized', 'Position', [0.15 0.085 0.6 0.04], ...
    'String', 'Drag to rotate  |  Ctrl + scroll wheel to zoom', 'BackgroundColor', 'w');
uicontrol(fig, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', [0.3 0.02 0.3 0.06], ...
    'String', 'Save view as PNG...', 'Callback', @(~, ~) save_view());

    function wheel_zoom(mods, steps)
        if any(strcmpi(mods, 'control')) && isfinite(steps) && steps ~= 0
            ax.CameraViewAngle = max(0.01, min(150, ax.CameraViewAngle*1.18^max(-12, min(12, steps))));
        end
    end

    function start_drag(~, ~)
        if ~strcmp(fig.SelectionType, 'normal'), return, end
        origin = fig.CurrentPoint; v0 = ax.View;
        fig.WindowButtonMotionFcn = @drag;
        fig.WindowButtonUpFcn = @(~, ~) set(fig, 'WindowButtonMotionFcn', [], 'WindowButtonUpFcn', []);
        function drag(~, ~)
            d = fig.CurrentPoint - origin;
            a = ax.CameraViewAngle;
            view(ax, v0(1) - 0.4*d(1), max(-89.9, min(89.9, v0(2) - 0.4*d(2))));
            ax.CameraViewAngle = a;
        end
    end

    function save_view()
        [f, d] = uiputfile('*.png', 'Save 3D view', '3d_view.png');
        if isequal(f, 0), return, end
        exportgraphics(ax, fullfile(d, f), 'Resolution', 220);
    end
end

function s = title_suffix(t)
if isempty(t), s = ''; else, s = [' | ' t]; end
end
