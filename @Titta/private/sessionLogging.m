function sessionLogging(buffer,sdk,acquire)
% Each MEX has one SDK logger. Only the last session may drain it.
persistent users
if isempty(users), users = [0 0]; end
if acquire
    if users(sdk)==0, buffer.startLogging(); end
    users(sdk) = users(sdk)+1;
else
    users(sdk) = users(sdk)-1;
    if users(sdk)==0
        buffer.stopLogging();
        buffer.getLog(true);
    end
end
end
