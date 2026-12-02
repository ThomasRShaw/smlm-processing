function varargout = driftspecs_gui(varargin)
%DRIFTSPECS_GUI MATLAB code file for driftspecs_gui.fig
%      DRIFTSPECS_GUI, by itself, creates a new DRIFTSPECS_GUI or raises the existing
%      singleton*.
%
%      H = DRIFTSPECS_GUI returns the handle to a new DRIFTSPECS_GUI or the handle to
%      the existing singleton*.
%
%      DRIFTSPECS_GUI('Property','Value',...) creates a new DRIFTSPECS_GUI using the
%      given property value pairs. Unrecognized properties are passed via
%      varargin to driftspecs_gui_OpeningFcn.  This calling syntax produces a
%      warning when there is an existing singleton*.
%
%      DRIFTSPECS_GUI('CALLBACK') and DRIFTSPECS_GUI('CALLBACK',hObject,...) call the
%      local function named CALLBACK in DRIFTSPECS_GUI.M with the given input
%      arguments.
%
%      *See GUI Options on GUIDE's Tools menu.  Choose "GUI allows only one
%      instance to run (singleton)".
%
% See also: GUIDE, GUIDATA, GUIHANDLES

% Edit the above text to modify the response to help driftspecs_gui

% Last Modified by GUIDE v2.5 16-Aug-2021 15:18:58

% Begin initialization code - DO NOT EDIT
gui_Singleton = 1;
gui_State = struct('gui_Name',       mfilename, ...
                   'gui_Singleton',  gui_Singleton, ...
                   'gui_OpeningFcn', @driftspecs_gui_OpeningFcn, ...
                   'gui_OutputFcn',  @driftspecs_gui_OutputFcn, ...
                   'gui_LayoutFcn',  [], ...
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


% --- Executes just before driftspecs_gui is made visible.
function driftspecs_gui_OpeningFcn(hObject, eventdata, handles, varargin)
handles.to_return = nargout;

if numel(varargin) < 2
    error('Not enough arguments for driftspecs_gui. 2 required')
end

handles.specs = varargin{1};
culled = varargin{2};

specs_version = 0.3;
% Fill in missing values from default
handles.specs = validate_driftspecs(handles.specs, specs_version, culled);

handles.totalnframes = numel(culled.data{1});
set(handles.fix_nframes_per_alignment_checkbox, 'Callback', ...
    @(h, e) fix_nframes_per_alignment_checkbox_Callback(h, e, guidata(h)));
tip = sprintf(['With "fix nframes per alignment", set either this or the ' ...
    'other box; the other follows (%d frames in total).'], handles.totalnframes);
set([handles.npoints_for_alignment_edit, handles.nframes_per_alignment_edit], 'Tooltip', tip);
handles = add_zjump_controls(handles);
update_fields_from_specs(handles);
handles.output = handles.specs;

% Update handles structure
guidata(hObject, handles);

% --- Outputs from this function are returned to the command line.
function varargout = driftspecs_gui_OutputFcn(hObject, eventdata, handles)
handles.to_return = nargout;
guidata(hObject, handles);

if nargout > 0
    uiwait(handles.figure1);
    handles = guidata(hObject);
    
    varargout{1} = handles.output;
    delete(handles.figure1);
end

function update_fields_from_specs(handles)
s = handles.specs;

set(handles.drift_channel_edit, 'String', num2str(s.channel));

set(handles.npoints_for_alignment_edit, 'String', num2str(s.npoints_for_alignment));
set(handles.nframes_per_alignment_edit, 'String', num2str(s.nframes_per_alignment));
if s.fix_nframes_per_alignment
    set(handles.nframes_per_alignment_edit, 'String', num2str(floor(handles.totalnframes/s.npoints_for_alignment)));
else
    set(handles.nframes_per_alignment_edit, 'String', num2str(s.nframes_per_alignment));
end
 
set(handles.rmax_edit, 'String', num2str(s.rmax));
set(handles.outlier_error_edit, 'String', num2str(s.outlier_error));
set(handles.delta_broad_edit, 'String', num2str(s.delta_broad));
set(handles.delta_narrow_ratio_edit, 'String', num2str(s.delta_narrow_ratio));

set(handles.calc_error_checkbox, 'value', s.calc_error)
set(handles.correctz_checkbox, 'value', s.correctz)
set(handles.broadsweep_checkbox, 'value', s.broadsweep)
set(handles.fix_nframes_per_alignment_checkbox, 'value', s.fix_nframes_per_alignment)
set(handles.skip_correction_checkbox, 'value', s.skip_correction)

set(handles.local_tbins_flag_checkbox, 'value', s.local_tbins_flag)
set(handles.local_tbin_width_edit, 'String', num2str(s.local_tbin_width));
set(handles.downsample_flag_checkbox, 'value', s.downsample_flag)
set(handles.points_per_frame_edit, 'String', num2str(s.points_per_frame));

set(handles.zjump_detect_checkbox, 'Value', s.zjump_detect);
set(handles.zjump_min_edit, 'String', num2str(s.zjump_min));
set(handles.zjump_direction_menu, 'Value', ...
    max(1, find(strcmp(handles.zjump_directions, s.zjump_direction), 1)));
set(handles.zjump_exclude_edit, 'String', num2str(s.zjump_exclude));
set(handles.zjump_bin_frames_edit, 'String', num2str(s.zjump_bin_frames));

interp_methods = {'linear', 'cubic'};
set(handles.interp_method_menu, 'String', interp_methods);
set(handles.interp_method_menu, 'Value', find(strcmp(interp_methods, s.interp_method)));

units_options = {'nm', 'px'};
set(handles.units_menu, 'String', units_options);
set(handles.units_menu, 'Value', find(strcmp(units_options, s.units)));

function specs = update_specs_from_fields(handles)
s = handles.specs;
s.channel = round(str2double(get(handles.drift_channel_edit, 'String')));

s.npoints_for_alignment = round(str2double(get(handles.npoints_for_alignment_edit, 'String')));
if get(handles.fix_nframes_per_alignment_checkbox, 'value')
    s.nframes_per_alignment = floor(handles.totalnframes/str2double(get(handles.npoints_for_alignment_edit, 'String')));
else
    s.nframes_per_alignment = round(str2double(get(handles.nframes_per_alignment_edit, 'String')));
end
s.rmax = (str2double(get(handles.rmax_edit, 'String')));
s.outlier_error = (str2double(get(handles.outlier_error_edit, 'String')));
s.delta_broad = (str2double(get(handles.delta_broad_edit, 'String')));
s.delta_narrow_ratio = (str2double(get(handles.delta_narrow_ratio_edit, 'String')));

s.calc_error = get(handles.calc_error_checkbox, 'value');
s.correctz = get(handles.correctz_checkbox, 'value');
s.broadsweep = get(handles.broadsweep_checkbox, 'value');
s.fix_nframes_per_alignment = get(handles.fix_nframes_per_alignment_checkbox, 'value');
s.skip_correction = get(handles.skip_correction_checkbox, 'value');

s.local_tbins_flag = get(handles.local_tbins_flag_checkbox, 'value');
s.local_tbin_width = max(1, round(str2double(get(handles.local_tbin_width_edit, 'String'))));
s.downsample_flag = get(handles.downsample_flag_checkbox, 'value');
s.points_per_frame = max(1, round(str2double(get(handles.points_per_frame_edit, 'String'))));

s.zjump_detect = get(handles.zjump_detect_checkbox, 'Value');
s.zjump_min = number_or(handles.zjump_min_edit, s.zjump_min, 0);
s.zjump_direction = handles.zjump_directions{get(handles.zjump_direction_menu, 'Value')};
s.zjump_exclude = round(number_or(handles.zjump_exclude_edit, s.zjump_exclude, 0));
s.zjump_bin_frames = round(number_or(handles.zjump_bin_frames_edit, s.zjump_bin_frames, 0));
if s.zjump_bin_frames > 0
    s.zjump_bin_frames = max(10, s.zjump_bin_frames);
end

interp_methods = get(handles.interp_method_menu, 'String');
s.interp_method = interp_methods{get(handles.interp_method_menu, 'value')};

units_options = get(handles.units_menu, 'String');
s.units = units_options{get(handles.units_menu, 'value')};

specs = s;

function npoints_for_alignment_edit_Callback(hObject, eventdata, handles)
% number of alignment points set: with "fix nframes per alignment", update
% the frames used for each alignment to match
n = round(str2double(get(handles.npoints_for_alignment_edit, 'String')));
if isnan(n)
    n = handles.specs.npoints_for_alignment; % not a number: keep the saved value
end
n = max(n, 2); % at least two alignment points are needed
n = min(n, handles.totalnframes);
set(handles.npoints_for_alignment_edit, 'String', num2str(n));
if get(handles.fix_nframes_per_alignment_checkbox, 'value')
    set(handles.nframes_per_alignment_edit, 'String', num2str(floor(handles.totalnframes/n)));
end


function nframes_per_alignment_edit_Callback(hObject, eventdata, handles)
% frames used for each alignment set: with "fix nframes per alignment",
% choose the number of alignment points that fits, then show the number of
% frames that will actually be used (the frames are split evenly)
f = round(str2double(get(handles.nframes_per_alignment_edit, 'String')));
N = handles.totalnframes;
if isnan(f)
    f = handles.specs.nframes_per_alignment; % not a number: keep the saved value
end
f = max(f, 1);
f = min(f, N);
if get(handles.fix_nframes_per_alignment_checkbox, 'value')
    n = max(2, round(N/f)); % at least two alignment points are needed
    set(handles.npoints_for_alignment_edit, 'String', num2str(n));
    f = floor(N/n);
end
set(handles.nframes_per_alignment_edit, 'String', num2str(f));


function fix_nframes_per_alignment_checkbox_Callback(hObject, eventdata, handles)
% when switched on, the frames per alignment follow from the number of points
if get(hObject, 'value')
    npoints_for_alignment_edit_Callback(handles.npoints_for_alignment_edit, [], handles);
end

% --- Executes on button press in return_button.
function return_button_Callback(hObject, eventdata, handles)

handles.specs = update_specs_from_fields(handles);

handles.output = handles.specs;
guidata(hObject, handles);
uiresume(handles.figure1);

if ~handles.to_return
    delete(handles.figure1)
end

function figure1_CloseRequestFcn(~, ~, handles) %#ok<*DEFNU>
uiresume(handles.figure1);
if ~handles.to_return
    delete(handles.figure1)
end

% --- z jumps (3D), see find_z_jumps. Added in code: the figure is widened and
% a panel is put to the right of the existing controls.
function handles = add_zjump_controls(handles)
fig = handles.figure1;
u = fig.Units;
fig.Units = 'characters';
pos = fig.Position;
fig.Position = [pos(1), pos(2), pos(3) + 52, pos(4)];
fs = {'FontUnits', handles.text2.FontUnits, 'FontSize', handles.text2.FontSize};
p = uipanel(fig, 'Units', 'characters', 'Position', [pos(3) + 1, pos(4) - 17, 50, 16], ...
    'Title', 'z jumps (3D)', fs{:});
mk = @(style, str, y, x, w, varargin) uicontrol(p, 'Style', style, 'String', str, ...
    'Units', 'characters', 'Position', [x, y, w, 1.4], fs{:}, varargin{:});
handles.zjump_detect_checkbox = mk('checkbox', 'find z jumps in the data?', 12.6, 2, 45, ...
    'Tooltip', ['For focus hardware that corrects z drift in steps: find the steps, ' ...
    'fit the z drift separately between them and leave out the frames next to them']);
mk('text', 'smallest jump', 10.4, 1, 30, 'HorizontalAlignment', 'right');
handles.zjump_min_edit = mk('edit', '', 10.6, 33, 12, 'Tooltip', 'in the drift units (nm or px)');
mk('text', 'jump direction', 8.4, 1, 30, 'HorizontalAlignment', 'right');
handles.zjump_directions = {'opposite', 'up', 'down', 'either'};
handles.zjump_direction_menu = mk('popupmenu', ...
    {'opposite to drift', 'up', 'down', 'either'}, 8.6, 31, 18);
mk('text', 'left out at a jump (frames)', 6.4, 1, 30, 'HorizontalAlignment', 'right');
handles.zjump_exclude_edit = mk('edit', '', 6.6, 33, 12, ...
    'Tooltip', 'frames left out on each side of a jump');
mk('text', 'search bin (frames)', 4.4, 1, 30, 'HorizontalAlignment', 'right');
handles.zjump_bin_frames_edit = mk('edit', '', 4.6, 33, 12, ...
    'Tooltip', ['time bin length for the first, rough search for jumps; 0 = automatic ' ...
    '(at least 100 frames and about 6000 localizations per bin)']);
uicontrol(p, 'Style', 'text', 'Units', 'characters', 'Position', [1, 0.3, 47, 3.6], fs{:}, ...
    'HorizontalAlignment', 'left', 'String', ['If the dataset folder has a notification ' ...
    'file (activenotif.mat or .txt), it is used instead.']);
fig.Units = u;

function v = number_or(h, old, minval)
% number typed in edit box h, or OLD if it is not a number >= MINVAL
v = str2double(get(h, 'String'));
if ~(v >= minval)
    v = old;
end
