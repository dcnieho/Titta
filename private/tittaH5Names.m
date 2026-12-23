function keys = tittaH5Names(names)
% Preserve acronym runs (cameraID, SDKVersion) and existing separators.
keys = regexprep(names,'([A-Z]+)([A-Z][a-z])','$1_$2');
keys = regexprep(keys,'([a-z0-9])([A-Z])','$1_$2');
keys = regexprep(lower(keys),'[^a-z0-9]+','_');
keys = regexprep(keys,'^_|_$','');
assert(~any(cellfun(@isempty,keys)) && numel(unique(keys))==numel(keys),...
    'Fields must have distinct, nonempty snake_case names: %s',strjoin(names,', '))
end
