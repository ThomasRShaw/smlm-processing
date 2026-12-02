function ts = fix_scmos_timestamp(ts, ts_fname)
% FIX_SCMOS_TIMESTAMP fill in the timestamp fields the lab code uses, for
% movies from the Andor sCMOS (Zyla) acquisition, whose *_timestamp.mat has
% AOILeft/AOITop/AOIWidth/AOIHeight, exposure and frametime instead.
%
%    cropdims      [top bottom left right] on the sensor, from the AOI. Rows
%                  are AOITop, columns AOILeft, in the orientation of the
%                  saved movie (checked with hot pixels in Dec 2026).
%    rot90         0
%    frame_time    from frametime
%    exposure_time from exposure
%    timestamp     the saved one, or (0:Nframes-1)*frame_time if it is all
%                  zeros (as it was in 2026)
%    start_time    the saved one if there is one; otherwise the date of the
%                  timestamp file, written when the movie was taken
%                  (start_time_source says which)

ts.cropdims = [ts.AOITop, ts.AOITop + ts.AOIHeight - 1, ...
               ts.AOILeft, ts.AOILeft + ts.AOIWidth - 1];
ts.rot90 = 0;
if isfield(ts, 'frametime') && ~isfield(ts, 'frame_time')
    ts.frame_time = ts.frametime;
end
if isfield(ts, 'exposure') && ~isfield(ts, 'exposure_time')
    ts.exposure_time = ts.exposure;
end
if isfield(ts, 'timestamp') && ~isempty(ts.timestamp)
    ts.Nframes = numel(ts.timestamp);
    if ~any(ts.timestamp)
        ts.timestamp = (0:ts.Nframes - 1)*ts.frame_time;
        ts.timestamp_source = 'frame_time (saved timestamps were all zero)';
    end
end
if ~isfield(ts, 'start_time')
    d = dir(ts_fname);
    ts.start_time = d.datenum;
    ts.start_time_source = 'date of the timestamp file';
end
ts.camera_type = 'scmos';
ts.version = 1;
