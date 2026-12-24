function eyes = snapshotEyes(cal)
% Recover the full applied mask, including older snapshots without a mask.
    eyes = [];
    if Titta.detail.hasValue(cal,'calibratedEyes')
        eyes = logical(cal.calibratedEyes(:).');
        return
    elseif Titta.detail.hasValue(cal,'result')
        cal = cal.result;
    elseif Titta.detail.hasValue(cal,'computeResult')
        cal = cal.computeResult;
    end
    if ~Titta.detail.hasValue(cal,'status') || ~ischar(cal.status), return; end % no calibration result
    switch lower(cal.status)
        case 'success',         eyes = [true true];
        case 'successlefteye',  eyes = [true false];
        case 'successrighteye', eyes = [false true];
    end
end
