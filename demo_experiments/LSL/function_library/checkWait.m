function checkWait(start,timeout,what)
if checkKeyDown('ESCAPE')
    error('Titta:Cancelled','Cancelled while waiting for %s.',what)
end
if GetSecs()-start>=timeout
    error('Titta:Timeout','Timed out after %g seconds waiting for %s.',timeout,what)
end
end
