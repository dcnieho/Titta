function idx = getDisabledEyeIndex(eye)
% Index of the eye to cross out in the head display (0 = neither, 1 = left, 2 = right).
eyes = Titta.eyeMask(eye);
idx = ~eyes(1) + 2*~eyes(2);
end
