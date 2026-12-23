function txt = getAverageDataQualityText(eye,eyeColors,avgQuality)
degChar = char(176);
[strl,strr,strsep] = deal('');
if ~isempty(avgQuality)
    if ismember(eye,{'both','left'})
        strl = sprintf(' <color=%s>Left eye<color>:  %.2f%s   %.2f%s   %.2f%s  %3.0f%%',clr2hex(eyeColors{1}),avgQuality.acc1D( 1 ),degChar,avgQuality.STD1D( 1 ),degChar,avgQuality.RMS1D( 1 ),degChar,avgQuality.dataLoss( 1 )*100);
    end
    if ismember(eye,{'both','right'})
        idx = 1+strcmp(eye,'both');
        strr = sprintf('<color=%s>Right eye<color>:  %.2f%s   %.2f%s   %.2f%s  %3.0f%%',clr2hex(eyeColors{2}),avgQuality.acc1D(idx),degChar,avgQuality.STD1D(idx),degChar,avgQuality.RMS1D(idx),degChar,avgQuality.dataLoss(idx)*100);
    end
    if strcmp(eye,'both')
        strsep = '\n';
    end
end
txt = sprintf('<u>Validation<u>  <i>offset   SD    RMS-S2S  loss<i>\n%s%s%s',strl,strsep,strr);
end
