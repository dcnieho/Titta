function has = hasValue(s,field)
% true if the struct has this field and it is filled in
has = isfield(s,field) && ~isempty(s.(field));
end
