classdef Menu < handle
    % Menu of which one item can be chosen with the mouse or the keyboard,
    % shown in the center of the operator's screen.
    %
    % click() and key() tell the caller what happened:
    %   'none'      menu is not open, input is not for the menu
    %   'chosen'    an item was chosen, the second output tells which. The menu
    %               stays open: caller closes it when the choice is accepted
    %   'closed'    the menu was closed. When this was by a click outside the
    %               menu, the click should also be handled by whatever is there.
    %               The button that opens the menu should then not reopen it
    %   'handled'   input was for the menu, nothing more to do
    properties
        active      = nan;          % item that is the current state, highlighted. nan if none
        closeKeys   = {};           % key(s) that close the menu, besides escape
        lastItemKey = '';           % if set, last item is chosen with this character instead of its number
    end

    properties (SetAccess=private)
        isOpen      = false;
        selected    = nan;          % item with the arrow
        rects       = zeros(4,0);   % one column per item
        backRect    = zeros(4,1);
    end

    properties (Constant, Hidden=true)
        margin      = 10;           % around the items
        pad         = 3;            % between items
        itemHeight  = 45;
        arrowWidth  = 30;           % width of the area on the left of an item in which the arrow is shown
    end

    properties (Access=private, Hidden=true)
        wpnt;
        center;
        width;
        funs;
        textColor;
        clr;
        textCache   = {};
        arrowCache;
    end

    methods
        function this = Menu(setup,width,center,wpnt,funs)
            % setup: settings of the menu, e.g. settings.UI.val.menu
            % funs : textCacheGetter, textCacheDrawer, colorGetter
            this.width          = width;
            this.center         = center;
            this.wpnt           = wpnt;
            this.funs           = funs;
            this.textColor      = setup.text.color;
            this.clr.background = funs.colorGetter(setup.bgColor);
            this.clr.item       = funs.colorGetter(setup.itemColor);
            this.clr.active     = funs.colorGetter(setup.itemColorActive);
            this.clr.disabled   = funs.colorGetter([127 127 127 160]);
        end

        function setItems(this,strings,active)
            % NB: text is prepared using the font that is active for the window
            n               = numel(strings);
            height          = n*(this.itemHeight+this.pad)-this.pad;
            left            = this.center(1)-this.width/2;
            top             = this.center(2)-height/2+(0:n-1)*(this.itemHeight+this.pad);
            this.rects      = [repmat(left,1,n); top; repmat(left+this.width,1,n); top+this.itemHeight];
            this.backRect   = [left-this.margin; this.center(2)-height/2-this.margin; left+this.width+this.margin; this.center(2)+height/2+this.margin];
            this.textCache  = cell(1,n);
            for c=1:n
                this.textCache{c} = this.funs.textCacheGetter(this.wpnt,strings{c},this.rects(:,c).','baseColor',this.textColor);
            end
            this.arrowCache = this.funs.textCacheGetter(this.wpnt,' <color=ff0000>-><color>',[0 0 this.arrowWidth this.itemHeight]);
            this.active     = active;
            this.resetSelected();
        end

        function open(this)
            this.isOpen = true;
            this.resetSelected();
        end

        function close(this)
            this.isOpen = false;
        end

        function [what,item] = click(this,pos)
            item = nan;
            if ~this.isOpen
                what = 'none';
            elseif any(Titta.ui.inRect(pos,this.rects))
                what = 'chosen';
                item = find(Titta.ui.inRect(pos,this.rects),1);
            elseif Titta.ui.inRect(pos,this.backRect)
                what = 'handled';
            else
                what = 'closed';
                this.close();
            end
        end

        function [what,item] = key(this,keys)
            % keys: name(s) of pressed keys, as returned by KbName
            item = nan;
            if ~this.isOpen
                what = 'none';
                return
            end
            what    = 'handled';    % an open menu gets all keys
            if ~iscell(keys), keys = {keys}; end
            nItem   = size(this.rects,2);
            % for instance, key 1 is '1!'
            digit   = regexp(keys,'^(?:kp_)?([1-9])','tokens','once','ignorecase');
            digit   = [digit{:}];
            if any(strcmpi(keys,'escape')) || any(ismember(lower(keys),lower(this.closeKeys)))
                this.close();
                what = 'closed';
            elseif ~isempty(digit)
                number = str2double(digit{1});
                if number<=nItem-~isempty(this.lastItemKey)
                    what = 'chosen';
                    item = number;
                end
            elseif ~isempty(this.lastItemKey) && any(cellfun(@(k) any(k==this.lastItemKey),keys))
                what = 'chosen';
                item = nItem;
            elseif any(ismember(lower(keys),{'kp_enter','return','enter'}))     % possible return key names (also include numpad's enter)
                what = 'chosen';
                item = this.selected;
            elseif any(strncmpi(keys,'up',2))
                % arrow keys: test so round-about because KbName could return
                % both 'up' and 'UpArrow', depending on platform and mode
                this.selected = max(this.selected-1,1);
            elseif any(strncmpi(keys,'down',4))
                this.selected = min(this.selected+1,nItem);
            end
        end

        function draw(this,qEnabled)
            % if qEnabled is false, items are greyed out
            if ~this.isOpen
                return;
            end
            Screen('FillRect',this.wpnt,this.clr.background,this.backRect);
            qActive = (1:size(this.rects,2))==this.active;
            if any(~qActive)
                Screen('FillRect',this.wpnt,this.clr.item  ,this.rects(:,~qActive));
            end
            if any(qActive)
                Screen('FillRect',this.wpnt,this.clr.active,this.rects(:, qActive));
            end
            for c=1:numel(this.textCache)
                this.funs.textCacheDrawer(this.textCache{c});
            end
            if nargin>1 && ~qEnabled
                Screen('FillRect',this.wpnt,this.clr.disabled,this.rects);
            end
            arrowRect = this.rects(:,this.selected).';
            arrowRect(3) = arrowRect(1)+this.arrowWidth;
            this.funs.textCacheDrawer(this.arrowCache,arrowRect);
        end
    end

    methods (Access=private, Hidden=true)
        function resetSelected(this)
            this.selected = this.active;
            if isnan(this.active)
                this.selected = size(this.rects,2);
            end
        end
    end
end
