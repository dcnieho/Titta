function rec = newCalRecord(kind)
% Create a calibration session record with all its fields present. Fields
% that are not filled in (yet) are empty, status fields are nan.
switch kind
    case 'standardAttempt'      % session.attempt{} of Titta.calibrate
        rec = struct('timestamp','', 'device','', 'eye','', 'setupStatus',nan, ...
            'cal',[], 'val',{{}}, 'status',nan, 'valReviewStatus',nan);
    case 'standardCal'          % attempt.cal of Titta.calibrate
        rec = struct('status',1, 'pointStatus',{{}}, 'flips',[], 'pointPos',[], 'pointTs',[], ...
            'result',[], 'computedCal',[], 'calibratedEyes',[], 'data',[], 'timestamp','');
    case 'standardVal'          % attempt.val{} of Titta.calibrate
        rec = struct('status',1, 'gazeData',[], 'flips',[], 'pointPos',[], 'pointTs',[], ...
            'allData',[], 'timestamp','');
    case 'advancedAttempt'      % session.attempt{} of Titta.calibrateAdvanced
        rec = struct('timestamp','', 'device','', 'eye','', 'cal',{{}}, 'val',{{}}, 'loadedFrom',[]);
    case 'advancedCal'          % attempt.cal{} of Titta.calibrateAdvanced, one per collect or discard action
        rec = struct('point',nan(1,5), 'timestamp','', 'wasCancelled',false, 'wasDiscarded',false, ...
            'collectStatus',[], 'discardStatus',[], 'computeResult',[], 'computedCal',[], 'calibratedEyes',[]);
    case 'advancedVal'          % attempt.val{} of Titta.calibrateAdvanced, one per collect or discard action
        rec = struct('point',nan(1,5), 'timestamp','', 'whichCal',0, 'wasCancelled',false, 'wasDiscarded',false, ...
            'gazeData',[], 'allPoints',[]);
    otherwise
        error('Titta: calibration record type ''%s'' not known',kind)
end
end
