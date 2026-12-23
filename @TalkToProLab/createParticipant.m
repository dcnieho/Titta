function participantID = createParticipant(this,name,allowExisting)
    if nargin<3 || isempty(allowExisting)
        allowExisting = false;
    end
    participantID = this.findParticipant(name);
    assert(isempty(participantID)||allowExisting,'TalkToProLab: createParticipant: Participant with name ''%s'' already exists',name)
    if isempty(participantID)
        % make new
        this.clientProject.send(struct('operation','AddParticipant','participant_name',name));
        resp            = waitForResponse(this.clientProject,'AddParticipant');
        participantID   = resp.participant_id;
    end
    this.participantID  = participantID;
end
