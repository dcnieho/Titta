function finalizeRecording(this)
    % Tobii Pro Lab requires there to be no gaps in the timeline
    % resolve gaps first based on record of timeStamps sent to
    % Tobii Pro Lab
    fillerName  = '!!emptyIntervalFiller!!';
    [ts,iGap] = this.flushPending(true);
    if ~isempty(iGap)
        mediaID = this.findMedia(fillerName);
        % see if we already have our fake filler media in this
        % Lab project.
        if isempty(mediaID)
            % nope, upload one
            mediaID = this.uploadMedia(zeros(10,10,'uint8'),fillerName);
        end
        % now plug the gaps
        for g=1:length(iGap)
            st = ts(iGap(g)  ,2);   % start time of gap filler is end time of previous
            et = ts(iGap(g)+1,1);   % end time of gap filler is start time of next
            this.sendStimulusEvent(mediaID,[],st,et,[],false);
        end
    end

    % now send finalize
    this.clientEP.send(struct('operation','FinalizeRecording','recording_id',this.recordingID));
    waitForResponse(this.clientEP,'FinalizeRecording');
    this.recordingID = '';
    this.resetEvents();
end
