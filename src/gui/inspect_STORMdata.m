function varargout = inspect_STORMdata(varargin)
% INSPECT_STORMDATA MATLAB code for inspect_STORMdata.fig
%      INSPECT_STORMDATA, by itself, creates a new INSPECT_STORMDATA or raises the existing
%      singleton*.
%
%      H = INSPECT_STORMDATA returns the handle to a new INSPECT_STORMDATA or the handle to
%      the existing singleton*.
%
%      INSPECT_STORMDATA('CALLBACK',hObject,eventData,handles,...) calls the local
%      function named CALLBACK in INSPECT_STORMDATA.M with the given input arguments.
%
%      INSPECT_STORMDATA('Property','Value',...) creates a new INSPECT_STORMDATA or raises the
%      existing singleton*.  Starting from the left, property value pairs are
%      applied to the GUI before inspect_STORMdata_OpeningFcn gets called.  An
%      unrecognized property name or invalid value makes property application
%      stop.  All inputs are passed to inspect_STORMdata_OpeningFcn via varargin.
%
%      *See GUI Options on GUIDE's Tools menu.  Choose "GUI allows only one
%      instance to run (singleton)".
%
% See also: GUIDE, GUIDATA, GUIHANDLES

% Edit the above text to modify the response to help inspect_STORMdata

% Last Modified by GUIDE v2.5 10-Apr-2019 17:09:05

% Begin initialization code - DO NOT EDIT
gui_Singleton = 0;
gui_State = struct('gui_Name',       mfilename, ...
                   'gui_Singleton',  gui_Singleton, ...
                   'gui_OpeningFcn', @inspect_STORMdata_OpeningFcn, ...
                   'gui_OutputFcn',  @inspect_STORMdata_OutputFcn, ...
                   'gui_LayoutFcn',  [] , ...
                   'gui_Callback',   []);
if nargin && ischar(varargin{1})
    gui_State.gui_Callback = str2func(varargin{1});
end

if nargout
    [varargout{1:nargout}] = gui_mainfcn(gui_State, varargin{:});
else
    gui_mainfcn(gui_State, varargin{:});
end
% End initialization code - DO NOT EDIT


function inspect_STORMdata_OpeningFcn(hObject, ~, handles, varargin)
handles.output = hObject;

% Get data
handles.datastruct = varargin{1};
if isempty(handles.datastruct) || ~isfield(handles.datastruct, 'data')
    error('No data provided, or format doesn''t check out');
end

if numel(varargin) > 1
    handles.cullinds = varargin{2};
    handles.culling_enabled = true;
else
    handles.cullinds = [];
    handles.culling_enabled = false;
end

if isfield(handles.datastruct, 'imageref') %arg was an imagestruct
    handles.istruct = handles.datastruct;
    if isempty(handles.istruct.data)
        handles.istruct.data = load(lab_path(handles.istruct.data_fname));
    end
    handles.datastruct = handles.istruct.data;
else
    handles.istruct = imagestruct_default(handles.datastruct);
end

handles.data = handles.datastruct.data;
handles.nchannel = numel(handles.data);


s = size(handles.data{1});
handles.maxmov = s(1);
handles.maxframe = s(2);

set(handles.firstframe_edit, 'String' , '1');
set(handles.lastframe_edit, 'String', num2str(handles.maxframe));
set(handles.firstmovie_edit, 'String', '1');
set(handles.lastmovie_edit, 'String', num2str(handles.maxmov));

fields = fieldnames(handles.data{1});
fields = vertcat({'time'}, fields(:));
fields = vertcat({'solid'}, fields(:));
set(handles.color_by_menu, 'String', fields);

% get preliminary imagestruct and reconstruction
set(handles.units_text, 'String', ['Units: ', handles.istruct.units]);

set(handles.psize_edit, 'String', num2str(handles.istruct.psize));

set(handles.cmax1_edit, 'String', num2str(handles.istruct.cmax(1)));

set(handles.color1_edit, 'String', handles.istruct.color(1));

set(handles.psf1_edit, 'String', num2str(handles.istruct.sigmablur(1)));


% set up axes for reconstruction
% Only the part of the image that is on screen gets rendered (see
% render_view), so start with a tiny placeholder that spans the full field
% of view to set up the axes limits.
r_axes = axes('Parent', handles.image_panel, 'Units', 'Normalized',...
                'Position', [0.02, 0.02, .96, .96]);
handles.r_axes = r_axes;
full = handles.istruct.imageref;
handles.im = imshow(zeros(2, 2, 3, 'single'), ...
                imref2d([2 2], full.XWorldLimits, full.YWorldLimits), ...
                'Parent', r_axes, 'Border', 'tight');
handles.Itoshow = handles.im.CData;
handles.view_key = [];
h = zoom(r_axes);
h.Enable = 'on';
% zoom to exactly the rectangle drawn (the image area changes shape to fit),
% instead of MATLAB's default of keeping the image area's shape
h.ActionPreCallback = @(obj, evd) pre_zoom_free_aspect(evd.Axes);
h.ActionPostCallback = @(obj, evd) post_zoom_free_aspect(evd.Axes);
hp = pan(handles.figure1);
hp.ActionPreCallback = @(obj, evd) pre_zoom_callback(evd.Axes);
hp.ActionPostCallback = @(obj, evd) view_changed(evd.Axes);
axis(r_axes, 'equal','off');
r_axes.XLimMode = 'manual'; r_axes.YLimMode = 'manual';

% Re-render whenever the visible region changes by any means (zoom, pan,
% scroll wheel, axes toolbar, ...). A short timer waits until the change is
% finished so the image is not re-rendered many times while dragging.
render_timer = timer('StartDelay', 0.3, 'ExecutionMode', 'singleShot', ...
    'TimerFcn', @(~, ~) timed_view_changed(handles.figure1));
setappdata(handles.figure1, 'render_timer', render_timer);
addlistener(r_axes, {'XLim', 'YLim'}, 'PostSet', ...
    @(~, ~) schedule_view_changed(handles.figure1));
addlistener(handles.figure1, 'ObjectBeingDestroyed', ...
    @(~, ~) delete_render_timer(render_timer));
handles.pts = [];
handles.cbar = [];

% axes for npoints histograms
handles.npts1_axes = axes('Parent', handles.nperframe_panel, 'Units', 'Normalized',...
                'OuterPosition', [0, 0, 1, .5]);
npts1 = arrayfun(@(s) numel(s.x), handles.data{1});
histogram(handles.npts1_axes, npts1(:));

% axes for vals histogram
handles.vals_axes = axes('Parent', handles.vals_panel, 'Units', 'Normalized', ...
                'OuterPosition', [0 0 1 1]);
handles.vals_hist = [];

if handles.nchannel > 1
    set(handles.psf2_edit, 'String', num2str(handles.istruct.sigmablur(2)));
    set(handles.cmax2_edit, 'String', num2str(handles.istruct.cmax(2)));
    set(handles.color2_edit, 'String', handles.istruct.color(2));
    handles.npts2_axes = axes('Parent', handles.nperframe_panel, 'Units', 'Normalized',...
                    'OuterPosition', [0, 0.5, 1, .5]);
    npts2 = arrayfun(@(s) numel(s.x), handles.data{2});
    histogram(handles.npts2_axes, npts2(:));
else
    set(handles.reconstruct_ch2_checkbox, 'Value', false);
    disable_uielements = {'psf2_edit', 'cmax2_edit', 'color2_edit',...
        'reconstruct_ch2_checkbox', 'overlay_ch2_checkbox'};
    for i = 1:numel(disable_uielements)
        set(handles.(disable_uielements{i}), 'Enable', 'off');
    end
end

handles.auto_color = get(handles.pts_autocolor_checkbox, 'Value');

% setup Marker popup menu
set(handles.Marker_popup, 'String', {'+', 'o', '*', '.', 'x', 'square',...
    'diamond', 'v', '^', '>', '<', 'pentagram', 'hexagram', 'none'});
set(handles.Marker_popup, 'Value', 4);

% set up colormap popup menu. AFAIK there's no programmatic way to get the colormap list
maps = {'parula', 'jet', 'hsv', 'hot', 'cool', 'spring', 'summer', 'autumn',...
    'winter', 'gray', 'bone', 'copper', 'pink', 'lines', 'colorcube', 'prism',...
    'flag', 'white'};
set(handles.colormap_popup, 'String', maps);
set(handles.colormap_popup, 'Value', 1);

% controls for showing the color-by values as an average per pixel
handles = add_average_controls(handles);

guidata(hObject, handles);

% render the initial view and put initial scale bar
% this has to be done after handles are set
render_view(handles, true);
post_zoom_callback(r_axes, handles.istruct.units);
setappdata(handles.figure1, 'last_limits', [r_axes.XLim, r_axes.YLim]);

function varargout = inspect_STORMdata_OutputFcn(~, ~, handles)
varargout{1} = handles.output;


% My functions
% Callback to delete old scalebar before a zoom event
function pre_zoom_callback(ax) % takes the axes of the zoom
c = ax.Children;
for i = 1:numel(c)
    switch class(c(i))
        case {'matlab.graphics.primitive.Patch', 'matlab.graphics.primitive.Text'}
            delete(c(i));
    end
end

% Callback to draw new scalebar after zoom event
function post_zoom_callback(ax, units)
newxlim = ax.XLim;
newylim = ax.YLim;
newlim = max(diff(newxlim), diff(newylim));
newscalebarlen = round(newlim/10, 1, 'significant');
newscalebarmag = 10.^(floor(log10(newscalebarlen)));
if (newscalebarlen/newscalebarmag > 6)
    newscalebarmag = 10*newscalebarmag;
    newscalebarlen = newscalebarmag;
elseif (newscalebarlen/newscalebarmag > 2)
    newscalebarlen = newscalebarmag*5;
end

if strcmp(units, 'nm') && newscalebarmag > 500 % go to um
    labeltext = [num2str(newscalebarlen / 1000), ' {\mu}m'];
else
    labeltext = [num2str(newscalebarlen), ' ', units];
end

left = newxlim(1) + newlim/50;
right = left + newscalebarlen;
top = newylim(1) + newlim/50;
bottom = top + newlim/50;

patch(ax, [left, right, right, left], [bottom, bottom, top, top], 'w');
text(ax, left, (bottom + top)/2, labeltext, 'Interpreter', 'tex');

ax.XLim = newxlim;
ax.YLim = newylim;

handles = guidata(ax);
if ~isempty(handles.vals_hist) && get(handles.update_hist_box, 'Value')
    inds = handles.x > newxlim(1) & handles.x < newxlim(2) & ...
            handles.y > newylim(1) & handles.y < newylim(2);
    handles.vals_hist = histogram(handles.vals_axes, handles.c(inds));
end

% With square pixels (DataAspectRatio 1:1), MATLAB's zoom tool expands the
% rectangle you draw to keep the current shape of the image area. To zoom to
% exactly the drawn rectangle: during the zoom, pin the axes to the area the
% image currently fills (so nothing moves on screen) and let the aspect ratio
% float; afterwards restore square pixels, and the image area reshapes to
% fit the new region.
function pre_zoom_free_aspect(ax)
pre_zoom_callback(ax);
p = getpixelposition(ax);
r = diff(ax.XLim)/diff(ax.YLim); % width/height of visible region
if p(3)/p(4) > r
    box = [p(1) + (p(3) - p(4)*r)/2, p(2), p(4)*r, p(4)];
else
    box = [p(1), p(2) + (p(4) - p(3)/r)/2, p(3), p(3)/r];
end
setappdata(ax, 'normal_position', ax.Position);
setpixelposition(ax, box);
ax.DataAspectRatioMode = 'auto';
ax.PlotBoxAspectRatioMode = 'auto';

function post_zoom_free_aspect(ax)
if isappdata(ax, 'normal_position')
    ax.Units = 'normalized';
    ax.Position = getappdata(ax, 'normal_position');
end
ax.DataAspectRatio = [1 1 1];
view_changed(ax);

% Called after the visible region changed: redraw scale bar, re-render image
function view_changed(ax)
fig = ancestor(ax, 'figure');
if isappdata(fig, 'in_view_update') && getappdata(fig, 'in_view_update')
    return
end
setappdata(fig, 'in_view_update', true);
cleanup = onCleanup(@() setappdata(fig, 'in_view_update', false));
handles = guidata(ax);
pre_zoom_callback(ax);
post_zoom_callback(ax, handles.istruct.units);
setappdata(fig, 'last_limits', [ax.XLim, ax.YLim]);
render_view(guidata(ax));

% axes limits changed: (re)start the timer, so we render once changes stop
function schedule_view_changed(fig)
if ~isvalid(fig) || (isappdata(fig, 'in_view_update') && getappdata(fig, 'in_view_update'))
    return
end
t = getappdata(fig, 'render_timer');
if ~isempty(t) && isvalid(t)
    stop(t);
    start(t);
end

function timed_view_changed(fig)
if ~isvalid(fig)
    return
end
handles = guidata(fig);
ax = handles.r_axes;
if isequal(getappdata(fig, 'last_limits'), [ax.XLim, ax.YLim])
    return % nothing changed (or already handled by the zoom/pan callback)
end
view_changed(ax);

function delete_render_timer(t)
if isvalid(t)
    stop(t);
    delete(t);
end

% Visible part of the data, in world units: [left right top bottom]
function win = visible_window(handles)
full = handles.istruct.imageref;
xl = handles.r_axes.XLim;
yl = handles.r_axes.YLim;
win = [max(xl(1), full.XWorldLimits(1)), min(xl(2), full.XWorldLimits(2)), ...
       max(yl(1), full.YWorldLimits(1)), min(yl(2), full.YWorldLimits(2))];

% Render only the visible region, with pixels no smaller than psize and no
% smaller than one screen pixel, so memory use stays about the size of the
% screen no matter how large the field of view or how small psize is.
% FORCE re-renders even if the view did not change (e.g. new cmax).
function handles = render_view(handles, force)
if nargin < 2
    force = false;
end
win = visible_window(handles);
if win(2) <= win(1) || win(4) <= win(3)
    return % panned completely off the data
end

psize = handles.istruct.psize;
axpix = getpixelposition(handles.r_axes);
axpix = max(axpix(3:4), [100 100]);
dpsize = max([psize, (win(2) - win(1))/axpix(1), (win(4) - win(3))/axpix(2)]);

key = [win, dpsize, psize];
if ~force && isequal(key, handles.view_key)
    return
end

% render a margin around the visible region so the blur at the edges is
% right and small pans do not show empty borders
full = handles.istruct.imageref;
margin = 3*max(handles.istruct.sigmablur) + 2*dpsize;
rwin = [max(win(1) - margin, full.XWorldLimits(1)), min(win(2) + margin, full.XWorldLimits(2)), ...
        max(win(3) - margin, full.YWorldLimits(1)), min(win(4) + margin, full.YWorldLimits(2))];
is = handles.istruct;
is.imageref = default_iref(rwin, dpsize);

try
    [Merge, I] = imerge_from_imagestruct(is);
catch ME
    if strcmp(ME.identifier, 'smlm:notEnoughMemory')
        errordlg(ME.message, 'Not enough memory', 'modal');
        return % keep showing the previous image
    end
    rethrow(ME);
end

handles.Merge = Merge;
handles.I = I;
handles.view_iref = is.imageref;
handles.view_key = key;
if dpsize > psize*(1 + 1e-6)
    title_str = sprintf('Shown at %.3g %s/pixel (zoom in to see %.3g %s pixels)', ...
        dpsize, is.units, psize, is.units);
else
    title_str = sprintf('Shown at %.3g %s/pixel', psize, is.units);
end
set(handles.image_panel, 'Title', title_str);
handles = redraw_image(handles);

% Pick the merged image or a single channel, according to the checkboxes
function Itoshow = choose_image(handles, Merge, I)
usechan = zeros(1,handles.nchannel);
usechan(1) = get(handles.reconstruct_ch1_checkbox, 'Value');
usechan(2) = get(handles.reconstruct_ch2_checkbox, 'Value');
if all(usechan)
    Itoshow = Merge;
elseif ~any(usechan)
    Itoshow = zeros(size(Merge), 'like', Merge);
else
    ind = find(usechan);
    Itoshow = I{ind(1)};
end

function [firstmov, lastmov, firstframe, lastframe] = check_datarange(handles)
firstmov = round(str2double(get(handles.firstmovie_edit, 'String')));
lastmov =  round(str2double(get(handles.lastmovie_edit, 'String')));
firstframe = round(str2double(get(handles.firstframe_edit, 'String')));
lastframe = round(str2double(get(handles.lastframe_edit, 'String')));

if firstmov < 1
    firstmov = 1;
elseif firstmov > handles.maxmov
    firstmov = handles.maxmov;
end

if lastmov < 1
    lastmov = 1;
elseif lastmov > handles.maxmov
    lastmov = handles.maxmov;
end

if firstframe < 1
    firstframe = 1;
elseif firstframe > handles.maxframe
    firstframe = handles.maxframe;
end

if lastframe < 1
    lastframe = 1;
elseif lastframe > handles.maxframe
    lastframe = handles.maxframe;
end

if firstmov > lastmov
    lastmov = firstmov;
end

if firstframe > lastframe
    lastframe = firstframe;
end

set(handles.firstmovie_edit, 'String', firstmov)
set(handles.lastmovie_edit, 'String', lastmov)
set(handles.firstframe_edit, 'String', firstframe)
set(handles.lastframe_edit, 'String', lastframe)

function update_caxis(handles)
ax = handles.r_axes;
avg_vals = [];
if ~isempty(handles.avg)
    avg_vals = handles.avg.mean(~isnan(handles.avg.mean));
end

if handles.auto_color && ~isempty(avg_vals)
    % average map: 1st to 99th percentile of the pixel averages (sparse
    % pixels at the edges can have extreme values)
    s = sort(avg_vals);
    cx = s(max(1, round([0.01, 0.99]*numel(s))))';
    if cx(2) <= cx(1)
        cx = cx + [-0.5, 0.5]*max(abs(cx(1))*1e-3, eps);
    end
    caxis(ax, cx);
    set(handles.pts_cmin_edit, 'String', num2str(cx(1)));
    set(handles.pts_cmax_edit, 'String', num2str(cx(2)));
elseif handles.auto_color
    caxis(ax, 'auto');
    [cx] = caxis(ax);
    set(handles.pts_cmin_edit, 'String', num2str(cx(1)));
    set(handles.pts_cmax_edit, 'String', num2str(cx(2)));
else
    cmin = str2double(get(handles.pts_cmin_edit, 'String'));
    cmax = str2double(get(handles.pts_cmax_edit, 'String'));
    cmax = max(cmax, cmin*(1.00001)); 
    set(handles.pts_cmax_edit, 'String', num2str(cmax));

    caxis(ax, [cmin, cmax]);
end
recolor_average_map(handles);


% This is awful. Rewrite from scratch? Making all the uielements
% call the same callback was a mistake.
function reconstruct_Callback(hObject, ~, handles) %#ok<*DEFNU>
newdatarange = false;
newptsdata = false;
redrawpoints = false;
newptscolors = false;
switch hObject.Tag
    case {'firstmovie_edit', 'lastmovie_edit',...
            'firstframe_edit', 'lastframe_edit'}
        newdatarange = true;
        newptsdata = true;
        redrawpoints = true;
    case {'overlay_ch1_checkbox', 'overlay_ch2_checkbox', 'color_by_menu', 'show_as_popup'}
        newptsdata = true;
        redrawpoints = true;
end

% newptsdata should only be true if at least one of the checkboxes is true
if newptsdata
    newptsdata = get(handles.overlay_ch1_checkbox, 'Value') ||...
        get(handles.overlay_ch2_checkbox, 'Value');
end
if redrawpoints
    redrawpoints = get(handles.overlay_ch1_checkbox, 'Value') ||...
        get(handles.overlay_ch2_checkbox, 'Value');
    if ~redrawpoints % clear points
        handles = clear_average_map(handles);
        delete(handles.pts);
        if ~isempty(handles.vals_hist)
            delete(handles.vals_hist)
            handles.vals_hist = [];
        end
        handles.pts = [];
    end
end

if newdatarange % update image
    [firstmov, lastmov, firstframe, lastframe] = check_datarange(handles);
    for i = 1:handles.nchannel
        if firstmov == lastmov
            handles.data{i} = handles.datastruct.data{i}(firstmov, firstframe:lastframe);
        else
            firstchunk = handles.datastruct.data{i}(firstmov, firstframe:end);
            lastchunk = handles.datastruct.data{i}(lastmov, 1:lastframe);
            otherstuff = handles.datastruct.data{i}((firstmov+1):(lastmov -1),:);
            handles.data{i} = [firstchunk(:)', otherstuff(:)', lastchunk(:)'];
        end
    end
    
    handles.istruct.data.data = handles.data;

    npts1 = arrayfun(@(s) numel(s.x), handles.data{1});
    histogram(handles.npts1_axes, npts1(:));
    if handles.nchannel > 1
        npts2 = arrayfun(@(s) numel(s.x), handles.data{2});
        histogram(handles.npts2_axes, npts2(:));
    end
end

if newptsdata % update which points are here
    handles.x = [];
    handles.y = [];
    c_ind = get(handles.color_by_menu, 'Value');
    color_by = get(handles.color_by_menu, 'String');
    color_by = color_by{c_ind};
    switch color_by
        case 'solid'
            handles.c = [1 0 0];
            set(handles.pts_cmin_edit, 'Enable', 'off');
            set(handles.pts_cmax_edit, 'Enable', 'off');
            if ~isempty(handles.vals_hist)
                delete(handles.vals_hist);
                handles.vals_hist = [];
            end
            c_field = false;
            c_time = false;
        case 'time'
            c_time = true;
            c_field = false;
            set(handles.pts_cmin_edit, 'Enable', 'on');
            set(handles.pts_cmax_edit, 'Enable', 'on');
        otherwise
            c_field = true;
            c_time = false;
            set(handles.pts_cmin_edit, 'Enable', 'on');
            set(handles.pts_cmax_edit, 'Enable', 'on');
    end
    if get(handles.overlay_ch1_checkbox, 'Value')
        d = handles.data{1}'; % transpose puts frames in right order for single-index
        set(handles.overlay_ch2_checkbox, 'Value', 0);
    elseif get(handles.overlay_ch2_checkbox, 'Value')
        d = handles.data{2}'; % transpose puts frames in right order for single-index
        set(handles.overlay_ch1_checkbox, 'Value', 0);
    else
        d = struct('x', -1, 'y', -1, color_by, 0);
    end
    handles.x = [d(:).x];
    handles.y = [d(:).y];
    if c_field
        handles.c = [d(:).(color_by)];
    elseif c_time
        handles.c = zeros(size(handles.x));
        ndone = 0;
        for i = 1:numel(d)
            nnew = numel(d(i).x);
            handles.c(ndone + (1:nnew)) = i;
            ndone = ndone + nnew;
        end
    end
end

if newdatarange
    handles = render_view(handles, true);
end

if redrawpoints
    markers = get(handles.Marker_popup, 'String');
    handles.m = markers{get(handles.Marker_popup, 'Value')};
    handles.markersize = str2double(get(handles.MarkerSize_edit, 'String')).^2;

    avg_mode = get(handles.show_as_popup, 'Value') == 2;
    if avg_mode % average per pixel instead of points
        if ~isempty(handles.pts)
            delete(handles.pts);
            handles.pts = [];
        end
        handles = update_average_map(handles);
    else
        handles = clear_average_map(handles);
    end

    if avg_mode
        % (handled above)
    elseif isempty(handles.pts)
        hold(handles.r_axes, 'on');
        handles.pts = scatter(handles.r_axes, handles.x, handles.y, handles.markersize, ...
            handles.c, 'Marker', handles.m);
    elseif ~isempty(handles.x)
        set(handles.pts, 'Xdata', handles.x, 'Ydata', handles.y,...
            'CData', handles.c, 'Marker', handles.m, 'SizeData', handles.markersize);
    else
        delete(handles.pts);
        handles.pts = [];
    end

    if avg_mode && ~isempty(handles.avg)
        handles.vals_hist = histogram(handles.vals_axes, average_hist_values(handles));
    elseif avg_mode && ~isempty(handles.vals_hist)
        delete(handles.vals_hist)
        handles.vals_hist = [];
    elseif ~isempty(handles.x) && numel(handles.c) == numel(handles.x)
        if get(handles.update_hist_box, 'Value')
            xlim = handles.r_axes.XLim;
            ylim = handles.r_axes.YLim;
            inds = handles.x > xlim(1) & handles.x < xlim(2) & ...
                handles.y > ylim(1) & handles.y < ylim(2);
            handles.vals_hist = histogram(handles.vals_axes, handles.c(inds));
        else
            handles.vals_hist = histogram(handles.vals_axes, handles.c);
        end
    elseif ~isempty(handles.vals_hist)
        delete(handles.vals_hist)
        handles.vals_hist = [];
    end

    
    if size(handles.c) == size(handles.x)
        handles.cbar = colorbar('peer', handles.r_axes);
    elseif ~isempty(handles.cbar)
        colorbar(handles.cbar, 'off');
        handles.cbar = [];
    end
end

update_caxis(handles);

guidata(hObject, handles);

function handles = redraw_image(handles)
% Figure out which image
if ~isfield(handles, 'Merge')
    return % nothing rendered yet
end
Itoshow = choose_image(handles, handles.Merge, handles.I);

% do the drawing. XData/YData are the centers of the first and last pixels
ir = handles.view_iref;
hx = ir.PixelExtentInWorldX/2;
hy = ir.PixelExtentInWorldY/2;
set(handles.im, 'CData', Itoshow, ...
    'XData', ir.XWorldLimits + [hx, -hx], 'YData', ir.YWorldLimits + [hy, -hy]);

handles.Itoshow = Itoshow;
guidata(handles.figure1, handles);

% Save the region currently in view, rendered at the full pixel size psize
% (the screen may show it with coarser pixels when zoomed out)
function save_button_Callback(~, ~, handles)
fname = get(handles.image_fname_edit, 'String');
win = visible_window(handles);
if win(2) <= win(1) || win(4) <= win(3)
    errordlg('No data in view to save.', 'Save image', 'modal');
    return
end
psize = handles.istruct.psize;
nx = ceil((win(2) - win(1))/psize);
ny = ceil((win(4) - win(3))/psize);
% render with a margin (so blur at the edges is right), then crop it off
m = ceil(3*max(handles.istruct.sigmablur)/psize);
is = handles.istruct;
is.imageref = default_iref([win(1) - m*psize, win(1) + (nx + m)*psize, ...
                            win(3) - m*psize, win(3) + (ny + m)*psize], psize);
try
    [Merge, I] = imerge_from_imagestruct(is);
catch ME
    if strcmp(ME.identifier, 'smlm:notEnoughMemory')
        errordlg(['Could not save the image: ', ME.message], 'Not enough memory', 'modal');
        return
    end
    rethrow(ME);
end
Isave = choose_image(handles, Merge, I);
clear Merge I
Isave = Isave(m + (1:ny), m + (1:nx), :);
what = 'image';
if ~isempty(handles.avg_im) && isgraphics(handles.avg_im)
    % average per pixel is shown: put it on top, as on screen
    Isave = overlay_average_map(handles, Isave, ...
        win(1) + ((1:nx) - 0.5)*psize, win(3) + ((1:ny) - 0.5)*psize);
    what = sprintf('image with average %s map (%.3g %s pixels)', ...
        handles.avg.field, handles.avg.psize, is.units);
end
% 8-bit, as imwrite used to produce from the (double) images before; imwrite
% cannot write single-precision images to TIFF
imwrite(im2uint8(Isave), fname);
fprintf('Saved %d x %d pixel %s (%.3g %s/pixel) to %s\n', nx, ny, what, psize, is.units, fname);

function I = overlay_average_map(handles, I, xc, yc)
% Draw the average map, as displayed (colors and transparency), over image I
% whose pixel centers are at xc (columns) and yc (rows). Each pixel of I gets
% the map pixel its center falls in.
a = handles.avg;
rgb = get(handles.avg_im, 'CData');
alpha = get(handles.avg_im, 'AlphaData');
if isscalar(alpha)
    alpha = alpha*ones(size(rgb, 1), size(rgb, 2), 'like', rgb);
end
ix = floor((xc - (a.x(1) - a.psize/2))/a.psize) + 1;
iy = floor((yc - (a.y(1) - a.psize/2))/a.psize) + 1;
inx = ix >= 1 & ix <= numel(a.x);
iny = iy >= 1 & iy <= numel(a.y);
A = zeros(numel(yc), numel(xc), 'single');
C = zeros(numel(yc), numel(xc), 3, 'single');
A(iny, inx) = alpha(iy(iny), ix(inx));
C(iny, inx, :) = rgb(iy(iny), ix(inx), :);
I = single(I);
if size(I, 3) == 1
    I = repmat(I, 1, 1, 3);
end
I = A.*C + (1 - A).*I;

function save_imagestruct_pushbutton_Callback(hObject, eventdata, handles)
fname = get(handles.istruct_fname_edit, 'String');
is = handles.istruct;
save(fname, '-struct','is');

function imagestruct_to_workspace_pushbutton_Callback(hObject, ~, handles)
vname = get(handles.istruct_varname_edit, 'String');
is = handles.istruct;
try
    q = evalin('base', vname);
    %if you get to here, there is a var vname in base
    answer = questdlg(...
        sprintf('Are you sure you want to overwrite variable %s in base workspace?', vname),...
        'Overwrite?', 'Yes', 'Cancel', 'Cancel');
    if strcmp(answer, 'Yes')
        assignin('base', vname, is);
    end
catch % no var vname in base, proceed
    assignin('base', vname, is);
end

function new_istruct_field_num(hObject, handles, fieldname, chan)
newval = str2double(get(hObject, 'String'));
handles.istruct.(fieldname)(chan) = newval;

% change the pixel size necessitates changing the imageref, too
if strcmp(fieldname, 'psize')
    handles.istruct.imageref = default_iref(handles.data{1}, newval);
end

guidata(hObject, handles);
render_view(handles, true);

function new_istruct_field_str(hObject, handles, fieldname, chan)
newval = get(hObject, 'String');
handles.istruct.(fieldname)(chan) = newval;

guidata(hObject, handles);
render_view(handles, true);

function cmax1_edit_Callback(hObject, ~, handles)
new_istruct_field_num(hObject,handles,'cmax', 1);

function cmax2_edit_Callback(hObject, ~, handles)
new_istruct_field_num(hObject,handles,'cmax', 2);

function psf1_edit_Callback(hObject, ~, handles)
new_istruct_field_num(hObject, handles, 'sigmablur', 1);

function psf2_edit_Callback(hObject, ~, handles)
new_istruct_field_num(hObject, handles, 'sigmablur', 2);

function psize_edit_Callback(hObject, ~, handles)
new_istruct_field_num(hObject, handles, 'psize', 1);

function color1_edit_Callback(hObject, ~, handles)
new_istruct_field_str(hObject,handles,'color', 1);

function color2_edit_Callback(hObject, ~, handles)
new_istruct_field_str(hObject,handles,'color', 2);

function reconstruct_checkbox_Callback(~, ~, handles)
redraw_image(handles);

function pts_autocolor_checkbox_Callback(hObject, ~, handles)
handles.auto_color = get(hObject, 'Value');
guidata(hObject, handles);
update_caxis(handles);

function pts_cmin_edit_Callback(hObject, ~, handles)
set(handles.pts_autocolor_checkbox, 'Value', 0);
handles.auto_color = 0;
guidata(hObject, handles);
update_caxis(handles);

function pts_cmax_edit_Callback(hObject, ~, handles)
set(handles.pts_autocolor_checkbox, 'Value', 0);
handles.auto_color = 0;
guidata(hObject, handles);
update_caxis(handles);

function update_hist_box_Callback(hObject, ~, handles)
if ~isempty(handles.vals_hist) && ~isempty(handles.avg)
    handles.vals_hist = histogram(handles.vals_axes, average_hist_values(handles));
    guidata(hObject, handles);
elseif ~isempty(handles.vals_hist)
    if get(hObject, 'Value')
        xlim = handles.r_axes.XLim;
        ylim = handles.r_axes.YLim;
        inds = handles.x > xlim(1) & handles.x < xlim(2) & ...
            handles.y > ylim(1) & handles.y < ylim(2);
        handles.vals_hist = histogram(handles.vals_axes, handles.c(inds));
    else
        handles.vals_hist = histogram(handles.vals_axes, handles.c);
    end
end

function MarkerSize_edit_Callback(hObject, ~, handles)
msize = str2double(get(hObject, 'String')).^2;
if ~isempty(handles.pts)
    set(handles.pts, 'SizeData', msize);
end

function Marker_popup_Callback(hObject, ~, handles)
markers = get(hObject, 'String');
m = markers{get(hObject, 'Value')};
if ~isempty(handles.pts)
    set(handles.pts, 'Marker', m);
end

function colormap_popup_Callback(hObject, ~, handles)
maps = get(hObject, 'String');
map = maps{get(hObject, 'Value')};
colormap(handles.r_axes, map);
recolor_average_map(handles);


% ---- average per pixel ----------------------------------------------------
% With "show as: average per pixel", the color-by value of the overlay points
% (z, time, or any fit parameter) is averaged in square pixels of its own size
% and shown with the colormap and color scale above. Pixels with fewer than
% "min. count" points are transparent (the rendered image shows through) or
% black. "Brightness by count" fades pixels with few points (towards
% transparent or black); pixels with at least the 90th percentile of counts
% are shown at full strength.

function handles = add_average_controls(handles)
p = handles.uipanel5;
fs = {'FontUnits', handles.text16.FontUnits, 'FontSize', handles.text16.FontSize};
cb = @(name) @(h, e) inspect_STORMdata(name, h, e, guidata(h));
mk = @(style, str, pos, tag, varargin) uicontrol(p, 'Style', style, 'String', str, ...
    'Units', 'normalized', 'Position', pos, 'Tag', tag, fs{:}, varargin{:});
mk('text', 'Show as:', [0.016 0.265 0.21 0.045], 'show_as_text', 'HorizontalAlignment', 'left');
handles.show_as_popup = mk('popupmenu', {'points', 'average per pixel'}, ...
    [0.242 0.25 0.6 0.067], 'show_as_popup', 'Callback', cb('reconstruct_Callback'), ...
    'Tooltip', 'Show the color-by value of the points, or its average in each pixel');
mk('text', 'Pixel size:', [0.016 0.175 0.22 0.045], 'avg_psize_text', 'HorizontalAlignment', 'left');
handles.avg_psize_edit = mk('edit', num2str(2*handles.istruct.psize), ...
    [0.242 0.165 0.2 0.065], 'avg_psize_edit', 'Callback', cb('average_controls_Callback'), ...
    'Tooltip', sprintf('Pixel size of the average map (%s)', handles.istruct.units));
mk('text', 'Min. count:', [0.47 0.175 0.25 0.045], 'avg_mincount_text', 'HorizontalAlignment', 'left');
handles.avg_mincount_edit = mk('edit', '1', [0.73 0.165 0.2 0.065], 'avg_mincount_edit', ...
    'Callback', cb('average_controls_Callback'), ...
    'Tooltip', 'Pixels with fewer points than this are shown as empty');
handles.avg_black_checkbox = mk('checkbox', 'Empty pixels black', [0.03 0.09 0.95 0.06], ...
    'avg_black_checkbox', 'Value', 0, 'Callback', cb('average_controls_Callback'), ...
    'Tooltip', 'Off: empty pixels are transparent, so the rendered image shows through');
handles.avg_brightness_checkbox = mk('checkbox', 'Brightness by count', [0.03 0.02 0.95 0.06], ...
    'avg_brightness_checkbox', 'Value', 0, 'Callback', cb('average_controls_Callback'), ...
    'Tooltip', 'Fade pixels with few points (full strength at the 90th percentile of counts)');
uicontrol(handles.figure1, 'Style', 'pushbutton', 'String', 'Map to workspace as:', ...
    'Units', 'normalized', 'Position', [0.781 0.47 0.122 0.034], fs{:}, ...
    'Tag', 'avgmap_to_workspace_pushbutton', 'Callback', cb('avgmap_to_workspace_Callback'));
handles.avgmap_varname_edit = uicontrol(handles.figure1, 'Style', 'edit', 'String', 'avgmap', ...
    'Units', 'normalized', 'Position', [0.905 0.473 0.088 0.028], fs{:}, ...
    'Tag', 'avgmap_varname_edit');
% 3D view of the localizations in view (data with z)
has_z = isfield(handles.data{1}, 'z');
oo = {'off', 'on'};
handles.view3d_button = uicontrol(handles.figure1, 'Style', 'pushbutton', 'String', 'View in 3D...', ...
    'Units', 'normalized', 'Position', [0.781 0.43 0.212 0.034], fs{:}, 'Tag', 'view3d_button', ...
    'Enable', oo{1 + has_z}, 'Callback', cb('view3d_button_Callback'), ...
    'Tooltip', ['3D view of the localizations in view, in the movie/frame range shown ' ...
    '(channel of the point overlay, else channel 1)']);
handles.avg = [];
handles.avg_im = [];

function average_controls_Callback(hObject, ~, handles)
if get(handles.show_as_popup, 'Value') == 2 && ~isempty(handles.avg_im)
    if any(strcmp(hObject.Tag, {'avg_psize_edit', 'avg_mincount_edit'}))
        handles = update_average_map(handles); % new pixels
        if ~isempty(handles.avg)
            handles.vals_hist = histogram(handles.vals_axes, average_hist_values(handles));
        end
    end
    guidata(hObject, handles);
    update_caxis(handles); % recolors the map
end

function handles = clear_average_map(handles)
if ~isempty(handles.avg_im) && isgraphics(handles.avg_im)
    delete(handles.avg_im);
end
handles.avg_im = [];
handles.avg = [];

function handles = update_average_map(handles)
% average of the color-by values (handles.c) of the overlay points in each pixel
handles = clear_average_map(handles);
if isempty(handles.x) || numel(handles.c) ~= numel(handles.x)
    warndlg('Choose a value to average (e.g. z) under "color by".', ...
        'Average per pixel', 'replace');
    return
end
ps = str2double(get(handles.avg_psize_edit, 'String'));
if ~(ps > 0)
    ps = 2*handles.istruct.psize;
end
set(handles.avg_psize_edit, 'String', num2str(ps));
mincount = round(str2double(get(handles.avg_mincount_edit, 'String')));
if ~(mincount >= 1)
    mincount = 1;
end
set(handles.avg_mincount_edit, 'String', num2str(mincount));

% pixels cover the whole field of view, so zooming does not change them
full = handles.istruct.imageref;
x0 = full.XWorldLimits(1);
y0 = full.YWorldLimits(1);
nx = max(1, ceil(diff(full.XWorldLimits)/ps));
ny = max(1, ceil(diff(full.YWorldLimits)/ps));
if nx*ny > 16e6
    errordlg(sprintf(['A pixel size of %.3g %s gives %d x %d pixels. ' ...
        'Use a larger pixel size.'], ps, handles.istruct.units, nx, ny), ...
        'Average per pixel', 'modal');
    return
end
v = double(handles.c(:));
ix = floor((handles.x(:) - x0)/ps) + 1;
iy = floor((handles.y(:) - y0)/ps) + 1;
ok = isfinite(v) & ix >= 1 & ix <= nx & iy >= 1 & iy <= ny;
n = accumarray([iy(ok), ix(ok)], 1, [ny, nx]);
m = accumarray([iy(ok), ix(ok)], v(ok), [ny, nx]) ./ n;
m(n < mincount) = NaN;

names = get(handles.color_by_menu, 'String');
chan = 1 + ~get(handles.overlay_ch1_checkbox, 'Value');
handles.avg = struct('mean', m, 'count', n, ...
    'x', x0 + ((1:nx) - 0.5)*ps, 'y', y0 + ((1:ny) - 0.5)*ps, ... % pixel centers
    'psize', ps, 'units', handles.istruct.units, ...
    'field', names{get(handles.color_by_menu, 'Value')}, 'channel', chan, ...
    'min_count', mincount);
% low-level image(): drawn on top of the rendered image, axes unchanged
handles.avg_im = image('Parent', handles.r_axes, ...
    'XData', handles.avg.x([1 end]), 'YData', handles.avg.y([1 end]), ...
    'CData', zeros(ny, nx, 3, 'single'), 'HitTest', 'off');
% (colored by update_caxis -> recolor_average_map)

function recolor_average_map(handles)
% colors from the colormap and color scale; empty pixels transparent or black
if isempty(handles.avg) || isempty(handles.avg_im) || ~isgraphics(handles.avg_im)
    return
end
a = handles.avg;
cl = caxis(handles.r_axes);
cmap = single(colormap(handles.r_axes));
k = size(cmap, 1);
filled = ~isnan(a.mean);
idx = ones(size(a.mean));
idx(filled) = min(max(round((a.mean(filled) - cl(1))/(cl(2) - cl(1))*(k - 1)) + 1, 1), k);
rgb = reshape(cmap(idx, :), [size(idx), 3]);
w = single(filled);
if get(handles.avg_brightness_checkbox, 'Value') && any(filled(:))
    c = sort(a.count(filled));
    cref = c(max(1, ceil(0.9*numel(c)))); % 90th percentile of counts
    w(filled) = min(1, a.count(filled)/cref);
end
if get(handles.avg_black_checkbox, 'Value')
    set(handles.avg_im, 'CData', rgb.*w, 'AlphaData', 1);
else
    set(handles.avg_im, 'CData', rgb, 'AlphaData', w);
end

function vals = average_hist_values(handles)
% pixel averages (those in view, if "update histogram on zoom" is checked)
m = handles.avg.mean;
if get(handles.update_hist_box, 'Value')
    xl = handles.r_axes.XLim;
    yl = handles.r_axes.YLim;
    m = m(handles.avg.y > yl(1) & handles.avg.y < yl(2), ...
          handles.avg.x > xl(1) & handles.avg.x < xl(2));
end
vals = m(~isnan(m));

function avgmap_to_workspace_Callback(~, ~, handles)
if isempty(handles.avg) || isempty(handles.avg_im) || ~isgraphics(handles.avg_im)
    errordlg('Show an average map first ("show as: average per pixel").', ...
        'Average map', 'modal');
    return
end
out = handles.avg;
out.clim = caxis(handles.r_axes);
out.colormap = colormap(handles.r_axes);
out.empty_black = logical(get(handles.avg_black_checkbox, 'Value'));
out.brightness_by_count = logical(get(handles.avg_brightness_checkbox, 'Value'));
out.rgb = get(handles.avg_im, 'CData');     % as shown
out.alpha = get(handles.avg_im, 'AlphaData');
vname = get(handles.avgmap_varname_edit, 'String');
if evalin('base', sprintf('exist(''%s'', ''var'')', vname))
    answer = questdlg(sprintf('Overwrite variable %s in the base workspace?', vname), ...
        'Overwrite?', 'Yes', 'Cancel', 'Cancel');
    if ~strcmp(answer, 'Yes')
        return
    end
end
assignin('base', vname, out);
fprintf('Average map (%s, %d x %d pixels of %.3g %s) saved to variable %s\n', ...
    out.field, numel(out.x), numel(out.y), out.psize, out.units, vname);


function view3d_button_Callback(~, ~, handles)
% 3D view of the localizations in view: the channel of the point overlay
% (else channel 1), in the movie/frame range shown (handles.data), inside
% the visible region; colour by z with this window's colormap
chan = 1;
if handles.nchannel > 1 && get(handles.overlay_ch2_checkbox, 'Value')
    chan = 2;
end
d = handles.data{chan};
if ~isfield(d, 'z')
    errordlg('These localizations have no z.', '3D view', 'modal');
    return
end
win = visible_window(handles);
x = [d.x]; y = [d.y]; z = [d.z];
in = x >= win(1) & x <= win(2) & y >= win(3) & y <= win(4);
maps = get(handles.colormap_popup, 'String');
map = maps{get(handles.colormap_popup, 'Value')};
% colour range: the overlay's, if it is showing z; otherwise automatic
names = get(handles.color_by_menu, 'String');
clim = [];
if strcmp(names{get(handles.color_by_menu, 'Value')}, 'z') && ~isempty(handles.pts) && isgraphics(handles.pts)
    clim = caxis(handles.r_axes);
end
t = sprintf('channel %d, movies %s-%s, frames %s-%s', chan, ...
    get(handles.firstmovie_edit, 'String'), get(handles.lastmovie_edit, 'String'), ...
    get(handles.firstframe_edit, 'String'), get(handles.lastframe_edit, 'String'));
try
    view_localizations_3d(x(in), y(in), z(in), 'Units', handles.istruct.units, ...
        'Colormap', map, 'CLim', clim, 'Title', t);
catch ME
    errordlg(ME.message, '3D view', 'modal');
end
