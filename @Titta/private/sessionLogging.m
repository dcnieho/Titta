function sessionLogging(buffer,sdk,acquire)
% Each MEX has one SDK logger. Only the last session may drain it.
persistent users owned
if isempty(users)
    users = [0 0];
    owned = [false false];
end
if acquire
    if users(sdk)==0
        owned(sdk) = ~buffer.isLogging();
        if owned(sdk)
            assert(buffer.startLogging(),'Could not start SDK logging.')
        end
    end
    users(sdk) = users(sdk)+1;
else
    users(sdk) = users(sdk)-1;
    if users(sdk)==0 && owned(sdk)
        buffer.stopLogging();
        buffer.getLog(true);
        owned(sdk) = false;
    end
end
end
