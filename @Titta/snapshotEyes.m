function eyes = snapshotEyes(cal)
% Recover the full applied mask, including older snapshots without a mask.
    eyes = [];
    if hasValue(cal,'calibratedEyes')
        eyes = logical(cal.calibratedEyes(:).');
        return
    elseif hasValue(cal,'result')
        cal = cal.result;
    elseif hasValue(cal,'computeResult')
        cal = cal.computeResult;
    end
    if ~hasValue(cal,'status') || ~ischar(cal.status), return; end % no calibration result
    switch lower(cal.status)
        case 'success',         eyes = [true true];
        case 'successlefteye',  eyes = [true false];
        case 'successrighteye', eyes = [false true];
    end
end
