function msgs = getMessages(obj)
    % Returns all the stored timestamped messages
    %
    %    MSGS = Titta.getMessages() returns all the timestamped
    %    messages stored during the current session in a Nx2 cell
    %    array containing N timestamps (microseconds, first column)
    %    and the associated N messages (second column).
    %
    %    See also TITTA.SENDMESSAGE

    msgs = obj.msgs.data;
end
