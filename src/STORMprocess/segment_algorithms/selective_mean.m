function [Ibg, In, Ip] = selective_mean(Iall, coords, radius)
    [height, width, nFrames] = size(Iall);
    
    radius = round(radius-.5);

    %% set stuff near coords to nan
    % (all (2*radius+1)^2 pixels around each point, inside the image; vectorized
    % per frame, same pixels as the original per-pixel loop)
    [ox, oy] = meshgrid(-radius:radius, -radius:radius);
    ox = ox(:)'; oy = oy(:)';
    for i = 1:nFrames % loop over frames
        c = coords{i};
        if isempty(c), continue, end
        xinds = round(c(:,1)) + ox;   % n points x (2*radius+1)^2 offsets
        yinds = round(c(:,2)) + oy;
        ok = xinds <= width & xinds > 0 & yinds <= height & yinds > 0;
        frame = Iall(:,:,i);
        frame(sub2ind([height, width], yinds(ok), xinds(ok))) = NaN;
        Iall(:,:,i) = frame;
    end


    % Set outputs
    Ibg = mean(Iall, 3, 'omitnan');
    Ivar = var(Iall, 0, 3, 'omitnan');
    In = sum(~isnan(Iall),3);
    Ichisq = In .* Ivar ./ Ibg;
    Ip = 1 - chi2cdf(Ichisq, In);
