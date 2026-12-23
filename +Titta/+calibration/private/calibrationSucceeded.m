function ok = calibrationSucceeded(result)
ok = result.status==0 && isfield(result,'calibrationResult') && ...
    any(strcmpi(result.calibrationResult.status,{'success','successLeftEye','successRightEye'}));
end
