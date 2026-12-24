function eyes = eyeMask(mode)
% Logical [left right] for a requested eye.
switch mode
    case 'both',  eyes = [true true];
    case 'left',  eyes = [true false];
    case 'right', eyes = [false true];
    otherwise, error('Unknown calibration eye. Expected both, left or right.')
end
end
