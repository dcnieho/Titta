function qAllowAcceptKey = drawFixationPointDefault(obj,wpnt,~,~,pos,~,~,isParticipantScreen,isAdvancedCal)
    if ~isnan(pos)
        if isAdvancedCal
            % only ever called for participant screen
            obj.drawFixPoints(wpnt,pos,obj.settings.         advcal.fixBackSize,obj.settings.         advcal.fixFrontSize,obj.settings.         advcal.fixBackColor,obj.settings.         advcal.fixFrontColor);
        elseif isParticipantScreen
            obj.drawFixPoints(wpnt,pos,obj.settings.            cal.fixBackSize,obj.settings.            cal.fixFrontSize,obj.settings.            cal.fixBackColor,obj.settings.            cal.fixFrontColor);
        else
            obj.drawFixPoints(wpnt,pos,obj.settings.UI.operator.cal.fixBackSize,obj.settings.UI.operator.cal.fixFrontSize,obj.settings.UI.operator.cal.fixBackColor,obj.settings.UI.operator.cal.fixFrontColor);
        end
        qAllowAcceptKey = true;
    end
end
