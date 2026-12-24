function eyes = snapshotEyes(cal)
% Recover the full applied mask, including older snapshots without a mask.
    eyes = [];
    if isfield(cal,'calibratedEyes')
        eyes = logical(cal.calibratedEyes(:).');
        return
    elseif isfield(cal,'result')
        cal = cal.result;
    elseif isfield(cal,'computeResult')
        cal = cal.computeResult;
    end
    if isempty(cal) || ~isfield(cal,'status'), return; end
    switch lower(cal.status)
        case 'success',         eyes = [true true];
        case 'successlefteye',  eyes = [true false];
        case 'successrighteye', eyes = [false true];
    end
end
