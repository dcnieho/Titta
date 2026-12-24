function files = parseFileNames(files)

fnames  = {files.fname}.';
[~,i]   = natsortfiles(fnames);
fnames  = fnames(i);
files   = files(i);
% ophakked trial files end in _R and the run number. The subject name may
% itself contain _R.
tokens  = regexp(fnames,'^(.+)_R(\d+)$','tokens','once');
for p=1:length(tokens)
    if ~isempty(tokens{p})
        files(p).subj    = tokens{p}{1};
        files(p).runnr   = str2double(tokens{p}{2});
    end
end
