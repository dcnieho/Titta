function participants = listParticipants(this)
    this.clientProject.send(struct('operation','ListParticipants'));
    resp = waitForResponse(this.clientProject,'ListParticipants');
    participants = resp.participant_list;
    if isempty(participants)
        participants = struct('participant_name',{},'participant_id',{});
    end
end
