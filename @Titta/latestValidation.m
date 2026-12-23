function [idx,val] = latestValidation(attempt,whichCal)
% Return the final usable validation. Supply whichCal for advanced mode.
idx = [];
val = [];
if ~isfield(attempt,'val'), return; end
for k=numel(attempt.val):-1:1
    episode = attempt.val{k};
    if isempty(episode) || (isfield(episode,'wasCancelled') && episode.wasCancelled), continue; end
    discarded = isfield(episode,'wasDiscarded') && episode.wasDiscarded;
    if nargin<2
        if discarded || episode.status~=1, continue; end
        val = episode;
    else
        if episode.whichCal~=whichCal, continue; end
        % A discard can remove the last point. Do not fall back to an
        % older, now obsolete snapshot.
        if discarded || ~isfield(episode,'allPoints') || isempty(episode.allPoints), return; end
        val = episode.allPoints;
    end
    idx = k;
    return
end
end
