function txt = getDataQualityPointHoverText(eye,eyeColors,quality)
degChar = char(176);
if ~isfield(quality,'left'), eye = 'right'; end
if ~isfield(quality,'right'), eye = 'left'; end
if strcmp(eye,'both')
    lE = quality.left;
    rE = quality.right;
    c1 = clr2hex(eyeColors{1});
    c2 = clr2hex(eyeColors{2});
    numSpace = sum([lE.acc2D(1)<0 lE.acc2D(2)<0]);
    spaces = repmat(' ',1,numSpace);
    txt = sprintf('Offset:       <color=%s>%.2f%s, (%.2f%s,%.2f%s)<color>, <color=%s>%.2f%s, (%.2f%s,%.2f%s)<color>\nPrecision SD:        <color=%s>%.2f%s<color>%s                 <color=%s>%.2f%s<color>\nPrecision RMS:       <color=%s>%.2f%s<color>%s                 <color=%s>%.2f%s<color>\nData loss:            <color=%s>%3.0f%%<color>%s                  <color=%s>%3.0f%%<color>',c1,lE.acc1D,degChar,lE.acc2D(1),degChar,lE.acc2D(2),degChar, c2,rE.acc1D,degChar,rE.acc2D(1),degChar,rE.acc2D(2),degChar, c1,lE.STD1D,degChar, spaces,c2,rE.STD1D,degChar, c1,lE.RMS1D,degChar, spaces,c2,rE.RMS1D,degChar, c1,lE.dataLoss, spaces,c2,rE.dataLoss);
elseif strcmp(eye,'left')
    lE = quality.left;
    c = clr2hex(eyeColors{1});
    txt = sprintf('Offset:       <color=%s>%.2f%s, (%.2f%s,%.2f%s)<color>\nPrecision SD:        <color=%s>%.2f%s<color>\nPrecision RMS:       <color=%s>%.2f%s<color>\nData loss:            <color=%s>%3.0f%%<color>',c,lE.acc1D,degChar,lE.acc2D(1),degChar,lE.acc2D(2),degChar, c,lE.STD1D,degChar, c,lE.RMS1D,degChar, c,lE.dataLoss);
elseif strcmp(eye,'right')
    rE = quality.right;
    c = clr2hex(eyeColors{2});
    txt = sprintf('Offset:       <color=%s>%.2f%s, (%.2f%s,%.2f%s)<color>\nPrecision SD:        <color=%s>%.2f%s<color>\nPrecision RMS:       <color=%s>%.2f%s<color>\nData loss:            <color=%s>%3.0f%%<color>',c,rE.acc1D,degChar,rE.acc2D(1),degChar,rE.acc2D(2),degChar, c,rE.STD1D,degChar, c,rE.RMS1D,degChar, c,rE.dataLoss);
end
end
