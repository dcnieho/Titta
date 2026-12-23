function eyes = eyeMask(mode)
% Logical [left right] for a Titta instance or a calibrateEye setting.
if isa(mode,'Titta'), mode = mode.settings.calibrateEye; end
if isstruct(mode), mode = mode.calibrateEye; end
switch mode
    case 'both',  eyes = [true true];
    case 'left',  eyes = [true false];
    case 'right', eyes = [false true];
    otherwise, error('Unknown calibration eye. Expected both, left or right.')
end
end
