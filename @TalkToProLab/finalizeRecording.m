function finalizeRecording(this)
    % Tobii Pro Lab requires there to be no gaps in the timeline
    % resolve gaps first based on record of timeStamps sent to
    % Tobii Pro Lab
    fillerName  = '!!emptyIntervalFiller!!';
    ts = this.stimTimeStamps.';
    iGap = stimulusGaps(ts(:,3:4));
    if ~isempty(iGap)
        mediaID = this.findMedia(fillerName);
        % see if we already have our fake filler media in this
        % Lab project.
        if isempty(mediaID)
            % nope, upload one
            mediaID = this.uploadMedia(zeros(10,10,'uint8'),fillerName);
        end
        % now plug the gaps
        % Submit the original local boundaries. Both have already been
        % acknowledged, so their exact Pro Lab timestamps will be reused.
        request = struct('operation','SendStimulusEvent','recording_id',this.recordingID,'media_id',mediaID);
        for g=iGap.'
            this.submit(request,[ts(g,2) ts(g+1,1)]);
        end
    end

    % now send finalize
    this.clientEP.send(struct('operation','FinalizeRecording','recording_id',this.recordingID));
    waitForResponse(this.clientEP,'FinalizeRecording');
    this.recordingID = '';
    this.resetEvents();
end
