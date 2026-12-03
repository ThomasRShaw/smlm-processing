function varargout = SPspec_gui(varargin)
% SPSPEC_GUI MATLAB code for SPspec_gui.fig
%      SPSPEC_GUI, by itself, creates a new SPSPEC_GUI or raises the existing
%      singleton*.
%
%      H = SPSPEC_GUI returns the handle to a new SPSPEC_GUI or the handle to
%      the existing singleton*.
%
%      SPSPEC_GUI('CALLBACK',hObject,eventData,handles,...) calls the local
%      function named CALLBACK in SPSPEC_GUI.M with the given input arguments.
%
%      SPSPEC_GUI('Property','Value',...) creates a new SPSPEC_GUI or raises the
%      existing singleton*.  Starting from the left, property value pairs are
%      applied to the GUI before SPspec_gui_OpeningFcn gets called.  An
%      unrecognized property name or invalid value makes property application
%      stop.  All inputs are passed to SPspec_gui_OpeningFcn via varargin.
%
%      *See GUI Options on GUIDE's Tools menu.  Choose "GUI allows only one
%      instance to run (singleton)".
%
% See also: GUIDE, GUIDATA, GUIHANDLES

% Edit the above text to modify the response to help SPspec_gui

% Last Modified by GUIDE v2.5 23-Jul-2018 05:43:58

% Begin initialization code - DO NOT EDIT
gui_Singleton = 1;
gui_State = struct('gui_Name',       mfilename, ...
                   'gui_Singleton',  gui_Singleton, ...
                   'gui_OpeningFcn', @SPspec_gui_OpeningFcn, ...
                   'gui_OutputFcn',  @SPspec_gui_OutputFcn, ...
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


% --- Executes just before SPspec_gui is made visible.
function SPspec_gui_OpeningFcn(hObject, ~, handles, varargin)
% Get arguments
handles.specs = default_specs_dualview();
if numel(varargin) > 0
    handles.specs = varargin{1};
end
handles.specs = mfa_specs_default(handles.specs); % multi-emitter settings for older specs
handles.specs = cnn_specs_default(handles.specs); % deep-learning (AutoDS3D) settings
if ~isfield(handles.specs, 'use_parallel')        % older specs: fit without a parallel pool
    [handles.specs.use_parallel] = deal(false);
end

handles.nchan = numel(handles.specs);
handles.channel = 1;

chan_strs = arrayfun(@(n) ['Channel ' num2str(n)], 1:handles.nchan,...
    'UniformOutput', false);
set(handles.channel_menu, 'String', chan_strs);
set(handles.channel_menu, 'Value', handles.channel);

handles.cameras = {'emccd', 'scmos'};
set(handles.cam_type_menu, 'String', handles.cameras);
% sCMOS: button for the per-pixel calibration file (next to the camera type)
tp = get(handles.cam_type_menu, 'Position');
lp = get(handles.text15, 'Position'); % the "Type:" label
set(handles.text15, 'Position', [lp(1), lp(2), 0.25, lp(4)]);
set(handles.cam_type_menu, 'Position', [0.29, tp(2), 0.3, tp(4)]);
handles.cam_cal_button = uicontrol(get(handles.cam_type_menu, 'Parent'), 'Style', 'pushbutton', ...
    'Units', 'normalized', 'Position', [0.6, tp(2), tp(1) + tp(3) - 0.6, tp(4)], ...
    'String', 'calibration...', 'Tag', 'cam_cal_button', ...
    'FontUnits', get(handles.cam_name_edit, 'FontUnits'), 'FontSize', get(handles.cam_name_edit, 'FontSize'), ...
    'Callback', @(h, e) cam_cal_button_Callback(h, e, guidata(h)));

handles = init_filenames(handles);
handles = add_cnn_panel(handles);
if isequal(handles.specs(1).channel_dims, [1 512 1 512]) % default: use the sCMOS movie's area
    handles = scmos_channel_dims(handles, handles.all_fnames);
end

update_fields_from_specs(handles, handles.channel);

handles.output = handles.specs;

% Update handles structure
guidata(hObject, handles);

% --- Outputs from this function are returned to the command line.
function varargout = SPspec_gui_OutputFcn(hObject, ~, handles)
handles.to_return = nargout;
guidata(hObject, handles);
if nargout > 0
    uiwait(handles.figure1);
    handles = guidata(hObject);
    
    varargout{1} = handles.output;

    delete(handles.figure1);
end

%%%%%%%%%%%%%%%%%%%%%%%% My functions
function update_fields_from_specs(handles, channel)
specs = handles.specs;
setup_table(handles);
handles.selectedrows = [];

s = specs(handles.channel);
set(handles.cdim1_edit, 'String', num2str(s.channel_dims(1)));
set(handles.cdim2_edit, 'String', num2str(s.channel_dims(2)));
set(handles.cdim3_edit, 'String', num2str(s.channel_dims(3)));
set(handles.cdim4_edit, 'String', num2str(s.channel_dims(4)));

fit_types = {'gaussianPSF', 'spline', 'multiemitter', 'cnn'};
set(handles.fit_type_menu, 'String', fit_types);
set(handles.fit_type_menu, 'Value', find(strcmp(fit_types, s.fit_method)));

if isfield(handles, 'cnn_panel')
    update_cnn_fields(handles, s);
end
mfa_fields = {'mfa_nmax', 'mfa_pvalue', 'mfa_minI', 'mfa_minsep', 'mfa_thresh'};
for k = 1:numel(mfa_fields)
    set(handles.([mfa_fields{k} '_edit']), 'String', num2str(s.(mfa_fields{k})));
end


if ~isempty(s.spline_calibration_fname)
    [~, cfile] = fileparts(s.spline_calibration_fname);
    handles.spline_calib_file_text.String = cfile;
else
    handles.spline_calib_file_text.String = ''; % (showed the placeholder "Static Text")
end



set(handles.thresh_edit, 'String', num2str(s.thresh));
bg_types = {'median', 'mean', 'selective', 'none'};
bg_methods = {'standard', 'true', 'unif'};
set(handles.bg_type_menu, 'String', bg_types);
set(handles.bg_type_menu, 'Value', find(strcmp(bg_types, s.bg_type)));
set(handles.bg_method_menu, 'String', bg_methods);
set(handles.bg_method_menu, 'Value', find(strcmp(bg_methods, s.bg_method)));

set(handles.cam_name_edit, 'String', s.camera_specs.name);
vals = get(handles.cam_type_menu, 'String');
val = find(strcmp(vals, s.camera_specs.type));
set(handles.cam_type_menu, 'Value', val);
set(handles.mag_edit, 'String', num2str(s.camera_specs.magnification));
set(handles.psize_edit, 'String', num2str(s.camera_specs.pixel_size));
update_cam_cal_button(handles, s.camera_specs);

cspec_eq = true;
cspec = specs(handles.channel).camera_specs;
for i = 1:handles.nchan
    cspec_eq = cspec_eq && isequal(specs(i).camera_specs, cspec);
end

if cspec_eq
    set(handles.lock_cameras_checkbox, 'Value', 1);
else
    set(handles.lock_cameras_checkbox, 'Value', 0);
end

set(handles.PSFwidth_edit, 'String', num2str(s.PSFwidth));
set(handles.r_centroid_edit, 'String', num2str(s.r_centroid));
set(handles.r_neighbor_edit, 'String', num2str(s.r_neighbor));
set(handles.r_mingroup_edit, 'String', num2str(s.r_mingroup));
set(handles.r_maxgroup_edit, 'String', num2str(s.r_maxgroup));

set(handles.nmax_edit, 'String', num2str(s.nmax/1000));
set(handles.mle_iters_edit, 'String', num2str(s.mle_iters));

set(handles.fitsigma_checkbox, 'Value', s.fitsigma); % (was never shown: the box always looked ticked)
use_par = isfield(s, 'use_parallel') && ~isempty(s.use_parallel) && s.use_parallel;
set(handles.use_parallel_checkbox, 'Value', use_par);

% grey out what the chosen fit method does not use
show_used_settings(handles, s.fit_method);

function show_used_settings(handles, fit_method)
% Which settings each fit method reads (checked in STORMprocess, segment,
% segment_mfa, FitQueue, fitpsf_gpumle, fitpsf_gpuspline, fitpsf_gpumfa):
%   G = gaussianPSF, S = spline, M = multiemitter, C = cnn (own panel)
%   control(s)                                        G S M C
used = {
    {'thresh_edit', 'text5'},                         [1 1 0 0]  % M: mfa_thresh
    {'bg_type_menu', 'text18'},                       [1 1 0 0]
    {'bg_method_menu', 'text19'},                     [1 1 0 0]
    {'thresh_diag_button'},                           [1 1 0 0]  % diagnoses the G/S detection
    {'PSFwidth_edit', 'text11'},                      [1 0 1 0]  % G: start value if fitting sigma; M: fixed width
    {'fitsigma_checkbox'},                            [1 0 0 0]
    {'r_centroid_edit', 'text12'},                    [1 1 1 0]  % M: region is 2*r_centroid+1 px
    {'r_neighbor_edit', 'text13'},                    [1 1 0 0]  % M keeps neighbours
    {'r_mingroup_edit', 'text23'},                    [0 1 0 0]
    {'r_maxgroup_edit', 'text24'},                    [0 1 0 0]
    {'spline_calibration_button'},                    [0 1 0 0]
    {'mle_iters_edit', 'text20'},                     [1 1 0 0]  % M: own setting mfa_iters
    {'nmax_edit', 'text21', 'text22'},                [1 1 0 0]  % M: fits all regions at once
    {'use_parallel_checkbox'},                        [1 1 0 0]
    {'mfa_nmax_edit', 'mfa_nmax_text'},               [0 0 1 0]
    {'mfa_pvalue_edit', 'mfa_pvalue_text'},           [0 0 1 0]
    {'mfa_minI_edit', 'mfa_minI_text'},               [0 0 1 0]
    {'mfa_minsep_edit', 'mfa_minsep_text'},           [0 0 1 0]
    {'mfa_thresh_edit', 'mfa_thresh_text'},           [0 0 1 0]
    {'mfa_measure_width_button'},                     [0 0 1 0]
};
col = find(strcmp(fit_method, {'gaussianPSF', 'spline', 'multiemitter', 'cnn'}), 1);
if isempty(col), return, end
if isfield(handles, 'cnn_panel') % 'cnn' settings in their own panel
    oo = {'off', 'on'};
    set(handles.cnn_panel, 'Visible', oo{1 + (col == 4)});
    set(handles.mfa_panel, 'Visible', oo{1 + (col ~= 4)});
end
for k = 1:size(used, 1)
    on = used{k, 2}(col);
    for t = used{k, 1}
        if ~isfield(handles, t{1}), continue, end
        h = handles.(t{1});
        switch get(h, 'Style')
            case 'text'   % label: grey text
                set(h, 'ForegroundColor', [0 0 0] + 0.55*~on);
            case 'edit'   % keeps showing its value, but can't be edited
                states = {'inactive', 'on'};
                set(h, 'Enable', states{on + 1}, ...
                    'BackgroundColor', [1 1 1] - 0.1*~on, 'ForegroundColor', [0 0 0] + 0.5*~on);
            otherwise     % menus, checkboxes, buttons
                states = {'off', 'on'};
                set(h, 'Enable', states{on + 1});
        end
    end
end

function setup_table(handles)

data = [handles.all_fnames(:), num2cell(handles.whichchannels)];

set(handles.fnames_table, 'Data', data);

function handles = update_fnames_from_table(handles)
tdata = get(handles.fnames_table, 'Data');
handles.all_fnames = tdata(:,1)';
handles.whichchannels = cell2mat(tdata(:,2:end));
if ~isempty(handles.whichchannels)
    for i = 1:handles.nchan
        handles.specs(i).movie_fnames = ...
            handles.all_fnames(handles.whichchannels(:,i));
    end
else
    [handles.specs.movie_fnames] = deal({});
end

function handles = add_files(handles, files)
files = setdiff(files, handles.all_fnames, 'stable');
newdata = [files(:), repmat({true}, numel(files), handles.nchan)];
newdata = vertcat(get(handles.fnames_table, 'Data'), newdata);
set(handles.fnames_table, 'Data', newdata);
handles = scmos_channel_dims(handles, files);

function handles = scmos_channel_dims(handles, files)
% sCMOS, one channel: channel dimensions = the movie's AOI on the sensor
% (fits are in sensor pixels; the default 1-512 would miss e.g. 769-1280)
if handles.nchan ~= 1 || isempty(files) || ~strcmp(handles.specs(1).camera_specs.type, 'scmos')
    return
end
try
    ts = get_timestamp(lab_path(files{1}));
catch
    return
end
if isfield(ts, 'camera_type') && strcmp(ts.camera_type, 'scmos')
    handles.specs(1).channel_dims = ts.cropdims([3 4 1 2]);
    update_fields_from_specs(handles, handles.channel);
    fprintf('channel dimensions set to the movie''s sensor area: x %d-%d, y %d-%d\n', ...
        ts.cropdims(3), ts.cropdims(4), ts.cropdims(1), ts.cropdims(2));
end

function handles = init_filenames(handles)
all_fnames = unique([handles.specs.movie_fnames],'stable');
handles.all_fnames = all_fnames;

nmov = numel(all_fnames);
nchan = handles.nchan;

% whichchannels(imov, ichan) is True iff imov has data for ichan
whichchannels = false(nmov, nchan);
imovchan = ones(1,handles.nchan);
nmovchan = arrayfun(@(s) numel(s.movie_fnames), handles.specs);
for imov = 1:numel(all_fnames)
    f = all_fnames{imov};
    for ichan = find(imovchan <= nmovchan)
        fchan = handles.specs(ichan).movie_fnames{imovchan(ichan)};
        if strcmp(f,fchan) % channel ichan has this movie
            imovchan(ichan) = imovchan(ichan) + 1;
            whichchannels(imov,ichan) = true;
        end
    end 
end

handles.whichchannels = whichchannels;


%%%%%%%%%%%%%%%%%%%%%%%%% Callbacks
% --- Executes when user attempts to close figure1.
function figure1_CloseRequestFcn(~, ~, handles) %#ok<*DEFNU>
uiresume(handles.figure1);

if ~handles.to_return
    delete(handles.figure1)
end

function return_button_Callback(hObject, ~, handles)
handles.output = handles.specs;
guidata(hObject, handles);
uiresume(handles.figure1);

if ~handles.to_return
    delete(handles.figure1)
end

function channel_menu_Callback(hObject, ~, handles)
handles.channel = get(hObject, 'Value');
update_fields_from_specs(handles, handles.channel);
guidata(hObject, handles);


function fnames_table_CellEditCallback(hObject, ~, handles)
guidata(hObject, update_fnames_from_table(handles));

function add_files_button_Callback(hObject, ~, handles)
[newfiles, newpaths] = uigetfile('*.tif;*.Tif;*.tiff',...
    'Select multiple movies...', 'MultiSelect', 'on');
if ~isempty(newfiles)
    if ~iscell(newfiles)
        newfiles = {newfiles};
    end
    for i = 1:numel(newfiles)
        if ~strcmp(cd, newpaths(1:(end-1)))
            newfiles{i} = [newpaths, newfiles{i}];
        end
    end
end
handles = add_files(handles, newfiles);
guidata(hObject, update_fnames_from_table(handles));

function add_re_button_Callback(hObject, ~, handles)
newre = inputdlg({'Give an expression to glob for'}, 'add files by glob',...
    1, {'mov*.tif'});
if ~isempty(newre)
    newfiles = glob_fnames(newre{1});
    handles = add_files(handles,newfiles);
    guidata(hObject, update_fnames_from_table(handles));
end

function remove_button_Callback(hObject, ~, handles)
d = get(handles.fnames_table, 'Data');
inds = setdiff(1:size(d,1), handles.selectedrows);
set(handles.fnames_table, 'Data', d(inds, :));
handles.selectedrows = [];
guidata(hObject, update_fnames_from_table(handles));

function thresh_edit_Callback(hObject, ~, handles)
val = str2double(get(hObject, 'String'));
set(hObject, 'String', num2str(val));
handles.specs(handles.channel).thresh = val;
guidata(hObject, handles);

function fnames_table_CellSelectionCallback(hObject, eventdata, handles)
handles.selectedrows = eventdata.Indices(:,1);
guidata(hObject,handles);

function thresh_diag_button_Callback(~, ~, handles)
threshold_diagnostics(handles.specs(handles.channel)); %handles.all_fnames);

function cdim1_edit_Callback(hObject, ~, handles)
handles.specs(handles.channel).channel_dims(1) = ...
    round(str2double(get(hObject, 'String')));
guidata(hObject, handles);
function cdim2_edit_Callback(hObject, ~, handles)
handles.specs(handles.channel).channel_dims(2) = ...
    round(str2double(get(hObject, 'String')));
guidata(hObject, handles);
function cdim3_edit_Callback(hObject, ~, handles)
handles.specs(handles.channel).channel_dims(3) = ...
    round(str2double(get(hObject, 'String')));
guidata(hObject, handles);
function cdim4_edit_Callback(hObject, ~, handles)
handles.specs(handles.channel).channel_dims(4) = ...
    round(str2double(get(hObject, 'String')));
guidata(hObject, handles);

function PSFwidth_edit_Callback(hObject, ~, handles)
val = str2double(get(hObject, 'String'));
handles.specs(handles.channel).PSFwidth = val;
guidata(hObject, handles);
function r_centroid_edit_Callback(hObject, ~, handles)
val = str2double(get(hObject, 'String'));
handles.specs(handles.channel).r_centroid = val;
guidata(hObject, handles);
function r_neighbor_edit_Callback(hObject, ~, handles)
val = str2double(get(hObject, 'String'));
handles.specs(handles.channel).r_neighbor = val;
guidata(hObject, handles);

function lock_cameras_checkbox_Callback(hObject, ~, handles)
if get(hObject, 'Value')
    [handles.specs.camera_specs] = deal(handles.specs(handles.channel).camera_specs);
end

function cam_name_edit_Callback(hObject, ~, handles)
val = get(hObject, 'String');
if get(handles.lock_cameras_checkbox, 'Value')
    cs = handles.specs(handles.channel).camera_specs;
    cs.name = val;
    [handles.specs(:).camera_specs] = deal(cs);
else
    handles.specs(handles.channel).camera_specs.name = val;
end
guidata(hObject, handles);
function psize_edit_Callback(hObject, ~, handles)
val = str2double(get(hObject, 'String'));
if get(handles.lock_cameras_checkbox, 'Value')
    cs = handles.specs(handles.channel).camera_specs;
    cs.pixel_size = val;
    [handles.specs(:).camera_specs] = deal(cs);
else
    handles.specs(handles.channel).camera_specs.pixel_size = val;
end
guidata(hObject, handles);
function mag_edit_Callback(hObject, ~, handles)
val = str2double(get(hObject, 'String'));
if get(handles.lock_cameras_checkbox, 'Value')
    cs = handles.specs(handles.channel).camera_specs;
    cs.magnification = val;
    [handles.specs(:).camera_specs] = deal(cs);
else
    handles.specs(handles.channel).camera_specs.magnification = val;
end
guidata(hObject, handles);
function cam_type_menu_Callback(hObject, ~, handles)
vals = get(hObject, 'String');
val = vals{get(hObject, 'Value')};
if get(handles.lock_cameras_checkbox, 'Value')
    cs = handles.specs(handles.channel).camera_specs;
    cs.type = val;
    [handles.specs(:).camera_specs] = deal(cs);
else
    handles.specs(handles.channel).camera_specs.type = val;
end
update_cam_cal_button(handles, handles.specs(handles.channel).camera_specs);
handles = scmos_channel_dims(handles, handles.all_fnames); % (if movies are already listed)
guidata(hObject, handles);

function bg_type_menu_Callback(hObject, ~, handles)
vals = get(hObject, 'String');
val = vals{get(hObject, 'Value')};
handles.specs(handles.channel).bg_type = val;
guidata(hObject, handles);
function bg_method_menu_Callback(hObject, ~, handles)
vals = get(hObject, 'String');
val = vals{get(hObject, 'Value')};
handles.specs(handles.channel).bg_method = val;
guidata(hObject, handles);

function use_parallel_checkbox_Callback(hObject, ~, handles)
% fit on parallel pool workers (FitQueue, segment). Off by default: on most
% computers it is slower, and starting a pool takes ~40 s.
handles.specs(handles.channel).use_parallel = logical(get(hObject, 'Value'));
guidata(hObject, handles);

function fitsigma_checkbox_Callback(hObject, ~, handles)
val = get(hObject, 'Value');
handles.specs(handles.channel).fitsigma = val;
guidata(hObject, handles);

function mle_iters_edit_Callback(hObject, ~, handles)
val = round(str2double(get(hObject, 'String')));
set(hObject, 'String', num2str(val));
handles.specs(handles.channel).mle_iters = val;
guidata(hObject,handles);
function nmax_edit_Callback(hObject, ~, handles)
val = round(str2double(get(hObject, 'String'))*1000);
set(hObject, 'String', num2str(val/1000));
handles.specs(handles.channel).nmax = val;
guidata(hObject,handles);



function r_mingroup_edit_Callback(hObject, eventdata, handles)
val = round(str2double(get(hObject,'String')));
handles.specs(handles.channel).r_mingroup=val;
set(hObject, 'String', num2str(val));
guidata(hObject, handles);

function r_maxgroup_edit_Callback(hObject, eventdata, handles)
val = round(str2double(get(hObject,'String')));
handles.specs(handles.channel).r_maxgroup=val;
set(hObject, 'String', num2str(val));
guidata(hObject, handles);

function mfa_measure_width_button_Callback(hObject, ~, handles)
% Fit the first movie of this channel and report the PSF width of bright
% single-emitter localizations; offer to use it as PSF sigma.
s = handles.specs(handles.channel);
if isempty(s.movie_fnames)
    errordlg('Add movie files for this channel first.', 'Measure PSF width', 'modal');
    return
end
s.movie_fnames = s.movie_fnames(1);
s.fit_method = 'multiemitter'; s.mfa_nmax = 1; s.mfa_check_width = false;
label = get(hObject, 'String');
set(hObject, 'String', 'Measuring...', 'Enable', 'off'); drawnow;
restore = onCleanup(@() set(hObject, 'String', label, 'Enable', 'on'));
try
    d = STORMprocess(s);
catch ME
    errordlg(['Could not measure the PSF width: ', ME.message], 'Measure PSF width', 'modal');
    return
end
[w, n] = psf_width_from_fits(reshape(d{1}, 1, []));
if ~isfinite(w)
    errordlg('No bright single-emitter localizations found in the first movie.', 'Measure PSF width', 'modal');
    return
end
msg = sprintf(['Measured PSF width in %s: %.2f px (median of %d bright single-emitter fits).\n' ...
    'Current PSF sigma: %.2f px.\n\nUse %.2f px as PSF sigma for channel %d?'], ...
    s.movie_fnames{1}, w, n, handles.specs(handles.channel).PSFwidth, w, handles.channel);
if strcmp(questdlg(msg, 'Measure PSF width', 'Use measured width', 'Keep current', 'Use measured width'), ...
        'Use measured width')
    handles.specs(handles.channel).PSFwidth = round(w, 2);
    set(handles.PSFwidth_edit, 'String', num2str(round(w, 2)));
    guidata(hObject, handles);
end

function mfa_edit_Callback(hObject, ~, handles)
% one callback for all multi-emitter settings; the field name comes from the tag
field = strrep(get(hObject, 'Tag'), '_edit', '');
val = str2double(get(hObject, 'String'));
old = handles.specs(handles.channel).(field);
switch field
    case 'mfa_nmax', ok = isfinite(val) && val >= 1 && val <= 5; val = round(val);
    case 'mfa_pvalue', ok = isfinite(val) && val > 0 && val < 1;
    otherwise, ok = isfinite(val) && val > 0;
end
if ~ok
    val = old; % not a valid value: keep the previous one
end
set(hObject, 'String', num2str(val));
handles.specs(handles.channel).(field) = val;
guidata(hObject, handles);

function fit_type_menu_Callback(hObject, eventdata, handles)
contents = cellstr(get(hObject,'String'));
handles.specs(handles.channel).fit_method = contents{get(hObject,'Value')};
guidata(hObject, handles);
update_fields_from_specs(handles, handles.channel);

function spline_calibration_button_Callback(hObject, eventdata, handles)
updateflag=0;
if isempty(handles.specs(handles.channel).spline_calibration_fname);
    [newfile, newpath] = uigetfile('*.mat', 'Select the spline calibration file...', 'MultiSelect', 'off'); 
    if ~isequal(newfile,0) || ~isequal(newpath,0)
        updateflag = 1;
    end
else
    [cpath, cname, cext] = fileparts(handles.specs(handles.channel).spline_calibration_fname);
    [newfile, newpath] = uigetfile([cpath '/*.mat'], 'Select the spline calibration file...', 'MultiSelect', 'off');
    if ~isequal(newfile,0) || ~isequal(newpath,0)
        updateflag = 1;
    end
end
if updateflag
    handles.specs(handles.channel).spline_calibration_fname = [newpath newfile];
    guidata(hObject, handles);
    update_fields_from_specs(handles, handles.channel);
end


function update_cam_cal_button(handles, cs)
% the sCMOS calibration button: enabled for sCMOS, tooltip shows the file
f = '';
if isfield(cs, 'calibration_fname') && ~isempty(cs.calibration_fname)
    f = cs.calibration_fname;
end
if strcmp(cs.type, 'scmos')
    set(handles.cam_cal_button, 'Enable', 'on');
    if isempty(f)
        set(handles.cam_cal_button, 'String', 'calibration...', 'ForegroundColor', [0.8 0 0], ...
            'Tooltip', 'sCMOS: choose the per-pixel calibration (made by make_scmos_calibration)');
    else
        set(handles.cam_cal_button, 'String', 'calibration...', 'ForegroundColor', [0 0 0], ...
            'Tooltip', ['sCMOS calibration: ' f]);
    end
else
    set(handles.cam_cal_button, 'Enable', 'off', 'ForegroundColor', [0 0 0], ...
        'Tooltip', 'only for sCMOS cameras');
end

function cam_cal_button_Callback(hObject, ~, handles)
cs = handles.specs(handles.channel).camera_specs;
start = pwd;
if isfield(cs, 'calibration_fname') && ~isempty(cs.calibration_fname)
    d = fileparts(lab_path(cs.calibration_fname));
    if isfolder(d), start = d; end
end
[name, folder] = uigetfile(fullfile(start, '*.mat'), 'sCMOS calibration (from make_scmos_calibration)');
if isequal(name, 0), return, end
f = fullfile(folder, name);
v = whos('-file', f);
if ~all(ismember({'offset', 'gain', 'read_var', 'bad'}, {v.name}))
    errordlg(sprintf('%s is not an sCMOS calibration (see make_scmos_calibration).', f), ...
        'sCMOS calibration', 'modal');
    return
end
if get(handles.lock_cameras_checkbox, 'Value')
    cs.calibration_fname = f;
    [handles.specs(:).camera_specs] = deal(cs);
else
    handles.specs(handles.channel).camera_specs.calibration_fname = f;
end
update_cam_cal_button(handles, handles.specs(handles.channel).camera_specs);
guidata(hObject, handles);


% --- 'cnn' (trained network, AutoDS3D) settings panel, shown in place of the
% multi-emitter panel for fit method 'cnn'. See cnn_specs_default,
% cnn_fit_movie and cnn_setup.
function handles = add_cnn_panel(handles)
mp = handles.mfa_panel;
fs = {'FontUnits', get(handles.mfa_nmax_text, 'FontUnits'), 'FontSize', get(handles.mfa_nmax_text, 'FontSize')};
p = uipanel(get(mp, 'Parent'), 'Units', get(mp, 'Units'), 'Position', get(mp, 'Position'), ...
    'Title', 'Deep learning (AutoDS3D) settings', 'Visible', 'off', 'Tag', 'cnn_panel', fs{:});
handles.cnn_panel = p;
cb = @(fn) @(h, e) fn(h, e, guidata(h));
txt = @(str, y) uicontrol(p, 'Style', 'text', 'Units', 'normalized', 'Position', [0.036 y 0.65 0.07], ...
    'String', str, 'HorizontalAlignment', 'left', fs{:});
txt('model', 0.88);
handles.cnn_model_text = uicontrol(p, 'Style', 'text', 'Units', 'normalized', 'Position', [0.036 0.78 0.938 0.08], ...
    'String', '(none)', 'HorizontalAlignment', 'left', 'ForegroundColor', [0.8 0 0], fs{:});
uicontrol(p, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', [0.45 0.885 0.524 0.075], ...
    'String', 'Choose folder...', 'Callback', cb(@cnn_model_button_Callback), fs{:}, ...
    'Tooltip', 'folder with net.pt and param.pickle (from AutoDS3D training)');
txt('threshold', 0.67);
handles.cnn_threshold_edit = uicontrol(p, 'Style', 'edit', 'Units', 'normalized', ...
    'Position', [0.702 0.68 0.272 0.067], 'Callback', cb(@cnn_threshold_edit_Callback), fs{:});
txt('images', 0.55);
handles.cnn_preprocess_menu = uicontrol(p, 'Style', 'popupmenu', 'Units', 'normalized', ...
    'Position', [0.5 0.56 0.474 0.067], 'String', {'calibrated', 'raw'}, ...
    'Callback', cb(@cnn_preprocess_menu_Callback), fs{:}, ...
    'Tooltip', ['calibrated: camera calibration (sCMOS: per pixel, bad pixels repaired), ' ...
    'scaled to counts for the model; raw: uncalibrated counts']);
txt('bg block (frames)', 0.43);
handles.cnn_bg_frames_edit = uicontrol(p, 'Style', 'edit', 'Units', 'normalized', ...
    'Position', [0.702 0.44 0.272 0.067], 'Callback', cb(@cnn_bg_frames_edit_Callback), fs{:}, ...
    'Tooltip', 'background = per-pixel minimum over blocks of this many frames (as in training)');
uicontrol(p, 'Style', 'pushbutton', 'Units', 'normalized', 'Position', [0.036 0.3 0.938 0.09], ...
    'String', 'Python setup (this computer)...', 'Callback', cb(@cnn_setup_button_Callback), fs{:});
handles.cnn_setup_text = uicontrol(p, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.036 0.02 0.938 0.26], 'HorizontalAlignment', 'left', fs{:});

function update_cnn_fields(handles, s)
if isempty(s.cnn_model_dir)
    set(handles.cnn_model_text, 'String', '(none)', 'ForegroundColor', [0.8 0 0], 'Tooltip', '');
else
    [~, name] = fileparts(s.cnn_model_dir);
    set(handles.cnn_model_text, 'String', name, 'ForegroundColor', [0 0 0], 'Tooltip', s.cnn_model_dir);
end
set(handles.cnn_threshold_edit, 'String', num2str(s.cnn_threshold));
set(handles.cnn_preprocess_menu, 'Value', max([1, find(strcmp({'calibrated', 'raw'}, s.cnn_preprocess), 1)]));
set(handles.cnn_bg_frames_edit, 'String', num2str(s.cnn_bg_frames));
c = cnn_setup();
if isempty(c.python) || isempty(c.autods3d_dir)
    set(handles.cnn_setup_text, 'String', 'Python and AutoDS3D are not set up on this computer.', ...
        'ForegroundColor', [0.8 0 0]);
else
    set(handles.cnn_setup_text, 'String', sprintf('Python: %s\nAutoDS3D: %s', c.python, c.autods3d_dir), ...
        'ForegroundColor', [0 0 0]);
end

function cnn_model_button_Callback(hObject, ~, handles)
start = pwd;
cur = handles.specs(handles.channel).cnn_model_dir;
if ~isempty(cur) && isfolder(lab_path(cur)), start = lab_path(cur); end
d = uigetdir(start, 'AutoDS3D model folder (with net.pt and param.pickle)');
if isequal(d, 0), return, end
if ~isfile(fullfile(d, 'net.pt')) || ~isfile(fullfile(d, 'param.pickle'))
    errordlg('That folder has no net.pt and param.pickle.', 'AutoDS3D model', 'modal');
    return
end
handles.specs(handles.channel).cnn_model_dir = d;
update_cnn_fields(handles, handles.specs(handles.channel));
guidata(hObject, handles);

function cnn_threshold_edit_Callback(hObject, ~, handles)
v = str2double(get(hObject, 'String'));
if v >= 0, handles.specs(handles.channel).cnn_threshold = v; end
update_cnn_fields(handles, handles.specs(handles.channel));
guidata(hObject, handles);

function cnn_preprocess_menu_Callback(hObject, ~, handles)
opts = get(hObject, 'String');
handles.specs(handles.channel).cnn_preprocess = opts{get(hObject, 'Value')};
guidata(hObject, handles);

function cnn_bg_frames_edit_Callback(hObject, ~, handles)
v = round(str2double(get(hObject, 'String')));
if v >= 2, handles.specs(handles.channel).cnn_bg_frames = v; end
update_cnn_fields(handles, handles.specs(handles.channel));
guidata(hObject, handles);

function cnn_setup_button_Callback(~, ~, handles)
c = cnn_setup();
if ispc, filt = {'python*.exe', 'Python executable'}; else, filt = {'python*', 'Python executable'}; end
start = pwd;
if ~isempty(c.python), start = fileparts(c.python); end
[f, d] = uigetfile(filt, 'Python of an environment with torch (e.g. envs/autods3d)', [start filesep]);
if isequal(f, 0), return, end
a = uigetdir(pwd, 'AutoDS3D folder (contains DS3Dplus)');
if isequal(a, 0), return, end
if ~isfolder(fullfile(a, 'DS3Dplus'))
    errordlg('That folder has no DS3Dplus folder.', 'AutoDS3D', 'modal');
    return
end
cnn_setup('python', fullfile(d, f), 'autods3d_dir', a);
update_cnn_fields(handles, handles.specs(handles.channel));
