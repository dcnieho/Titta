function [resp,arrivalTime] = waitForResponse(connection, operation, pauseDur)
if nargin<3 || isempty(pauseDur)
    pauseDur = 0.001;
end
% wait for response
started = tic;
while true
    [resp,arrivalTime] = connection.popResponse();
    if ~isempty(resp), break; end
    if ~isempty(connection.failure) || ~connection.Status
        error('TalkToProLab:Disconnected','Connection lost during %s. %s',operation,connection.failure)
    end
    if toc(started)>=connection.responseTimeout
        connection.close();
        error('TalkToProLab:Timeout','Timed out waiting for %s. Check Pro Lab before retrying.',operation)
    end
    % Give MATLAB time to dispatch the WebSocket callbacks that queue the responses.
    pause(pauseDur);
end
if ~isfield(resp,'operation') || ~strcmp(resp.operation,operation) || ~isfield(resp,'status_code')
    connection.close();
    error('TalkToProLab:Response','Expected %s. Received %s',operation,jsonencode(resp))
end

if resp.status_code
    reason = '';
    if isfield(resp,'reason')
        reason = sprintf(': %s',resp.reason);
    end
    error('TalkToProLab: Command ''%s'' returned an error: %d (%s)%s',operation,resp.status_code,statusToText(resp.status_code),reason);
end
end

function str = statusToText(status)
switch status
    case 0
        str = 'Operation successful';
    case 100
        str = 'Bad request';
    case 101
        str = 'Invalid parameter';
    case 102
        str = 'Operation was unsuccessful';
    case 103
        str = 'Operation cannot be executed in current state';
    case 104
        str = 'Access to the service is forbidden';
    case 105
        str = 'Authorization during connection to a service has not been provided';
    case 201
        str = 'Recording finalization failed';
    otherwise
        str = '!!unknown status code';
end
end
