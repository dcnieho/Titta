function tag = makeAOITag(tagName,groupName)
    tag.tag_name    = tagName;
    tag.group_name  = '';
    if nargin>1 && ~isempty(groupName)
        tag.group_name  = groupName;
    end
end
