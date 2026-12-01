function [Imerge, If, ir] = imerge_from_imagestruct(istruct, varargin)
% IMERGE_FROM_IMAGESTRUCT render a (merged, colored) reconstruction
%    [IMERGE, IF, IR] = IMERGE_FROM_IMAGESTRUCT(ISTRUCT) renders the region
%    and pixel grid given by ISTRUCT.imageref. IMERGE is the merged RGB image,
%    IF{i} the RGB image of channel i (both single precision, 0..1).
%
%    To render only part of the field of view, or with coarser pixels, set
%    ISTRUCT.imageref to a different imref2d (e.g. from DEFAULT_IREF with a
%    window). Brightness (cmin/cmax) and blur (sigmablur) keep the same meaning
%    as at pixel size ISTRUCT.psize.
%
%    Before rendering, the memory needed is checked against the memory that
%    is free (see CHECK_MEMORY). If it is too much, an error with identifier
%    'smlm:notEnoughMemory' is thrown instead of risking a MATLAB crash.

if isfield(istruct, 'data') && ~isempty(istruct.data)
    ds = istruct.data;
elseif isfield(istruct, 'data_fname') && ~isempty(istruct.data_fname)
    ds = load(lab_path(istruct.data_fname));
else
    error('imerge_from_imagestruct: no data or data_fname');
end

% handle varargin
if numel(varargin) > 0
    m1 = 1; f1 = 1;
    m2 = size(ds.data{1},1);
    f2 = size(ds.data{1},2);
    nf = f2;
    for i = 1:2:numel(varargin)
        switch varargin{i}
            case {'First', 'first'}
                m1 = varargin{i+1}(1); % movie1
                f1 = varargin{i+1}(2); % frame1
            case {'Last', 'last'}
                m2 = varargin{i+1}(1); % last movie
                f2 = varargin{i+1}(2); % last frame
        end
    end
    ds.data = cellfun(@(s) s', ds.data, 'UniformOutput', false);
    inds = ((m1 - 1)*nf + f1) : ((m2 - 1)*nf + f2);
    ds.data = cellfun(@(s) s(inds), ds.data, 'UniformOutput', false);
end

if numel(ds.data) ~= istruct.channels
    error('imerge_from_imagestruct: data has different number of channels from imagestruct');
end

if ~strcmp(ds.units, istruct.units)
    error('imerge_from_imagestruct: data has different units from imagestruct');
end

if isfield(istruct, 'imageref')
    ir = istruct.imageref;
else
    ir = default_iref(ds.data{1}, istruct.psize);
end

% pixel size actually used for this rendering. Usually equal to istruct.psize,
% but a viewer may render a coarser overview or a sub-region.
pix = ir.PixelExtentInWorldX;

% Check memory before allocating anything large. Per pixel: merged RGB (12 B)
% + RGB per channel (12 B each) + temporary images while rendering one
% channel (histogram 8 B as double + 3 single images 12 B). Per localization:
% coordinate copies and bin indices (~32 B).
npix = prod(ir.ImageSize);
maxpts = max(cellfun(@(d) sum(arrayfun(@(s) numel(s.x), d(:))), ds.data));
nbytes = npix*(12 + 12*istruct.channels + 20) + 32*maxpts;
check_memory(nbytes, sprintf('Rendering a %d x %d pixel image', ...
    ir.ImageSize(2), ir.ImageSize(1)));

Imerge = zeros([ir.ImageSize, 3], 'single');
If = cell(1,3);
% Make images for each channel
for i = 1:istruct.channels
    d = ds.data{i};

    I = single(reconstruct(d, ir));

    % keep brightness the same as at pixel size psize (counts per pixel
    % grow with pixel area)
    if abs(pix/istruct.psize - 1) > 1e-6
        I = I * (istruct.psize/pix)^2;
    end

    % sigmas need to be in units of reconstruction pixels
    sigma = istruct.sigmablur(i)/pix;

%     PSF = 2*pi*sigma^2*fspecial('gaussian', ceil(4*sigma), sigma);
    PSF = fspecial('gaussian', ceil(4*sigma), sigma);

    Iblur = imfilter(I, PSF, 'replicate');
    clear I

    cmin = istruct.cmin(i);
    cmax = istruct.cmax(i);

    % scale to a color
    col = col2rgb(istruct.color{i});

%     If{i} = ind2rgb( 1 + uint8((cm_size - 1)*(Iblur - cmin)/(cmax - cmin)), ...
%                         cm*diag(col));
                    
    I = min(1,(Iblur - cmin)/(cmax - cmin)); % scale to [0,1]
    If{i} = cat(3, I * col(1), I * col(2), I * col(3));

    Imerge = Imerge + If{i};
end


function rgb = col2rgb(col)
if isnumeric(col) && isequal(size(col), [1 3])
    rgb=col;
else
    if ~ischar(col)
        error('col2rgb: col must be a string or a 1x3 matrix');
    end
    switch col
        case {'y', 'yellow'}
            rgb = [1 1 0];
        case {'m', 'magenta'}
            rgb = [1 0 1];
        case {'c', 'cyan'}
            rgb = [0 1 1];
        case {'r', 'red'}
            rgb = [1 0 0];
        case {'g', 'green'}
            rgb = [0 1 0];
        case {'b', 'blue'}
            rgb = [0 0 1];
        case {'w', 'white'}
            rgb = [1 1 1];
        case {'k', 'black'}
            rgb = [0 0 0];
    end
end
