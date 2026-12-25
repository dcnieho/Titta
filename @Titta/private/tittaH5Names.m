function keys = tittaH5Names(names)
% Preserve acronym runs (cameraID, SDKVersion) and existing separators.
% Keep dimensions together (acc1D becomes acc_1d).
keys = regexprep(names,'(\d+)D(?![a-z])','_$1d');
% Plural acronyms are one word (availableSDKs becomes available_sdks).
keys = regexprep(keys,'([A-Z]{2,})s(?![a-z])','$1S');
keys = regexprep(keys,'([A-Z]+)([A-Z][a-z])','$1_$2');
keys = regexprep(keys,'([a-z0-9])([A-Z])','$1_$2');
keys = regexprep(lower(keys),'[^a-z0-9]+','_');
keys = regexprep(keys,'^_|_$','');
assert(~any(cellfun(@isempty,keys)) && numel(unique(keys))==numel(keys),...
    'Fields must have distinct, nonempty snake_case names: %s',strjoin(names,', '))
end
