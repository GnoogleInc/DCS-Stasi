-- Native DCS mission unit labels; display unit type only.
-- Range in metres; retain modest visibility and normal coalition colours.
AirOn=true
GroundOn=true
NavyOn=true
WeaponOn=false
labels_format_version=1
font_properties={"DejaVuLGCSans.ttf",12,1,-1,1}
local function name()
    return {"%N","CenterBottom",1,0.8,0,3}
end
AirFormat={[10000]=name()}
GroundFormat={[5000]=name()}
NavyFormat={[10000]=name()}
WeaponFormat={}
PointFormat={}
ColorAliesSide={255,90,90}
ColorEnemiesSide={90,160,255}
ColorUnknown={230,230,230}
ColorNeutralSide={200,200,200}
ShadowColorAliesSide={0,0,0,200}
ShadowColorEnemiesSide={0,0,0,200}
ShadowColorNeutralSide={0,0,0,200}
ShadowColorUnknown={0,0,0,200}
BlurColorAliesSide={0,0,0,100}
BlurColorEnemiesSide={0,0,0,100}
BlurColorNeutralSide={0,0,0,100}
BlurColorUnknown={0,0,0,100}
