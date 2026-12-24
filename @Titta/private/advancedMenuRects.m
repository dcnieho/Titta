function [backRect,rects] = advancedMenuRects(nElem,width,menu,center)
% Position a menu with nElem items in the center of the operator screen.
totHeight   = nElem*(menu.elemHeight+menu.pad)-menu.pad;
% menu background
backRect    = [-.5*width+center(1)-menu.margin -.5*totHeight+center(2)-menu.margin .5*width+center(1)+menu.margin .5*totHeight+center(2)+menu.margin];
% rect for each item
rects       = repmat([-.5*width+center(1) -menu.elemHeight/2+center(2) .5*width+center(1) menu.elemHeight/2+center(2)],nElem,1);
rects       = rects+bsxfun(@times,(menu.elemHeight*((0:nElem-1)+.5)+(0:nElem-1)*menu.pad-totHeight/2).',[0 1 0 1]);
end
