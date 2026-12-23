function driveReward(provider,previous,on)
if isempty(provider), return; end
if previous~=on
    if on
        provider.start();
    else
        provider.stop();
    end
end
provider.tick();
end
