function rewarding = provideRewardHelper(rewardProvider,currentlyInArea,forceRewardButton)
rewarding = false;
if isempty(rewardProvider), return; end
if ~isempty(forceRewardButton)
    [~,~,keys] = KbCheck();
    rewarding = any(KbMapKey(forceRewardButton,keys));
end
rewarding = currentlyInArea || rewarding;
if rewarding
    rewardProvider.start();
else
    rewardProvider.stop();
end
rewardProvider.tick();