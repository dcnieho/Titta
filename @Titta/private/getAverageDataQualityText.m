function txt = getAverageDataQualityText(eye,eyeColors,avgQuality)
degChar = char(176);
[strl,strr,strsep] = deal('');
if ~isempty(avgQuality)
    eyes = Titta.eyeMask(eye);
    if isfield(avgQuality,'validatedEyes'), eyes = avgQuality.validatedEyes; end
    if eyes(1)
        strl = sprintf(' <color=%s>Left eye<color>:  %.2f%s   %.2f%s   %.2f%s  %3.0f%%',clr2hex(eyeColors{1}),avgQuality.acc1D( 1 ),degChar,avgQuality.STD1D( 1 ),degChar,avgQuality.RMS1D( 1 ),degChar,avgQuality.dataLoss( 1 ));
    end
    if eyes(2)
        idx = nnz(eyes);
        strr = sprintf('<color=%s>Right eye<color>:  %.2f%s   %.2f%s   %.2f%s  %3.0f%%',clr2hex(eyeColors{2}),avgQuality.acc1D(idx),degChar,avgQuality.STD1D(idx),degChar,avgQuality.RMS1D(idx),degChar,avgQuality.dataLoss(idx));
    end
    if all(eyes)
        strsep = '\n';
    end
end
txt = sprintf('<u>Validation<u>  <i>offset   SD    RMS-S2S  loss<i>\n%s%s%s',strl,strsep,strr);
end
