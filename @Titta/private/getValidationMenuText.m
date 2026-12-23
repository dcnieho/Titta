function txt = getValidationMenuText(eye,eyeColors,avgQuality)
degChar = char(176);
[strl,strr,strsep] = deal('');
if ismember(eye,{'both','left'})
    strl = sprintf( '<color=%s>Left<color>: %.2f%s (loss %.0f%%)',clr2hex(eyeColors{1}),avgQuality.acc1D( 1 ),degChar,avgQuality.dataLoss( 1 )*100);
end
if ismember(eye,{'both','right'})
    idx = 1+strcmp(eye,'both');
    strr = sprintf('<color=%s>Right<color>: %.2f%s (loss %.0f%%)',clr2hex(eyeColors{2}),avgQuality.acc1D(idx),degChar,avgQuality.dataLoss(idx)*100);
end
if strcmp(eye,'both')
    strsep = ', ';
end
txt = sprintf('val: %s%s%s',strl,strsep,strr);
end
