function axes = validationPlotLimits(data,screenRes)
% Limits and ticks for the plots of the data from prepareValidationPlotData.
% axes.all.(v) and axes.off.(v), for time 't' and each of the variables in
% data.vars, have fields lim, ticks (values) and tickFmt (for sprintf). lim is
% [high low] if the axis runs downward.

% positions on the screen: use screen dimensions instead of range of the data
lim.all.x = [0 screenRes(1)];
lim.all.y = [0 screenRes(2)];
% offsets: same limits for x and y, make sure 0 is included
lim.off.x = safeLimits([includeZero(finiteRange(data.off.x)) includeZero(finiteRange(data.off.y))],[-1 1]);
lim.off.y = lim.off.x;
% others: range of the data
for v={'all','off'}
    for f=['t' data.vars(3:end)]    % x and y come first
        lim.(v{1}).(f) = safeLimits(finiteRange(data.(v{1}).(f)),[0 1]);
    end
    % negative is upward for y plots, flip lim to indicate
    lim.(v{1}).y = lim.(v{1}).y([2 1]);
end

for v={'all','off'}
    for f=['t' data.vars]
        [ticks,fmt] = getPlotTicks(lim.(v{1}).(f));
        axes.(v{1}).(f) = struct('lim',lim.(v{1}).(f),'ticks',ticks,'tickFmt',fmt);
    end
end
end

function range = finiteRange(values)
% [] if there are no finite values
values  = values(isfinite(values));
range   = [];
if ~isempty(values)
    range = [min(values) max(values)];
end
end

function range = includeZero(range)
% with a little extra space so that the line at 0 is not at the edge of the
% plot and will fit
if isempty(range), return; end
if all(range>0)
    range(1) = -0.03*range(2);
elseif all(range<0)
    range(2) = -0.03*range(1);
end
end

function lim = safeLimits(values,fallback)
% limits that span a finite range larger than 0, for any data
if isempty(values)
    lim = fallback;
    return
end
lim = [min(values) max(values)];
if diff(lim)<=1e-9*max(abs(lim))    % also true for [0 0]
    pad = .05*max(abs(lim));
    if pad==0, pad = 1; end
    lim = lim+[-pad pad];
end
end

function [ticks,fmt] = getPlotTicks(lim)
% This function and below helpers are ported and simplified from
% matplotlib.ticker's MaxNLocator with AutoLocator's default parameters
nbins       = 9;
steps       = [1, 2, 2.5, 5, 10];
threshold   = 100;

% swap input so its increasing, if needed
if lim(2)<lim(1)
    lim = lim([2 1]);
end

range = abs(lim(2) - lim(1));  % > 0 as nonsingular is called before.
meanv = mean(lim);
if (abs(meanv) / range) < threshold
    offset = 0;
else
    offset = (10 ^ floor(log10(abs(meanv)))) * sign(meanv);
end
scale   = 10 ^ floor(log10(range / nbins));

vmin     = lim(1) - offset;
vmax     = lim(2) - offset;
raw_step = (vmax - vmin) / nbins;
steps    = [steps(1:end-1)/10 steps 10*steps(2)] * scale;   % _extended_steps in python code

istep    = find(steps >= raw_step,1);

% This is an upper limit; move to smaller steps if necessary.
for istep=istep:-1:1
    step = steps(istep);
    best_vmin = floor(vmin / step) * step;

    % Find tick locations spanning the vmin-vmax range, taking into
    % account degradation of precision when there is a large offset.
    % The edge ticks beyond vmin and/or vmax are needed for the
    % "round_numbers" autolimit mode.
    low   = edge_le(step, offset, vmin - best_vmin);
    high  = edge_ge(step, offset, vmax - best_vmin);
    ticks = (low:high) * step + best_vmin;
    % Count only the ticks that will be displayed.
    nticks = sum((ticks <= vmax) & (ticks >= vmin));
    if nticks >= 2
        break
    end
end
ticks = ticks + offset;

% added by DN: trim the ticks that are outside the plot range, not needed
% for us
ticks(ticks<lim(1) | ticks>lim(2)) = [];

% Tick steps are powers of ten times 1, 2, 2.5 or 5. Start with
% enough decimals for the magnitude, then account for the half step.
decimals = max(0,-floor(log10(step)));
scaled = step*10^decimals;
if abs(scaled-round(scaled))>1e-6
    decimals = decimals+1;
end
fmt = sprintf('%%.%df',decimals);
end

function v = edge_le(step, offset, x)
% Return the largest n: n*step <= x.
d = floor(x/step);
m = mod(x,step);
if closeto(step, offset, m / step, 1)
    v = d + 1;
else
    v = d;
end
end

function v = edge_ge(step, offset, x)
% Return the smallest n: n*step >= x.
d = floor(x/step);
m = mod(x,step);
if closeto(step, offset, m / step, 0)
    v = d;
else
    v = d + 1;
end
end

function close = closeto(step, offset, ms, edge)
% Allow more slop when the offset is large compared to the step.
if offset > 0
    digits = log10(offset / step);
    tol    = max(1e-10, 10 ^ (digits - 12));
    tol    = min(0.4999, tol);
else
    tol    = 1e-10;
end
close = abs(ms - edge) < tol;
end
