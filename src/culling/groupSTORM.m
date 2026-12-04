function data = groupSTORM(rawdata, window, zwindow)
%% merge duplicates that are within a window
% DATA = GROUPSTORM(RAWDATA, WINDOW) merges localizations in consecutive
% frames that are closer than WINDOW in x and y (to the mean position of the
% group so far). All fields are averaged over the group; NframesOn is the
% number of frames merged.
%
% DATA = GROUPSTORM(RAWDATA, WINDOW, ZWINDOW) for 3D data (a z field) also
% requires the z difference to be less than ZWINDOW. ZWINDOW = Inf (or [],
% or data without z) groups by x and y only, as before.
if nargin < 3 || isempty(zwindow)
    zwindow = Inf;
end

nframes = numel(rawdata);
sz = size(rawdata);
if sz(2) ~= nframes
    rawdata = rawdata';
    rawdata = rawdata(:);
end

lastx = []; lasty = [];
lastNframesOn = [];

data = [];
data(nframes).x = [];
data(nframes).y = [];

fields = fieldnames(rawdata(1));
usez = isfinite(zwindow) && any(strcmp(fields, 'z'));
fields = fields(~strcmp(fields, 'stdJ1'));

for f = 1:numel(fields),
    laststruct.(fields{f}) = [];
    data(nframes).(fields{f}) = [];
end

% Loop through frames
for i=1:nframes,
    %load in data from current frame.
    currentx = rawdata(i).x(:)';
    currenty = rawdata(i).y(:)';
    currentstruct = rawdata(i);
    if usez
        currentz = rawdata(i).z(:)'; % (not summed: compared with the group means)
    end

    NframesOn = ones(size(currentx));
    count1 = 1;
    % Check points that were in last frame
    for k=1:length(lastx),
        % see if there is a new signal within _window_ of point k from last frame
        ind = find((lastx(k)/lastNframesOn(k) - currentx).^2 + ...
                    (lasty(k)/lastNframesOn(k) - currenty ).^2 < window^2 );
        if usez && ~isempty(ind)
            ind = ind(abs(laststruct.z(k)/lastNframesOn(k) - currentz(ind)) < zwindow);
        end

        if isempty(ind),
            % if not, record the data from the last frame;
            for f = 1:numel(fields),
                field = fields{f};
                data(i-1).(field)(count1) = laststruct.(field)(k) / lastNframesOn(k);
            end

            data(i-1).NframesOn(count1) = lastNframesOn(k);
            count1 = count1+1;
        else
            % if so, add the values to record when the signal goes
            % away later.
            %TODO: note that if there are two close things, it adds both. Is that what we want?
            % (note, this is not a concern for single emitter fitting)
            for m=1:length(ind),
                currentx(ind(m)) = lastx(k) + currentx(ind(m));
                currenty(ind(m)) = lasty(k) + currenty(ind(m));
                for f = 1:numel(fields),
                    field = fields{f};
                    lvar = laststruct.(field)(k);
                    cvar = currentstruct.(field)(ind(m));
                    
                    currentstruct.(field)(ind(m)) = lvar + cvar;
                end

                NframesOn(ind(m)) = lastNframesOn(k) + 1;
            end
        end
    end

    % update last data for next pass.
    lastx = currentx;
    lasty = currenty;
    laststruct = currentstruct;

    lastNframesOn = NframesOn;
end

% record data from last frame.
for k=1:length(lastx),
    for f = 1:numel(fields),
        field = fields{f};
        data(i).(field)(k) = laststruct.(field)(k) / lastNframesOn(k);
    end

    data(i).NframesOn(k) = lastNframesOn(k);
end

if sz(2) ~= nframes
    data = reshape(data, sz(2), sz(1))';
end
