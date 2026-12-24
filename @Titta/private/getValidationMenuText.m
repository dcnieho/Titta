function txt = getValidationMenuText(eye,eyeColors,avgQuality)
eyes = Titta.eyeMask(eye);
if isfield(avgQuality,'validatedEyes'), eyes = avgQuality.validatedEyes; end
degChar = char(176);
[strl,strr,strsep] = deal('');
if eyes(1)
    strl = sprintf( '<color=%s>Left<color>: %.2f%s (loss %.0f%%)',clr2hex(eyeColors{1}),avgQuality.acc1D( 1 ),degChar,avgQuality.dataLoss( 1 ));
end
if eyes(2)
    idx = nnz(eyes);
    strr = sprintf('<color=%s>Right<color>: %.2f%s (loss %.0f%%)',clr2hex(eyeColors{2}),avgQuality.acc1D(idx),degChar,avgQuality.dataLoss(idx));
end
if all(eyes)
    strsep = ', ';
end
txt = sprintf('val: %s%s%s',strl,strsep,strr);
end
