function result = fixupTobiiCalResult(calResult,eyes)
result = calResult;
if all(eyes)
    % we want data for both eyes, so we're done
    return
end

% only have one of the eyes, remove data for the other eye
for p=1:length(result.points)
    if ~eyes(1)
        result.points(p).samples = rmfield(result.points(p).samples,'left');
    end
    if ~eyes(2)
        result.points(p).samples = rmfield(result.points(p).samples,'right');
    end
end
end
