function out = unpack_imagestruct(is,which)

if nargin < 2
    which = 'default';
end

nimage = numel(is);

% Handle case of multiple images
% if there's more than one image, handle each one separately
if nimage > 1
    out = unpack_imagestruct(is(1),which);
    [out(:).imageid] = deal(1);
    for i=2:nimage
        % each image may produce multiple outputs
        iout = unpack_imagestruct(is(i),which);
        [iout(:).imageid] = deal(i);
        out = [out, iout];
    end
    return
end

ii = 0;

% if data is linked, load it
if ~isempty(is.data)
    data = is.data;
else
    data = load(lab_path(is.data_fname));
end

% figure out how long movies are, and how many
movienum = size(data.data{1}, 1);
framespermovie = size(data.data{1}, 2);
nframes = numel(data.data{1});

% find the associated 'record', to access relevant metadata
if isfield(is, 'record_fname')
    record_fname = is.record_fname;
else
    % (data_fname may have been saved on another computer: see lab_path)
    [filepath, name, ex] = fileparts(lab_path(is.data_fname));
    record_fname = fullfile(filepath, 'record.mat');
end

if strcmp(record_fname, 'UseDefaultTiming')
    % 'UseDefaultTiming' means frames are all sequential and separated by 1
    frame_time = 1;
    frames = 1:nframes;
    timevec = frames;

    % timewindow matrix is just one interval
    T = [timevec(1) - frame_time/2, timevec(end) + frame_time/2];
else
    % Otherwise assemble timing data from the metadata that is
    % loaded into record
    record = load(lab_path(record_fname), 'metadata');
    
    mdata = record.metadata;
    frame_time = record.metadata.frame_time;
    frames = 1:nframes;
    
    timevec = zeros(nframes, 1);
    moviei_start_time = zeros(movienum, 1);

    % Initialize a timewindow matrix
    T = zeros(0,2);
    for m = 1:movienum
        moviei_start_time(m) = 60 * 60 * 24 * rem(mdata(m).start_time, 1);
        newtimes = frame_time * (1:framespermovie) + ...
            (moviei_start_time(m) - moviei_start_time(1));

        % set the new times in the timevec
        timevec((1:framespermovie) + (m - 1) * framespermovie) = newtimes;

        % add this movie's interval to the time window
        T(m,:) = [newtimes(1) - frame_time/2, newtimes(end) + frame_time/2];
    end
end
    
% do unpacking for each channel present in the data
for channel=1:numel(data.data)
    % put in correct time order
    d = reshape(data.data{channel}', 1, numel(data.data{channel}));

    % default fields
    fields = {'x', 'y', 't'};
    if isfield(d,'z')
        fields = [fields, {'z'}];
    end
    if iscell(which)
        fields = which;
    else % will be a special arg instead
        switch which
            case 'all'
                fields = [{'t'}; fieldnames(d)];
        end
    end

    % deal with windows.
    %   If no window or mask, return everything.
    %   If window and mask, ignore mask and return a warning
    %   If only a mask, use the mask.
    
    window_flag = false;
    if isfield(is, 'window')
        if numel(is.window)>0
            window_flag = true;
            if numel(is.maskx)>0
                warning('mask is present but not applied when window field is present')
            end
            for j=1:numel(is.window)
                ii = ii + 1;
                W = is.window(j);
                for k=1:numel(d)
                    %ind = inpolygon(d(k).x,d(k).y, maskx, masky);
                    
                    ind = spacewin_isinside(d(k).x,d(k).y,W);
                    
                    for kk = 1:numel(fields)
                        f = fields{kk};
                        if f=='t' % special case for time -- it is not included in the data
                            maskeddata(k).(f) = ones([1, sum(ind)])*timevec(k);
                        else
                            maskeddata(k).(f) = d(k).(f)(ind);
                        end
                    end
                end
                
                outdata = struct('spacewin', W, 'timewin', T, 'channel', channel,...
                    'maskid', 0, 'imageid',1); % overwritten later if more than one
                
                % bring in other requested fields
                for k=1:numel(fields)
                    f = fields{k};
                    outdata.(f) = [maskeddata.(f)];
                end
                out(ii) = outdata;
            end
        end
    end
    if ~window_flag && numel(is.maskx)==0
        ii = ii + 1;
        for k=1:numel(d)
            for kk = 1:numel(fields)
                f = fields{kk};
                if f=='t' % special case for time -- it is not included in the data
                    maskeddata(k).(f) = ones([1, numel(d(k).x)])*timevec(k);
                else
                    maskeddata(k).(f) = d(k).(f);
                end
            end
        end
        
        smask = [];
        
        outdata = struct('spacewin', smask, 'timewin', T, 'channel', channel,...
            'maskid', 0, 'imageid',1); % overwritten later if more than one
        
        % bring in other requested fields
        for k=1:numel(fields)
            f = fields{k};
            outdata.(f) = [maskeddata.(f)];
        end
        out(ii) = outdata;
    end
    
    if ~window_flag && numel(is.maskx)>0
        for j = 1:numel(is.maskx)
            ii = ii + 1;
            
            maskx = is.maskx{j};
            masky = is.masky{j};
            
            for k=1:numel(d)
                ind = inpolygon(d(k).x,d(k).y, maskx, masky);
                %ind = spacewin_isinside(d(k).x,d(k).y,W);
                
                for kk = 1:numel(fields)
                    f = fields{kk};
                    if f=='t' % special case for time -- it is not included in the data
                        maskeddata(k).(f) = ones([1, sum(ind)])*timevec(k);
                    else
                        maskeddata(k).(f) = d(k).(f)(ind);
                    end
                end
            end
            
            % Make struct for spatial mask
            smask = struct('x', maskx, 'y', masky, 'type', 'polygon');
            
            % desired fields:
            % x,y,t,spacewin,timewin,frame_time,timevec,channel,maskid
            outdata = struct('spacewin', smask, 'timewin', T, 'channel', channel,...
                'maskid', j, 'imageid',1); % overwritten later if more than one
            
            % bring in other requested fields
            for k=1:numel(fields)
                f = fields{k};
                outdata.(f) = [maskeddata.(f)];
            end
            
            out(ii) = outdata;
        end
    end
end
end
