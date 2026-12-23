function message = getValidationQualityMessage(cal,selectedCal)
    % Get a formatted message about data quality during validation
    %
    %    MESSAGE = Titta.getValidationQualityMessage(CAL) formats
    %    the calibration information CAL into a text MESSAGE
    %    informing about achieved data quality.
    %
    %    If CAL is a struct with an array of calibration attemps,
    %    information about the CAL.selectedCal is output. If CAL is
    %    a specific calibration attempt, the message is formatted
    %    for this calibration. CAL may also be the data quality
    %    information for a specific validation session.
    %
    %    MESSAGE = Titta.getValidationQualityMessage(CAL,SELECTEDCAL)
    %    formats the calibration information for specific
    %    calibration SELECTEDCAL in the calibration attempt array
    %    CAL. SELECTEDCAL is a single index in case CAL comes from
    %    Titta.calibrate, and two indices in case it is output from
    %    Titta.calibrateAdvanced.
    %
    %    See also TITTA.CALIBRATE TITTA.CALIBRATEADVANCED

    if isfield(cal,'quality')
        % direct validation quality struct passed in, process
        % directly
        val = cal;
        str = 'Data Quality (computed from validation)';
    else
        % get type of calibration
        if isfield(cal,'type')
            type = cal.type;
        else
            % guess based on number of items in selectedCal
            assert(nargin>=2 && ~isempty(selectedCal),'If you pass in a specific calibration attempt, you must provide the selectedCal input argument')
            if isscalar(selectedCal)
                type = 'standard';
            else
                type = 'advanced';
            end
        end

        % a specific attempt may be passed in, or a whole
        % calibration session. If a whole calibration session, get
        % which specific attempt we should use.
        if isfield(cal,'attempt')   % whole calibration session
            % find selected calibration, that's the one we should
            % output quality info for that
            if nargin<2 || isempty(selectedCal)
                assert(isfield(cal,'selectedCal'),'The user did not select a calibration')
                selectedCal    = cal.selectedCal;
            end
            if isempty(selectedCal) || ~isfinite(selectedCal(1)) || selectedCal(1)<1
                message = 'CALIBRATION: no calibration selected';
                return
            end
            cal = cal.attempt{selectedCal(1)};
        end
        switch type
            case 'standard'
                % find last valid validation
                if ~isfield(cal,'val'), message = 'CALIBRATION: validation not available'; return; end
                iVal= find(cellfun(@(x) x.status, cal.val)==1,1,'last');
                if isempty(iVal), message = 'CALIBRATION: validation not available'; return; end
                val = cal.val{iVal};
                if isfield(val,'quality')
                    str = sprintf('%d Data Quality (computed from validation %d)',selectedCal,iVal);
                else
                    str = sprintf('%d Data Quality',selectedCal);
                end
            case 'advanced'
                % find the active/last valid validation for this
                % calibration, if any
                idx = [];
                if isfield(cal,'val')
                    whichCals = cellfun(@(x) x.whichCal, cal.val);
                    idx     = find(whichCals==selectedCal(2),1,'last');
                end
                if isempty(idx)
                    val = [];
                else
                    if isfield(cal.val{idx},'allPoints')    % this field not existing can occur in advanced calibration if collecting and then discarding all validation data
                        val = cal.val{idx}.allPoints;
                    else
                        val = [];
                    end
                end
                if isempty(val)
                    str = sprintf('%d Data Quality',selectedCal(1));
                else
                    str = sprintf('%d Data Quality (computed from validation %d)',selectedCal(1),idx);
                end
        end
    end
    % get data to put in message, output per eye separately.
    if isfield(val,'quality')
        eyes    = fieldnames(val.quality);
        nPoint  = length(val.quality);
        msg     = cell(1,length(eyes));
        for e=1:length(eyes)
            dat = cell(7,nPoint+1);
            for k=1:nPoint
                valq = val.quality(k).(eyes{e});
                dat(:,k) = {sprintf('%d @ (%.0f,%.0f)',k,val.pointPos(k,2:3)),valq.acc1D,valq.acc2D(1),valq.acc2D(2),valq.STD1D,valq.RMS1D,valq.dataLoss*100};
            end
            % also get average
            dat(:,end) = {'   average   ',val.acc1D(e),val.acc2D(1,e),val.acc2D(2,e),val.STD1D(e),val.RMS1D(e),val.dataLoss(e)*100};
            msg{e} = sprintf('%s eye:\n%s',eyes{e},sprintf('%s\t%.4f\t%.4f\t%.4f\t%.4f\t%.4f\t%.1f\n',dat{:}));
        end
        msg = [msg{:}]; msg(end) = [];
        if exist('OCTAVE_VERSION','builtin') % NB: also for Linux so that output on command line renders correctly. Not needed for all other cases where its text for PTB graphics
            degChar = char([194 176]);
        else
            degChar = char(176);
        end
        message = sprintf('CALIBRATION %s:\npoint\tacc (%s)\taccX (%s)\taccY (%s)\tSTD (%s)\tRMS (%s)\tdata loss (%%)\n%s',str,degChar,degChar,degChar,degChar,degChar,msg);
    else
        message = sprintf('CALIBRATION %s: validation not available',str);
    end
end
