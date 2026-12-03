function out = apply_field_correction(data, record)
% APPLY_FIELD_CORRECTION correct positions for errors that depend on where in the field of view they are
%    OUT = APPLY_FIELD_CORRECTION(DATA, RECORD) corrects the localizations of
%    DATA (in nm, after dilate_block) with the map in
%    RECORD.field_correction_fname (found on any lab computer via lab_path).
%    For each localization, the map is read (bilinear) at its camera
%    position and its bias is subtracted:
%        x = x - dx_nm,  y = y - dy_nm,  z = z - dz_nm  (z: if both have it)
%    Localizations outside the map's coverage (NaN in the map, or outside it)
%    are dropped.
%
%    Map file (e.g. field_correction_B06.mat, from a bead scan across the
%    camera; see L:\global mfiles\AutoDS3D\models):
%      dx_nm, dy_nm (, dz_nm)  bias maps, rows x columns of camera pixels of
%                               the area the map was made on; NaN = no data
%      nm_per_px               pixel size in the sample (checked against the
%                               camera settings)
%      camera_aoi_left_top_one_based  [left top] sensor pixel of map pixel (1,1)
%      map_id                  (description)
%
%    Positions are camera (sensor) coordinates: the lab code's fits are in
%    sensor pixels with pixel centres at integers (see STORMprocess).
%
%    The map is read at the raw camera position, so it is not applied to a
%    channel that is registered onto another one (record.tform_channel):
%    that gives an error for now.

if ~isfield(record, 'field_correction_fname') || isempty(record.field_correction_fname)
    out = data;
    return
end
if ~strcmp(data.units, 'nm')
    error('apply_field_correction:units', 'Field correction needs data in nm (after the conversion to nm).');
end
fname = lab_path(record.field_correction_fname, pwd);
if ~isfile(fname)
    error('apply_field_correction:noFile', 'Field correction file %s not found.', record.field_correction_fname);
end
m = load(fname);
need = {'dx_nm', 'dy_nm', 'nm_per_px', 'camera_aoi_left_top_one_based'};
if ~all(isfield(m, need))
    error('apply_field_correction:format', '%s is not a field correction map (needs %s).', ...
        fname, strjoin(need, ', '));
end
lefttop = double(m.camera_aoi_left_top_one_based);
gx = griddedInterpolant({1:size(m.dx_nm, 1), 1:size(m.dx_nm, 2)}, m.dx_nm, 'linear', 'none');
gy = griddedInterpolant({1:size(m.dy_nm, 1), 1:size(m.dy_nm, 2)}, m.dy_nm, 'linear', 'none');
hasz = isfield(m, 'dz_nm');
if hasz
    gz = griddedInterpolant({1:size(m.dz_nm, 1), 1:size(m.dz_nm, 2)}, m.dz_nm, 'linear', 'none');
end
id = '';
if isfield(m, 'map_id'), id = char(m.map_id); end

out = data;
for c = 1:numel(data.data)
    if isfield(record, 'tform_channel') && ~isempty(record.tform_channel) && any(record.tform_channel == c)
        error('apply_field_correction:registered', ['Channel %d is registered onto another channel ' ...
            '(transform); field correction of registered channels is not supported yet.'], c);
    end
    cs = record.SPspecs(min(c, numel(record.SPspecs))).camera_specs;
    psize = 1e3*cs.pixel_size/cs.magnification;
    if abs(psize - m.nm_per_px) > 0.005*psize
        error('apply_field_correction:pixel', ['The field correction map is for %.2f nm pixels, ' ...
            'but channel %d''s camera settings give %.2f nm.'], m.nm_per_px, c, psize);
    end
    d = data.data{c};
    usez = hasz && isfield(d, 'z');
    nfr = numel(d);
    n = arrayfun(@(s) numel(s.x), d);
    % all localizations of the channel at once
    x = [d.x]; y = [d.y];
    col = x/psize - (lefttop(1) - 1);   % map pixel (1-based), x -> column
    row = y/psize - (lefttop(2) - 1);   % y -> row
    sx = gx(row(:), col(:))'; sy = gy(row(:), col(:))';
    ok = isfinite(sx) & isfinite(sy);
    if usez
        sz = gz(row(:), col(:))';
        ok = ok & isfinite(sz);
    end
    f = fieldnames(d);
    last = 0;
    for k = 1:nfr
        idx = last + (1:n(k));
        last = last + n(k);
        keep = ok(idx);
        for q = 1:numel(f)
            v = d(k).(f{q});
            if numel(v) == n(k)
                d(k).(f{q}) = reshape(v(keep), 1, []);
            end
        end
        d(k).x = d(k).x - sx(idx(keep));
        d(k).y = d(k).y - sy(idx(keep));
        if usez
            d(k).z = d(k).z - sz(idx(keep));
        end
    end
    out.data{c} = d;
    what = 'x, y';
    if usez, what = 'x, y, z'; end
    fprintf('field correction (%s), channel %d: corrected %s; dropped %d of %d localizations (%.1f%%) outside the map\n', ...
        id, c, what, nnz(~ok), numel(ok), 100*nnz(~ok)/max(1, numel(ok)));
    out.field_correction.channel(c) = struct('file', fname, 'map_id', id, ...
        'corrected', what, 'dropped', nnz(~ok), 'total', numel(ok));
end
out.date = datetime;
out.produced_by = [data.produced_by, ', apply_field_correction'];
end
