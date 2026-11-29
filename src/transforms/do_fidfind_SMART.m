left_inds = [1,512,1,512];
right_inds = [513,1024,1,512];

left_inds = [1,256,1,256];
right_inds = [257,512,1,256];

[all_data1 all_data2 rough_tform, dims1, dims2] = fidfind([], 'channel_dims', {left_inds, right_inds});

Version = 1;
1
save fiducial_fits.mat all_data1 all_data2 rough_tform dims1 dims2 Version
