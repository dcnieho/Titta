function [files,n] = sessionFiles(folder)
% A session exported both ways should only be analysed once. Prefer MAT.
files = [dir(fullfile(folder,'*.mat')); dir(fullfile(folder,'*.h5'))];
if ~isempty(files)
    [~,names] = cellfun(@fileparts,{files.name},'UniformOutput',false);
    [files.fname] = names{:};
    [~,first] = unique(names);
    files = files(first);
end
n = numel(files);
end
