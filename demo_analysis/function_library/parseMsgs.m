function [times,what,out] = parseMsgs(msgs)

% find starts and ends
iFix   = find(strcmp('FIX ON',msgs(:,2)));

starts = regexp(msgs(:,2),'^STIM ON:\s*(.+?)(?:\s+\[[-+.\d\s]+\])?$','tokens','once');
ends = regexp(msgs(:,2),'^STIM OFF:\s*(.+)$','tokens','once');
iStart = find(~cellfun(@isempty,starts));
iEnd = find(~cellfun(@isempty,ends));
assert(numel(iFix)==numel(iStart) && numel(iStart)==numel(iEnd) && ...
    all(iFix<iStart & iStart<iEnd) && all(iEnd(1:end-1)<iFix(2:end)), ...
    'Expected FIX ON, STIM ON, STIM OFF in that order for every trial.')
starts = vertcat(starts{iStart});
ends = vertcat(ends{iEnd});
assert(isequal(starts,ends),'Stimulus names differ between onset and offset.')

% get times of starts and ends
times.fix   = cat(1,msgs{iFix});
times.start = cat(1,msgs{iStart});
times.end   = cat(1,msgs{iEnd});

what    = starts;

% collect all messages and their timestamps between each start and end
out = cell(size(iFix));
for p=1:length(iFix)
    out{p} = msgs(iFix(p):iEnd(p),:);
end
