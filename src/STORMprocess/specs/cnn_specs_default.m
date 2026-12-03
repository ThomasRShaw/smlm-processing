function specs = cnn_specs_default(specs)
% CNN_SPECS_DEFAULT add default deep-learning (AutoDS3D) fitting settings to STORMprocess specs
%    SPECS = CNN_SPECS_DEFAULT(SPECS) adds any of these fields that are missing
%    (to every channel). They are used when specs.fit_method = 'cnn' (see
%    CNN_FIT_MOVIE):
%
%      cnn_model_dir   folder with net.pt and param.pickle (an AutoDS3D model) ''
%      cnn_threshold   detection threshold of the AutoDS3D decoder           35
%      cnn_preprocess  'calibrated': calibrated camera images (sCMOS: offset,
%                      gain and bad pixels per pixel), scaled back to counts
%                      with the median gain, as the model expects;
%                      'raw': raw camera counts (as before Dec 2026)     'calibrated'
%      cnn_bg_frames   background = per-pixel minimum over blocks of this
%                      many frames (as for the model's training)            100
%
%    The Python program and the AutoDS3D code folder depend on the computer
%    and are set with CNN_SETUP.

defaults = struct('cnn_model_dir', '', 'cnn_threshold', 35, ...
    'cnn_preprocess', 'calibrated', 'cnn_bg_frames', 100);
f = fieldnames(defaults);
for k = 1:numel(f)
    if ~isfield(specs, f{k})
        [specs.(f{k})] = deal(defaults.(f{k}));
    else
        for i = 1:numel(specs)
            if isempty(specs(i).(f{k})) && ~strcmp(f{k}, 'cnn_model_dir')
                specs(i).(f{k}) = defaults.(f{k});
            end
        end
    end
end
