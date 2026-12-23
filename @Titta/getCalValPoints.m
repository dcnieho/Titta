function points = getCalValPoints(stage,count,marginX,marginY)
    % Normalized [x y] targets for calibration or validation.
    % One margin applies to both axes. Supply separate
    % arguments for different margins. Zero places targets on the edge.
    if strcmp(stage,'calibration')
        defaultCount = 5;
        defaultMargin = .1;
    elseif strcmp(stage,'validation')
        defaultCount = 4;
        defaultMargin = .2;
    else
        error('Titta:PointStage','Specify ''calibration'' or ''validation''.')
    end
    if nargin<2 || isempty(count), count = defaultCount; end
    if nargin<3 || isempty(marginX), marginX = defaultMargin; end
    if nargin<4 || isempty(marginY), marginY = marginX; end
    validateattributes(count,{'numeric'},{'scalar','real','integer','nonnegative'})
    validateattributes(marginX,{'numeric'},{'real','scalar','>=',0,'<',.5})
    validateattributes(marginY,{'numeric'},{'real','scalar','>=',0,'<',.5})
    x = double(marginX);
    y = double(marginY);
    % Preserve the original point IDs for the default layouts.
    switch count
        case 0
            points = zeros(0,2);
        case 1
            points = [.5 .5];
        case 3
            points = [x y; .5 .5; 1-x 1-y];
        case 4
            points = [.5 y; x .5; 1-x .5; .5 1-y];
        case 5
            points = [x y; x 1-y; .5 .5; 1-x y; 1-x 1-y];
        case {9,13}
            [yy,xx] = meshgrid([y .5 1-y],[x .5 1-x]);
            points = [xx(:) yy(:)];
            if count==13
                inner = (points([1 3 7 9],:)+.5)/2;
                points = sortrows([points;inner],[2 1]);
            end
        otherwise
            error('Titta:PointCount','Supported point counts are 0, 1, 3, 4, 5, 9 and 13.')
    end
end
