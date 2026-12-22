function result = practiceResponse(x,t,expected,threshold,holdMs,hz)
% Score direction for practice only. This is not a saccade detector.
% A correction after a sustained wrong-way response does not reverse it.
result = 'Insufficient data';
side = 0;
for k=1:numel(x)
    if ~isfinite(x(k)) || abs(x(k))<threshold
        side = 0;
        continue
    end
    if sign(x(k))~=side || k==1 || t(k)<=t(k-1) || double(t(k)-t(k-1))>1.5e6/hz
        side = sign(x(k));
        first = k;
    end
    if double(t(k)-t(first))/1000+1000/hz>=holdMs
        if side==expected, result = 'Correct'; else, result = 'Incorrect'; end
        return
    end
end
end
