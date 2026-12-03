function ok = fit_folders(folders, varargin)
% FIT_FOLDERS run the fitting step (STORMprocess) for one or more datasets
%    FIT_FOLDERS(FOLDERS) does, for each dataset folder, what the "Do fits"
%    button of coriolis_gui does: it loads record.mat, runs STORMprocess with
%    record.SPspecs, saves the fits to record.fits_fname (usually fits.mat)
%    and saves the updated record.mat (movie metadata; for 'multiemitter'
%    channels, xroi/yroi culling switched off). Afterwards the dataset can be
%    opened in coriolis_gui on any computer to continue with the other steps.
%
%    Meant for batch jobs on a GPU node, e.g. on Great Lakes (see
%    greatlakes_fit.sbatch and README.md in this folder), but works anywhere.
%
%    FOLDERS is a folder name, a cell array of folder names, or the name of a
%    text file with one folder per line (empty lines and lines starting with
%    # are ignored). Each folder must contain record.mat with fitting settings
%    (set them in coriolis_gui and save) and the movies it lists.
%
%    FIT_FOLDERS(FOLDERS, 'Overwrite', true) refits folders that already have
%    a fits file (default false: they are skipped).
%
%    OK = FIT_FOLDERS(...) returns true for each folder that was fitted or
%    skipped. Without an output argument, an error is raised at the end if any
%    folder failed (so a batch job is marked as failed); the other folders are
%    still processed.

p = inputParser;
p.addParameter('Overwrite', false);
p.parse(varargin{:});
overwrite = logical(p.Results.Overwrite);

folders = folder_list(folders);
ok = false(1, numel(folders));
msgs = cell(1, numel(folders));
here = pwd;
restore = onCleanup(@() cd(here));

for i = 1:numel(folders)
    f = folders{i};
    fprintf('\n=== [%d/%d] %s\n', i, numel(folders), f);
    t0 = tic;
    try
        cd(lab_path(f)); % folder lists may use another computer's paths
        if ~exist('record.mat', 'file')
            error('fit_folders:noRecord', 'no record.mat in this folder (set up fitting in coriolis_gui and save)');
        end
        record = load('record.mat');
        if ~isfield(record, 'SPspecs') || isempty(record.SPspecs)
            error('fit_folders:noSpecs', 'record.mat has no fitting settings (SPspecs)');
        end
        fitsname = 'fits.mat';
        if isfield(record, 'fits_fname') && ~isempty(record.fits_fname)
            fitsname = record.fits_fname;
        end
        if exist(fitsname, 'file') && ~overwrite
            fprintf('%s already exists: skipped (use ''Overwrite'', true to refit)\n', fitsname);
            ok(i) = true; msgs{i} = 'skipped (already fitted)';
            cd(here);
            continue
        end
        check_movies(record.SPspecs);

        [data, ~, metadata] = STORMprocess(record.SPspecs);

        fits.data = data;
        fits.date = datetime;
        fits.produced_by = 'STORMprocess';
        fits.units = 'px';
        save(fitsname, '-struct', 'fits', '-v7.3');

        record.metadata = metadata;
        if isfield(record, 'cullspecs')
            for c = 1:min(numel(record.SPspecs), numel(record.cullspecs))
                [record.cullspecs{c}, changed] = cullspecs_for_fit_method(record.cullspecs{c}, ...
                    record.SPspecs(c).fit_method);
                if changed
                    fprintf('channel %d (%s): culling settings adapted (see cullspecs_for_fit_method)\n', ...
                        c, record.SPspecs(c).fit_method);
                end
            end
        end
        save('record.mat', '-struct', 'record');

        n = sum(cellfun(@(d) sum(arrayfun(@(s) numel(s.x), d(:))), data));
        msgs{i} = sprintf('fitted: %d localizations in %.0f s', n, toc(t0));
        ok(i) = true;
    catch ME
        msgs{i} = ['FAILED: ' ME.message];
        fprintf(2, 'FAILED: %s\n', getReport(ME, 'extended', 'hyperlinks', 'off'));
    end
    cd(here);
    fprintf('%s\n', msgs{i});
end

fprintf('\n=== Summary\n');
for i = 1:numel(folders)
    fprintf('%-8s %s\n   %s\n', ternary(ok(i), 'ok', 'FAILED'), folders{i}, msgs{i});
end
if nargout == 0
    if ~all(ok)
        error('fit_folders:failed', '%d of %d folders failed (see above)', nnz(~ok), numel(folders));
    end
    clear ok
end
end


function folders = folder_list(folders)
if ischar(folders) || isstring(folders)
    folders = char(folders);
    if exist(folders, 'file') == 2      % a text file with one folder per line
        lines = strtrim(splitlines(fileread(folders)));
        folders = lines(~cellfun(@isempty, lines) & ~startsWith(lines, '#'))';
    else
        folders = {folders};
    end
end
folders = cellfun(@char, cellstr(folders), 'UniformOutput', false);
% remove quotes around paths (as written by Windows "Copy as path")
folders = regexprep(strtrim(folders), '^"(.*)"$', '$1');
end

function check_movies(specs)
% fail early, with a clear message, if a movie listed in the record is missing
for c = 1:numel(specs)
    for k = 1:numel(specs(c).movie_fnames)
        m = specs(c).movie_fnames{k};
        if ~exist(lab_path(m), 'file')   % full paths from other computers are translated
            error('fit_folders:noMovie', 'movie %s (channel %d) not found in this dataset folder.', m, c);
        end
    end
end
end

function s = ternary(c, a, b)
if c, s = a; else, s = b; end
end
