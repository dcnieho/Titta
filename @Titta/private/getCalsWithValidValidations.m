function iValid = getCalsWithValidValidations(cal)
iValid = find(cellfun(@(x) isfield(x,'val') && any(cellfun(@(y) y.status, x.val)==1),cal));
end
