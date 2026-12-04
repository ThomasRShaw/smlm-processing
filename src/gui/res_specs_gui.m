function varargout = res_specs_gui(varargin)
% RES_SPECS_GUI MATLAB code for res_specs_gui.fig
%      RES_SPECS_GUI, by itself, creates a new RES_SPECS_GUI or raises the existing
%      singleton*.
%
%      H = RES_SPECS_GUI returns the handle to a new RES_SPECS_GUI or the handle to
%      the existing singleton*.
%
%      RES_SPECS_GUI('CALLBACK',hObject,eventData,handles,...) calls the local
%      function named CALLBACK in RES_SPECS_GUI.M with the given input arguments.
%
%      RES_SPECS_GUI('Property','Value',...) creates a new RES_SPECS_GUI or raises the
%      existing singleton*.  Starting from the left, property value pairs are
%      applied to the GUI before res_specs_gui_OpeningFcn gets called.  An
%      unrecognized property name or invalid value makes property application
%      stop.  All inputs are passed to res_specs_gui_OpeningFcn via varargin.
%
%      *See GUI Options on GUIDE's Tools menu.  Choose "GUI allows only one
%      instance to run (singleton)".
%
% See also: GUIDE, GUIDATA, GUIHANDLES

% Edit the above text to modify the response to help res_specs_gui

% Last Modified by GUIDE v2.5 10-Aug-2021 14:16:08

% Begin initialization code - DO NOT EDIT
gui_Singleton = 1;
gui_State = struct('gui_Name',       mfilename, ...
                   'gui_Singleton',  gui_Singleton, ...
                   'gui_OpeningFcn', @res_specs_gui_OpeningFcn, ...
                   'gui_OutputFcn',  @res_specs_gui_OutputFcn, ...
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


% --- Executes just before res_specs_gui is made visible.
function res_specs_gui_OpeningFcn(hObject, eventdata, handles, varargin)
handles.to_return = nargout;

if numel(varargin) < 1
    error('Not enough arguments for res_specs_gui. 1 required')
end

handles.specs = varargin{1};
% optional: whether all channels are 3D (calc_resolution_lsf_3d, which gives
% fit errors only: bootstrap errors are calculated for 2D channels)
all3d = numel(varargin) >= 2 && logical(varargin{2});

specs_version = 0.3;
% Fill in missing values from default
handles.specs = validate_res_specs(handles.specs, specs_version);

update_fields_from_specs(handles);
if all3d
    set(handles.lsf_Bootstrap_checkbox, 'Enable', 'off', 'Tooltip', ...
        'Bootstrap errors are calculated for 2D data only; 3D results give the fit errors');
else
    set(handles.lsf_Bootstrap_checkbox, 'Tooltip', ...
        'Bootstrap errors for 2D channels (3D channels give the fit errors)');
end
handles.output = handles.specs;

% Update handles structure
guidata(hObject, handles);

% --- Outputs from this function are returned to the command line.
function varargout = res_specs_gui_OutputFcn(hObject, eventdata, handles) 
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

set(handles.Npts_edit, 'String', num2str(s.Npts));
set(handles.rmax_edit, 'String', num2str(s.rmax));
set(handles.binsize_edit, 'String', num2str(s.binsize));

set(handles.show_diagnostics_checkbox, 'value', s.show_diagnostics)

units_options = {'nm', 'px'};
set(handles.units_menu, 'String', units_options);
set(handles.units_menu, 'Value', find(strcmp(units_options, s.units)));

% published method (2D channels)
set(handles.lsf_rmax_edit, 'String', num2str(s.lsf_rmax));
set(handles.lsf_binsize_edit, 'String', num2str(s.lsf_binsize));
set(handles.lsf_NTauBin_edit, 'String', num2str(s.lsf_NTauBin));
set(handles.lsf_SigmaStartpoint_edit, 'String', num2str(s.lsf_SigmaStartpoint));
tedge_options = {'actual', 'unif'};
set(handles.lsf_TEdgeMethod_menu, 'String', tedge_options);
set(handles.lsf_TEdgeMethod_menu, 'Value', max(1, find(strcmp(tedge_options, s.lsf_TEdgeMethod), 1)));
set(handles.lsf_Bootstrap_checkbox, 'value', s.lsf_Bootstrap)
set(handles.lsf_show_plot_checkbox, 'value', s.lsf_show_plot)
update_spacewin_text(handles, s);

% 3D channels (calc_resolution_lsf_3d)
set(handles.lsf3d_zcut_edit, 'String', num2str(s.lsf3d_zcut));
set(handles.lsf3d_xycut_edit, 'String', num2str(s.lsf3d_xycut));
set(handles.lsf3d_zfit_edit, 'String', num2str(s.lsf3d_zfit));

function update_spacewin_text(handles, s)
if isempty(s.spacewin)
    str = 'Region of interest: none yet';
    set(handles.clear_spacewin_button, 'Enable', 'off');
else
    str = 'Region of interest: saved';
    if exist('spacewin_area', 'file')
        try
            a = spacewin_area(s.spacewin);
            if strcmp(s.units, 'nm')
                str = sprintf('Region of interest: saved (%.3g um^2)', a/1e6);
            else
                str = sprintf('Region of interest: saved (%.3g %s^2)', a, s.units);
            end
        catch
        end
    end
    set(handles.clear_spacewin_button, 'Enable', 'on');
end
set(handles.spacewin_text, 'String', str);

function clear_spacewin_button_Callback(hObject, ~, handles)
handles.specs.spacewin = [];
update_spacewin_text(handles, handles.specs);
guidata(hObject, handles);

function v = positive_number(h, old, isint)
% value of edit box H, or OLD (and reset the box) if it is not a positive number
v = str2double(get(h, 'String'));
if isint
    v = round(v);
end
if ~isfinite(v) || v <= 0
    v = old;
    set(h, 'String', num2str(old));
end

function specs = update_specs_from_fields(handles)
s = handles.specs;
s.Npts = round(str2double(get(handles.Npts_edit, 'String')));
s.rmax = round(str2double(get(handles.rmax_edit, 'String')));
s.binsize = round(str2double(get(handles.binsize_edit, 'String')));

s.show_diagnostics = get(handles.show_diagnostics_checkbox, 'value');

units_options = get(handles.units_menu, 'String');
s.units = units_options{get(handles.units_menu, 'value')};

% published method (2D channels)
s.lsf_rmax = positive_number(handles.lsf_rmax_edit, s.lsf_rmax, false);
s.lsf_binsize = positive_number(handles.lsf_binsize_edit, s.lsf_binsize, false);
s.lsf_NTauBin = positive_number(handles.lsf_NTauBin_edit, s.lsf_NTauBin, true);
s.lsf_SigmaStartpoint = positive_number(handles.lsf_SigmaStartpoint_edit, s.lsf_SigmaStartpoint, false);
tedge_options = get(handles.lsf_TEdgeMethod_menu, 'String');
s.lsf_TEdgeMethod = tedge_options{get(handles.lsf_TEdgeMethod_menu, 'value')};
s.lsf_Bootstrap = logical(get(handles.lsf_Bootstrap_checkbox, 'value'));
s.lsf_show_plot = logical(get(handles.lsf_show_plot_checkbox, 'value'));
% s.spacewin is kept (or cleared by the "Forget saved region" button)

% 3D channels
s.lsf3d_zcut = positive_number(handles.lsf3d_zcut_edit, s.lsf3d_zcut, false);
s.lsf3d_xycut = positive_number(handles.lsf3d_xycut_edit, s.lsf3d_xycut, false);
s.lsf3d_zfit = positive_number(handles.lsf3d_zfit_edit, s.lsf3d_zfit, false);

specs = s;

% --- Executes on button press in return_button.
function return_button_Callback(hObject, eventdata, handles)
% hObject    handle to return_button (see GCBO)
% eventdata  reserved - to be defined in a future version of MATLAB
% handles    structure with handles and user data (see GUIDATA)
handles.specs = update_specs_from_fields(handles);

handles.output = handles.specs;
guidata(hObject, handles);
uiresume(handles.figure1);

if ~handles.to_return
    delete(handles.figure1)
end