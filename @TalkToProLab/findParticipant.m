function [participantID,info] = findParticipant(this,name)
    % Look up a participant without changing the recording participant.
    participants = this.listParticipants();
    info = participants(strcmp({participants.participant_name},name));
    participantID = '';
    if ~isempty(info), participantID = info(1).participant_id; end
end
