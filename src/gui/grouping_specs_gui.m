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
%    multiple of the measured resolution ('auto') or a fixed value.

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
    'ToolBar', 'none', 'Units', 'characters', 'Position', [60 25 64 17], ...
    'Resize', 'off', 'Tag', 'grouping_specs_gui', 'HandleVisibility', 'callback', ...
    'CloseRequestFcn', @(~, ~) finish(false));
set(fig, 'DefaultUicontrolUnits', 'characters', 'DefaultUicontrolFontSize', 9);

label = @(str, y) uicontrol(fig, 'Style', 'text', 'String', str, ...
    'HorizontalAlignment', 'left', 'Position', [2 y 38 1.3]);
edit = @(tag, y) uicontrol(fig, 'Style', 'edit', 'Tag', tag, ...
    'Position', [42 y - 0.2 12 1.7], 'Callback', @(~, ~) update());

label('grouping radius', 14.6);
h.how = uicontrol(fig, 'Style', 'popupmenu', 'Tag', 'how_menu', 'String', how_labels, ...
    'Value', find(strcmp(hows, specs.how)), 'Position', [2 12.6 40 1.7], ...
    'Callback', @(~, ~) update());

label('multiple of the resolution (auto)', 10.6);
h.multfac = edit('multfac_edit', 10.6);
label('radius if no resolution yet (auto)', 8.6);
h.fallback = edit('fallback_groupr_edit', 8.6);
label('fixed radius (fixed)', 6.6);
h.groupr = edit('groupr_edit', 6.6);
uicontrol(fig, 'Style', 'text', 'String', specs.units, 'HorizontalAlignment', 'left', ...
    'Position', [55 8.6 7 1.3]);
uicontrol(fig, 'Style', 'text', 'String', specs.units, 'HorizontalAlignment', 'left', ...
    'Position', [55 6.6 7 1.3]);

h.preview = uicontrol(fig, 'Style', 'text', 'Tag', 'preview_text', ...
    'HorizontalAlignment', 'left', 'Position', [2 2.9 60 3.2]);

uicontrol(fig, 'Style', 'pushbutton', 'String', 'Cancel', 'Tag', 'cancel_button', ...
    'Position', [38 0.6 11 1.8], 'Callback', @(~, ~) finish(false));
uicontrol(fig, 'Style', 'pushbutton', 'String', 'Return', 'Tag', 'return_button', ...
    'Position', [51 0.6 11 1.8], 'Callback', @(~, ~) finish(true));

set(h.multfac, 'String', num2str(specs.multfac));
set(h.fallback, 'String', num2str(specs.fallback_groupr));
set(h.groupr, 'String', num2str(specs.groupr));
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
    end

    function update()
        current = read_fields();
        auto = strcmp(current.how, 'auto');
        onoff = {'off', 'on'};
        set([h.multfac, h.fallback], 'Enable', onoff{auto + 1});
        set(h.groupr, 'Enable', onoff{~auto + 1});
        [r, how_used] = grouping_radii(current, resolution, nchannels);
        lines = cell(1, nchannels);
        for i = 1:nchannels
            lines{i} = sprintf('Channel %d: radius %.3g %s  (%s)', i, r{i}, current.units, how_used{i});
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
