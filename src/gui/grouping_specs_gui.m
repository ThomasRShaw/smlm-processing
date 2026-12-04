function specs = grouping_specs_gui(specs, resolution, nchannels)
% GROUPING_SPECS_GUI window for setting the grouping options
%    SPECS = GROUPING_SPECS_GUI(SPECS) opens a window to edit the grouping
%    settings SPECS (see GROUPING_DEFAULT) and returns the edited settings
%    when "Return" is pressed. "Cancel" or closing the window returns SPECS
%    unchanged.
%
%    SPECS = GROUPING_SPECS_GUI(SPECS, RESOLUTION, NCHANNELS) also shows the
%    grouping radius each channel would get, using record.resolution
%    (RESOLUTION, [] if not calculated yet) and the number of channels.
%
%    Grouping merges localizations in consecutive frames that are closer
%    than the grouping radius (see GROUPSTORM). The radius is either a
%    multiple of the measured resolution ('auto') or a fixed value. For 3D
%    data, localizations must also be closer than the z radius in z (unless
%    "also require z" is unchecked).

if nargin < 2
    resolution = [];
end
if nargin < 3
    if iscell(resolution) && ~isempty(resolution)
        nchannels = numel(resolution);
    else
        nchannels = 1;
    end
end

specs = validate_grouping_specs(specs);
orig = specs;
hows = {'auto', 'fixed'};
how_labels = {'auto: multiple of resolution', 'fixed radius'};

fig = figure('Name', 'Grouping specs', 'NumberTitle', 'off', 'MenuBar', 'none', ...
    'ToolBar', 'none', 'Units', 'characters', 'Position', [60 15 72 27], ...
    'Resize', 'off', 'Tag', 'grouping_specs_gui', 'HandleVisibility', 'callback', ...
    'CloseRequestFcn', @(~, ~) finish(false));
set(fig, 'DefaultUicontrolUnits', 'characters', 'DefaultUicontrolFontSize', 9);

label = @(str, y) uicontrol(fig, 'Style', 'text', 'String', str, ...
    'HorizontalAlignment', 'left', 'Position', [2 y 44 1.3]);
edit = @(tag, y) uicontrol(fig, 'Style', 'edit', 'Tag', tag, ...
    'Position', [47 y - 0.2 12 1.7], 'Callback', @(~, ~) update());
unitlabel = @(y) uicontrol(fig, 'Style', 'text', 'String', specs.units, ...
    'HorizontalAlignment', 'left', 'Position', [60 y 8 1.3]);

label('grouping radius', 24.6);
h.how = uicontrol(fig, 'Style', 'popupmenu', 'Tag', 'how_menu', 'String', how_labels, ...
    'Value', find(strcmp(hows, specs.how)), 'Position', [2 22.6 44 1.7], ...
    'Callback', @(~, ~) update());

label('x,y: multiple of the resolution (auto)', 20.6);
h.multfac = edit('multfac_edit', 20.6);
label('x,y: radius if no resolution yet (auto)', 18.6);
h.fallback = edit('fallback_groupr_edit', 18.6);
unitlabel(18.6);
label('x,y: fixed radius (fixed)', 16.6);
h.groupr = edit('groupr_edit', 16.6);
unitlabel(16.6);

h.use_z = uicontrol(fig, 'Style', 'checkbox', 'Tag', 'use_z_checkbox', ...
    'String', '3D data: also require z within the z radius', 'Value', logical(specs.use_z), ...
    'Position', [2 14.4 66 1.5], 'Callback', @(~, ~) update(), 'Tooltip', ...
    'Unchecked: group by x and y only (z is averaged). Not used for 2D data.');
label('z: multiple of the z resolution (auto)', 12.4);
h.z_multfac = edit('z_multfac_edit', 12.4);
label('z: radius if no z resolution yet (auto)', 10.4);
h.z_fallback = edit('fallback_z_groupr_edit', 10.4);
unitlabel(10.4);
label('z: fixed radius (fixed)', 8.4);
h.z_groupr = edit('z_groupr_edit', 8.4);
unitlabel(8.4);

h.preview = uicontrol(fig, 'Style', 'text', 'Tag', 'preview_text', ...
    'HorizontalAlignment', 'left', 'Position', [2 2.9 68 4.8]);

uicontrol(fig, 'Style', 'pushbutton', 'String', 'Cancel', 'Tag', 'cancel_button', ...
    'Position', [46 0.6 11 1.8], 'Callback', @(~, ~) finish(false));
uicontrol(fig, 'Style', 'pushbutton', 'String', 'Return', 'Tag', 'return_button', ...
    'Position', [59 0.6 11 1.8], 'Callback', @(~, ~) finish(true));

set(h.multfac, 'String', num2str(specs.multfac));
set(h.fallback, 'String', num2str(specs.fallback_groupr));
set(h.groupr, 'String', num2str(specs.groupr));
set(h.z_multfac, 'String', num2str(specs.z_multfac));
set(h.z_fallback, 'String', num2str(specs.fallback_z_groupr));
set(h.z_groupr, 'String', num2str(specs.z_groupr));
current = specs;
update();

uiwait(fig);
if isvalid(fig)
    delete(fig);
end


    function s = read_fields()
        s = current;
        s.how = hows{get(h.how, 'Value')};
        s.multfac = positive_number(h.multfac, current.multfac);
        s.fallback_groupr = positive_number(h.fallback, current.fallback_groupr);
        s.groupr = positive_number(h.groupr, current.groupr);
        s.use_z = logical(get(h.use_z, 'Value'));
        s.z_multfac = positive_number(h.z_multfac, current.z_multfac);
        s.fallback_z_groupr = positive_number(h.z_fallback, current.fallback_z_groupr);
        s.z_groupr = positive_number(h.z_groupr, current.z_groupr);
    end

    function update()
        current = read_fields();
        auto = strcmp(current.how, 'auto');
        onoff = {'off', 'on'};
        set([h.multfac, h.fallback], 'Enable', onoff{auto + 1});
        set(h.groupr, 'Enable', onoff{~auto + 1});
        usez = current.use_z;
        set([h.z_multfac, h.z_fallback], 'Enable', onoff{(auto && usez) + 1});
        set(h.z_groupr, 'Enable', onoff{(~auto && usez) + 1});
        [r, how_used, rz, zhow_used] = grouping_radii(current, resolution, nchannels);
        lines = cell(1, 2*nchannels);
        for i = 1:nchannels
            lines{2*i - 1} = sprintf('Channel %d: x,y radius %.3g %s  (%s)', i, r{i}, current.units, how_used{i});
            if ~usez
                lines{2*i} = '      z not used';
            else
                lines{2*i} = sprintf('      z radius %.3g %s, if the data have z  (%s)', rz{i}, current.units, zhow_used{i});
            end
        end
        set(h.preview, 'String', lines);
    end

    function finish(ok)
        if ok
            specs = read_fields();
        else
            specs = orig;
        end
        uiresume(fig);
    end
end


function v = positive_number(hedit, old)
% value of edit box HEDIT, or OLD (and reset the box) if not a positive number
v = str2double(get(hedit, 'String'));
if ~isfinite(v) || v <= 0
    v = old;
    set(hedit, 'String', num2str(old));
end
end
