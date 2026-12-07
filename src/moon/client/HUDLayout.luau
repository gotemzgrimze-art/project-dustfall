local Layout={}

-- Reserve room for either the wide row or the taller stacked layout.
function Layout.fitScale(width,height,wanted)
	local scale=math.min(wanted,width/280,height/310)
	scale=math.min(scale,math.max(width/600,height/450))
	return scale
end

-- Pixel geometry is relative to a CoreUISafeInsets root, never raw screen size.
function Layout.calculate(width,height,touch,scale)
	scale=scale or 1
	width,height=width/scale,height/scale
	local margin=if width<600 then 12 else 20
	local wide=width>=760 or (width>=600 and height<440)
	local collapsed=width<600 or height<520
	local coinsWidth=if width<600 then 120 else 160
	local locationWidth=math.min(248,width-coinsWidth-margin*3)
	local progressWidth=if wide then math.min(280,width-locationWidth-coinsWidth-margin*4) else math.min(360,width-margin*2)
	local progressY=if wide then margin else margin+126
	local progressX=if wide then math.clamp((width-progressWidth)/2,margin*2+locationWidth,width-coinsWidth-margin*2-progressWidth) else (width-progressWidth)/2
	local navY=if wide then margin+(if height<440 then 126 else 142) else progressY+84
	local storageWidth=math.min(244,width-margin*2)
	local storageX=width-margin-storageWidth
	local storageY=height-margin-84
	local sellY=if touch then math.max(height-232,if width<600 then navY+58 else margin+122) else storageY-58
	local popupHeight=math.max(48,math.min(282,height-navY-64))
	if margin+150>storageX then popupHeight=math.max(48,math.min(popupHeight,storageY-navY-52-margin)) end
	return {
		location={margin,margin,locationWidth,116},
		coins={width-margin-coinsWidth,margin,coinsWidth,74},
		progress={progressX,progressY,progressWidth,74},
		nav={margin,navY,124,if collapsed then 46 else 282},
		shop={margin+132,navY,48,48},
		map={margin+188,navY,48,48},
		score={width-margin-coinsWidth,margin+80,coinsWidth,34},
		radar=if not touch and width>=900 and height>=650 then {margin,height-margin-150,150,150} else nil,
		navPopup={margin,navY+52,150,popupHeight},
		storage={storageX,storageY,storageWidth,84},
		sell={storageX,sellY,storageWidth,48},
		menu={math.max(margin,(width-math.min(540,width-margin*2))/2),margin,math.min(540,width-margin*2),math.max(180,math.min(430,height-margin*2))},
		collapsed=collapsed,
	}
end

return Layout
