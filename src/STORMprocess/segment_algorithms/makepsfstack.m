function [psfstack,bgstack,Ninframe] = makepsfstack(Iall, Ibg, coords, dL)
    nframes = size(Iall,3);
    dL = round(dL); % dL is used for indexing, so should be integer
    
    % compute frame offsets.
    % indices for frame i are:
    %  (1:Ninframe(i)) + frameOff(i)
    next = 0;
    Ninframe = zeros(1,nframes);
    frameOff = zeros(1,nframes);
    for i = 1:nframes
        Ninframe(i) = size(coords{i},1);
        frameOff(i) = next;
        next = next + Ninframe(i);
    end

    n = next; % total number of psfs in stack

    roiwidth = 2*dL + 1;
    psfstack = zeros(roiwidth,roiwidth,n);
    bgstack = zeros(roiwidth,roiwidth,n);
    for i = 1:nframes
        c = coords{i};
        I = Iall(:,:,i);
        if numel(c) > 0 %sum(c(:))>0 %deal with nothing making it through segmentation this frame.
            for j = 1:size(c,1)
                next = j + frameOff(i);
                % left, right, top, bottom of roi (region of interest)
                l = c(j,1) - dL; r = c(j,1) + dL;
                t = c(j,2) - dL; b = c(j,2) + dL;
                roi = I(t:b,l:r);
                Broi = Ibg(t:b,l:r);
                psfstack(:,:,next) = roi;
                bgstack(:,:,next) = Broi;
            end
        end
    end
end
