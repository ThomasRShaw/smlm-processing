function csv_to_imagedata_to_fits

%%% cd /lipid/group/data/Jenny/2021_11_18_Ramos-latA-phalloidin/0uM_latA %%%

% Get the right csv_to_struct (includes a 1-px shift for applying transform in coriolis)
csv_to_struct_batch_mod_JCF

imagedata_to_fits

end
