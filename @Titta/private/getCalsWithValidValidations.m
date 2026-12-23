function iValid = getCalsWithValidValidations(cal)
iValid = find(cellfun(@(x) ~isempty(Titta.latestValidation(x)),cal));
end
