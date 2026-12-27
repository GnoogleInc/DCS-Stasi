-- Pure session fleet. Adapted from legacy fleet.lua's serial records.
local Fleet={}
local opening={["A-10A"]=4,["AH-64D_BLK_II"]=2,["C-130J-30"]=1,["MiG-21Bis"]=4,["Su-25T"]=4}
local function add(s,kind)
    s.next=s.next+1
    local r={id=string.format("AS-%03d",s.next),kind=kind,state="available"}
    s.records[#s.records+1]=r;s.types[kind]=true
    return r
end
function Fleet.new()
    local s={records={},types={},receipts={},next=0}
    local kinds={}
    for k in pairs(opening) do kinds[#kinds+1]=k end
    table.sort(kinds)
    for _,k in ipairs(kinds) do for i=1,opening[k] do add(s,k) end end
    return s
end
function Fleet.credit(s,receipt,kind)
    if type(receipt)~="string" or #receipt==0 or #receipt>128 or type(kind)~="string" or
        #kind==0 or #kind>80 or not kind:match("^[%w _/%-%.]+$") then return nil,"invalid" end
    local prior=s.receipts[receipt]
    if prior then
        if prior.kind~=kind then return nil,"conflict" end
        return prior,"replay"
    end
    local r=add(s,kind);s.receipts[receipt]=r
    return r,"accepted"
end
function Fleet.claim(s,kind,key)
    for _,r in ipairs(s.records) do
        if r.key==key and r.state=="occupied" then
            if r.kind~=kind then return nil,"identity conflict" end
            return r,"existing"
        end
    end
    for _,r in ipairs(s.records) do
        if r.kind==kind and r.state=="available" then
            r.state="occupied";r.homeStand=nil;r.key=key;r.missing=0;return r,"claimed"
        end
    end
    return nil,"no stock"
end
function Fleet.release(r,key)
    if r.state~="occupied" or r.key~=key then return false end
    r.state="available";r.key=nil;r.missing=nil
    return true
end
function Fleet.loss(r)
    if r.state=="lost" then return false end
    r.state="lost";r.key=nil;r.missing=nil
    return true
end
function Fleet.counts(s)
    local stock={};for k in pairs(s.types) do stock[k]=0 end
    local summary={available=0,occupied=0,held=0,lost=0,parked=0,removed=0}
    for _,r in ipairs(s.records) do
        summary[r.state]=summary[r.state]+1
        if r.state=="available" then
            stock[r.kind]=stock[r.kind]+1
            if r.display and r.display.phase=="visible" then summary.parked=summary.parked+1 end
        end
    end
    return stock,summary
end

-- Capacity-aware selection from legacy fleet.lua layout/park.
local Parking={}
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
local function point(p)return type(p)=="table" and finite(p.x) and finite(p.z) end
local function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function Parking.separated(a,b)
    return point(a) and point(b) and finite(a.rad) and finite(b.rad) and a.rad>0 and b.rad>0
        and distance(a,b)>=(a.rad+b.rad+4)^2
end
function Parking.fits(s,mode)
    return s.kind==104 or (mode=="plane" and s.kind==72) or (mode=="helicopter" and s.kind==40)
end
function Parking.choose(rows,blocks,mode,rad,clear,excluded,preferred)
    local candidates={}
    if not finite(rad) or rad<=0 then return nil end
    for _,s in ipairs(rows) do
        if point(s) and finite(s.id) and s.free and Parking.fits(s,mode) and not (excluded and excluded[s.id]) then
            local p={x=s.x,z=s.z,rad=rad}
            local ok=true
            for _,b in ipairs(blocks) do if not Parking.separated(p,b) then ok=false;break end end
            if ok then
                local cost=0
                for _,other in ipairs(rows) do
                    if other.id~=s.id and point(other) and other.free and distance(s,other)<(rad+14.6)^2 then
                        local usable=true
                        for _,b in ipairs(blocks) do
                            if not Parking.separated({x=other.x,z=other.z,rad=10.6},b) then usable=false;break end
                        end
                        if usable then cost=cost+1 end
                    end
                end
                candidates[#candidates+1]={s=s,cost=cost}
            end
        end
    end
    table.sort(candidates,function(a,b)
        if preferred and (a.s.id==preferred)~=(b.s.id==preferred) then return a.s.id==preferred end
        if a.cost~=b.cost then return a.cost<b.cost end
        -- Prefer dedicated terminals over the scarce universal stands.
        if a.s.kind~=b.s.kind then return a.s.kind<b.s.kind end
        return a.s.id<b.s.id
    end)
    for _,c in ipairs(candidates) do if clear(c.s,rad)==true then return c.s end end
end
function Parking.reserve(rows,blocks,clear)
    local keep={}
    for _,b in ipairs(blocks) do keep[#keep+1]=b end
    local function take(mode,rad)
        local s=Parking.choose(rows,keep,mode,rad,clear)
        if s then keep[#keep+1]={x=s.x,z=s.z,rad=rad} end
        return s
    end
    local large=take("large",28)
    local plane
    if not large or #rows>=6 then plane=take("plane",12) end
    return keep,{large=large,plane=plane}
end

-- Rayak fleet integration: native dynamic slots + legacy uncontrolled ramp groups.
-- All native mutations happen in the regular poll, never in a world event callback.
local fleet=Fleet.new()
local BLUE=coalition.side.BLUE
local campaignOffset=0
local ready=false
local terminal=false
local terminalTime=nil
local nextIncome=600
local started=timer.getTime()
local lastReport=-100
local active={}
local losses={}
local rampDisabled=false
local sequence=0
local pauseSyncUntil=0
local nextRamp=started+5
local warned={}
local retryAt={}
local lastRampReport=""
local function log(s) env.info("[STASI-06a104] "..s) end
local function warn(s)
    if not warned[s] then warned[s]=true;env.warning("[STASI-06a104] "..s) end
end
-- Generated from sites06.json; legacy Crossfire circle/quad rendering.
local territoryMap={sites={
{id=120,name="KHALKHALAH",kind="airbase",owner="red",x=-216914.45843713,z=54856.6472954,radius=3000,vertices={{x=-219930.93082918,y=0,z=53831.317217743},{x=-218405.10981652,y=0,z=58354.673127616},{x=-214271.32522903,y=0,z=55811.638106515},{x=-215050.46787379,y=0,z=51428.960729725}}},
{id=121,name="JABAB",kind="oil",owner="neutral",x=-214055.57094,z=26041.892413505,radius=1000,vertices={}},
{id=122,name="ALPHA",kind="factory",owner="neutral",x=-197330.62563007,z=8334.5935050835,radius=1000,vertices={}},
{id=123,name="BURAQ",kind="sam",owner="neutral",x=-204025.20471819,z=49900.114738666,radius=1000,vertices={}},
{id=124,name="CHARLIE",kind="outpost",owner="neutral",x=-205776.95948358,z=56404.562075934,radius=600,vertices={}},
{id=125,name="DELTA",kind="outpost",owner="neutral",x=-189504.91461753,z=62801.279224517,radius=1000,vertices={}},
{id=126,name="SOUTHPOINT",kind="outpost",owner="neutral",x=-224688.07570716,z=48976.440157881,radius=1000,vertices={}},
{id=127,name="MARJ-RUHAYYIL",kind="airbase",owner="red",x=-194068.83232379,z=46182.453983049,radius=3000,vertices={{x=-196415.49597458,y=0,z=45058.813241357},{x=-194308.830952,y=0,z=48892.453660358},{x=-191817.82988207,y=0,z=47311.982608519},{x=-193733.17248653,y=0,z=43466.566421963}}},
{id=128,name="BRAVO",kind="outpost",owner="neutral",x=-200848.97388062,z=37377.182940625,radius=1000,vertices={}},
{id=129,name="AL-DUMAYR",kind="airbase",owner="red",x=-158305.54828401,z=74037.214325438,radius=3000,vertices={{x=-160652.2119348,y=0,z=72913.573583746},{x=-158545.54691221,y=0,z=76747.214002747},{x=-156054.54584229,y=0,z=75166.742950908},{x=-157969.88844674,y=0,z=71321.326764352}}},
{id=130,name="SAYQAL",kind="airbase",owner="red",x=-151420.42999175,z=117454.343445,radius=3000,vertices={{x=-153649.54020329,y=0,z=116012.53598902},{x=-152103.39141826,y=0,z=120537.15543968},{x=-148982.6371221,y=0,z=118753.86727045},{x=-150946.15122333,y=0,z=114513.81508084}}},
{id=131,name="RAYAK",kind="airbase",owner="blue",x=-130183.76114275,z=4225.8159983118,radius=3000,vertices={{x=-131817.21663138,y=0,z=3452.0739247482},{x=-129478.79614239,y=0,z=6093.1135358455},{x=-128625.96043464,y=0,z=4806.9822668997},{x=-130813.07136258,y=0,z=2551.094265754}}},
{id=132,name="MEZZEH",kind="airbase",owner="red",x=-172194.35301458,z=24832.038735731,radius=3000,vertices={{x=-173655.49337929,y=0,z=23411.094804713},{x=-172079.79317856,y=0,z=27173.480998301},{x=-170664.8787126,y=0,z=26232.884449904},{x=-172377.24678788,y=0,z=22510.694690008}}},
{id=252,name="ECHO",kind="outpost",owner="neutral",x=-187793.55105269,z=22326.877485836,radius=1000,vertices={}},
{id=253,name="FOXTROT",kind="outpost",owner="neutral",x=-177507.05386509,z=39118.256764451,radius=1000,vertices={}},
{id=373,name="GOLF",kind="outpost",owner="neutral",x=-198898.23603834,z=17074.223270178,radius=1000,vertices={}},
{id=493,name="RESORT",kind="outpost",owner="neutral",x=-164404.51659862,z=45755.599404641,radius=1000,vertices={}},
{id=494,name="HOTEL",kind="outpost",owner="neutral",x=-163258.38423893,z=59050.002145097,radius=1000,vertices={}},
{id=495,name="INDIA",kind="outpost",owner="neutral",x=-167033.36001746,z=69891.76619623,radius=1000,vertices={}},
{id=615,name="SAND",kind="outpost",owner="neutral",x=-224413.09039253,z=36867.348199083,radius=1000,vertices={}},
{id=616,name="EASTPOINT",kind="outpost",owner="red",x=-215989.31574816,z=70201.632550222,radius=1000,vertices={}},
{id=736,name="SHAYRAT",kind="airbase",owner="red",x=-60967.153997345,z=91219.065948575,radius=3000,vertices={{x=-62883.318720169,y=0,z=92805.472091192},{x=-60976.066391405,y=0,z=94151.243594199},{x=-58810.35463491,y=0,z=89677.221776256},{x=-61198.876242896,y=0,z=88242.326332653}}},
{id=737,name="AN NASIRIYAH",kind="airbase",owner="red",x=-124263.35196753,z=85622.868739403,radius=3000,vertices={{x=-126256.09826217,y=0,z=84661.440699138},{x=-123127.88149276,y=0,z=87866.791580664},{x=-122330.36874159,y=0,z=86441.672746701},{x=-125339.0593736,y=0,z=83521.569931109}}},
{id=738,name="JULIETT",kind="outpost",owner="neutral",x=-89385.657755866,z=122637.71398387,radius=1000,vertices={}},
{id=739,name="GREEN",kind="outpost",owner="neutral",x=-106084.3615121,z=75133.726398947,radius=1000,vertices={}},
{id=740,name="KILO",kind="outpost",owner="neutral",x=-121341.56655245,z=61759.541496414,radius=1000,vertices={}},
{id=741,name="LIMA",kind="outpost",owner="neutral",x=-115772.18871136,z=40330.828320312,radius=1000,vertices={}},
{id=742,name="MIKE",kind="outpost",owner="red",x=-68806.056766703,z=79175.077521773,radius=1000,vertices={}},
{id=743,name="NOVEMBER",kind="outpost",owner="neutral",x=-57959.404275479,z=51086.289310361,radius=1000,vertices={}},
{id=744,name="OSCAR",kind="outpost",owner="neutral",x=-86707.367780114,z=40104.796003973,radius=1000,vertices={}},
{id=745,name="PAPA",kind="sam",owner="neutral",x=-108595.44073465,z=112925.17066007,radius=1000,vertices={}},
{id=746,name="STREAM",kind="outpost",owner="neutral",x=-119475.77805307,z=11827.271522542,radius=1000,vertices={}},
{id=747,name="MAQNE",kind="outpost",owner="neutral",x=-104567.49707565,z=20240.456291355,radius=1000,vertices={}},
{id=749,name="QUEBEC",kind="outpost",owner="neutral",x=-147656.04899627,z=67142.66682324,radius=1000,vertices={}},
{id=869,name="HOMS",kind="outpost",owner="neutral",x=-43165.156726986,z=68367.158958188,radius=1000,vertices={}},
{id=870,name="ROMEO",kind="outpost",owner="neutral",x=-85415.416724409,z=18732.238043231,radius=1000,vertices={}},
{id=871,name="SEASIDE",kind="outpost",owner="neutral",x=-94809.773148604,z=-26584.680562676,radius=1000,vertices={}},
{id=991,name="OUTPOST",kind="outpost",owner="neutral",x=-49781.897168922,z=92702.66348012,radius=1000,vertices={}},
{id=1111,name="STRONGHOLD",kind="outpost",owner="neutral",x=-57811.612456885,z=111422.6172971,radius=1000,vertices={}},
{id=1263,name="TIYAS",kind="airbase",owner="red",x=-58876.31095685,z=157012.63181359,radius=3000,vertices={{x=-60751.793149631,y=0,z=159744.17093158},{x=-57033.821267945,y=0,z=159984.39228485},{x=-57073.124411064,y=0,z=154044.00293907},{x=-60646.50499876,y=0,z=154277.96109886}}},
{id=1264,name="PALMYRA",kind="airbase",owner="red",x=-55504.814523135,z=219993.24915047,radius=3000,vertices={{x=-55916.540576754,y=0,z=222535.47038336},{x=-54700.82582934,y=0,z=222271.96570905},{x=-54958.341761058,y=0,z=217558.82528435},{x=-56443.549925386,y=0,z=217606.73522513}}},
{id=1265,name="THALAH",kind="airbase",owner="red",x=-258313.19706964,z=40331.953071046,radius=3000,vertices={{x=-257763.48779299,y=0,z=42661.91024708},{x=-256637.89537669,y=0,z=41840.50317249},{x=-258748.45511712,y=0,z=37965.319007933},{x=-260102.94999174,y=0,z=38860.079856682}}},
{id=1266,name="KING HUSSEIN",kind="airbase",owner="red",x=-296758.68980157,z=24998.467800856,radius=3000,vertices={{x=-298549.39695241,y=0,z=25795.892078964},{x=-297213.36153909,y=0,z=27369.755785756},{x=-294772.12405611,y=0,z=23879.275831582},{x=-295940.28067404,y=0,z=22641.169715572}}},
{id=1267,name="KING ABDULLAH II",kind="airbase",owner="red",x=-335535.91734539,z=20549.416310357,radius=3000,vertices={{x=-337336.92403445,y=0,z=20810.012006372},{x=-336102.45524501,y=0,z=22453.298381928},{x=-333977.31605445,y=0,z=20003.753442418},{x=-334726.97404767,y=0,z=18930.601410712}}},
{id=1268,name="MARKA",kind="airbase",owner="red",x=-338465.51425507,z=-1650.357560005,radius=3000,vertices={{x=-338086.45237372,y=0,z=481.29002378818},{x=-337337.53659194,y=0,z=106.83213289866},{x=-338571.40603569,y=0,z=-3932.4021655489},{x=-339866.66201893,y=0,z=-3257.150231158}}},
{id=1269,name="NEVATIM",kind="airbase",owner="red",x=-421244.44148264,z=-96246.094671732,radius=3000,vertices={{x=-422807.55525361,y=0,z=-92492.941770742},{x=-418686.38591643,y=0,z=-93989.389426319},{x=-419676.26459991,y=0,z=-99730.345329326},{x=-423807.56016062,y=0,z=-98771.702160541}}},
{id=1270,name="HATZERIM",kind="airbase",owner="red",x=-415907.2062431,z=-130530.44135703,radius=3000,vertices={{x=-418124.73972083,y=0,z=-128394.65034648},{x=-415277.05154909,y=0,z=-127534.97089841},{x=-413901.56443218,y=0,z=-132768.26953854},{x=-416325.46927031,y=0,z=-133423.87464467}}},
{id=1271,name="HATZOR",kind="airbase",owner="red",x=-358150.04619024,z=-121746.5187108,radius=3000,vertices={{x=-359887.18743589,y=0,z=-120415.49934814},{x=-357731.67773925,y=0,z=-119105.34284845},{x=-356277.6081774,y=0,z=-123113.83873942},{x=-358703.71140842,y=0,z=-124351.3939072}}},
{id=1272,name="PRINCE HASSAN",kind="airbase",owner="red",x=-319892.65881987,z=108436.55081502,radius=3000,vertices={{x=-322644.97648097,y=0,z=109915.48775415},{x=-321043.23972379,y=0,z=111319.67697795},{x=-317311.19307954,y=0,z=107027.0224687},{x=-318571.2259952,y=0,z=105484.01605928}}},
{id=1273,name="RUWAYSHID",kind="airbase",owner="red",x=-294654.40220253,z=294948.26080384,radius=3000,vertices={{x=-295433.75342228,y=0,z=296914.25525178},{x=-294225.55375413,y=0,z=296833.9602427},{x=-293750.96036784,y=0,z=293083.60633514},{x=-295207.34126586,y=0,z=292961.22138572}}},
{id=1274,name="TEL NOF",kind="airbase",owner="red",x=-349993.10703194,z=-112905.79747883,radius=3000,vertices={{x=-351353.21676237,y=0,z=-110219.98007077},{x=-348006.38848262,y=0,z=-112151.40960667},{x=-348625.62543306,y=0,z=-115173.87567429},{x=-351987.19744973,y=0,z=-114077.92456359}}},
{id=1275,name="PALMACHIM",kind="airbase",owner="red",x=-341883.04692701,z=-124160.91170033,radius=3000,vertices={{x=-343940.87896221,y=0,z=-124019.16061609},{x=-340239.69374424,y=0,z=-122475.23763945},{x=-340124.12468541,y=0,z=-124349.56460829},{x=-343227.49031619,y=0,z=-125799.6839375}}},
{id=1276,name="HERZLIYA",kind="airbase",owner="red",x=-311917.54037741,z=-109861.19115629,radius=3000,vertices={{x=-312432.4502712,y=0,z=-108999.95733599},{x=-312093.1090516,y=0,z=-108863.33944238},{x=-311287.33389903,y=0,z=-110658.0094767},{x=-311857.26828779,y=0,z=-110923.4583701}}},
{id=1277,name="RAMAT DAVID",kind="airbase",owner="red",x=-259021.47856312,z=-75472.613598069,radius=3000,vertices={{x=-260956.88892867,y=0,z=-73876.445389659},{x=-258745.749456,y=0,z=-72925.796253323},{x=-256997.37712992,y=0,z=-76826.658652846},{x=-259385.89873791,y=0,z=-78261.554096449}}},
{id=1278,name="KIRYAT SHMONA",kind="airbase",owner="red",x=-199353.23412067,z=-34572.384543825,radius=3000,vertices={{x=-200179.98361166,y=0,z=-34868.982714769},{x=-198724.21674364,y=0,z=-33751.366418458},{x=-198592.39533434,y=0,z=-34278.652055692},{x=-199916.34079304,y=0,z=-35390.536986381}}},
{id=1279,name="RENE MOUAWAD",kind="airbase",owner="red",x=-48143.398060818,z=8674.8580202963,radius=3000,vertices={{x=-47696.019185148,y=0,z=10634.445344061},{x=-47065.255735846,y=0,z=10119.875161735},{x=-48572.58759015,y=0,z=6868.393405904},{x=-49239.729732126,y=0,z=7076.7181694859}}},
{id=1280,name="AL QUSAYR",kind="airbase",owner="red",x=-51858.211600528,z=60034.078436876,radius=3000,vertices={{x=-53161.736999997,y=0,z=61832.479247415},{x=-51547.97810201,y=0,z=62144.205787336},{x=-50658.114076382,y=0,z=58304.143401524},{x=-52065.017223723,y=0,z=57855.48531123}}},
{id=1281,name="HAMA",kind="airbase",owner="red",x=8965.4525281942,z=74273.40071596,radius=3000,vertices={{x=8233.9073464744,y=0,z=76045.899808668},{x=9277.6048328662,y=0,z=76090.850017939},{x=9644.5562829026,y=0,z=72603.753714685},{x=8705.7416505335,y=0,z=72353.099322547}}},
{id=1433,name="BASSEL AL-ASSAD",kind="airbase",owner="red",x=41906.193530683,z=5776.4897285019,radius=3000,vertices={{x=40067.027080113,y=0,z=6611.1380910605},{x=43634.29131461,y=0,z=6604.6046400816},{x=43666.958569505,y=0,z=4814.4390718542},{x=40256.497158502,y=0,z=5075.7771110114}}},
{id=1434,name="INCIRLIK",kind="airbase",owner="red",x=221642.83842735,z=-35356.795163069,radius=3000,vertices={{x=222137.33424267,y=0,z=-32185.928631638},{x=223890.3336259,y=0,z=-33676.446823797},{x=221434.25962373,y=0,z=-38551.097515131},{x=219109.4262171,y=0,z=-37013.70768171}}},
{id=1435,name="KONYA",kind="airbase",owner="red",x=343213.01933809,z=-282753.28574298,radius=3000,vertices={{x=340662.70911722,y=0,z=-282537.23157143},{x=345194.53350411,y=0,z=-280712.60858717},{x=345561.60373882,y=0,z=-282959.1906449},{x=341433.2309922,y=0,z=-284804.11216843}}},
{id=1436,name="GAZIPASA",kind="airbase",owner="red",x=158094.97929173,z=-319430.06273683,radius=3000,vertices={{x=157990.52687069,y=0,z=-317917.53741914},{x=158451.74535321,y=0,z=-317971.79841709},{x=158283.53625959,y=0,z=-320858.48350771},{x=157654.10868344,y=0,z=-320972.43160339}}},
{id=1437,name="LARNACA",kind="airbase",owner="red",x=-7355.6779118405,z=-209227.26932924,radius=3000,vertices={{x=-6612.7147618921,y=0,z=-207407.27909225},{x=-5671.7656246524,y=0,z=-208180.38698831},{x=-7997.6942961143,y=0,z=-211118.45711719},{x=-9140.5369647032,y=0,z=-210202.95411923}}},
{id=1438,name="AKROTIRI",kind="airbase",owner="red",x=-36042.284236923,z=-269084.94099947,radius=3000,vertices={{x=-37233.667169767,y=0,z=-267347.4946465},{x=-36012.666182419,y=0,z=-267202.92433232},{x=-34782.638948373,y=0,z=-270653.13077483},{x=-36140.164647136,y=0,z=-271136.21424421}}},
{id=1439,name="ERCAN",kind="airbase",owner="red",x=23679.186542155,z=-217357.1793904,radius=3000,vertices={{x=22349.912938535,y=0,z=-215690.27545808},{x=23592.120112737,y=0,z=-214641.21900777},{x=25502.711409012,y=0,z=-219606.82422274},{x=23272.001708335,y=0,z=-219490.39887302}}},
{id=1440,name="KAHRAMANMARAS",kind="airbase",owner="red",x=276622.58148852,z=101929.72383954,radius=3000,vertices={{x=276682.56011284,y=0,z=103524.94624851},{x=277192.41851362,y=0,z=103202.19184802},{x=276695.23601594,y=0,z=100488.54061773},{x=275920.11131167,y=0,z=100503.21664389}}},
{id=1441,name="ADIYAMAN",kind="airbase",owner="red",x=296350.92508124,z=235960.57476547,radius=3000,vertices={{x=297051.36113004,y=0,z=237432.12901536},{x=297640.46403379,y=0,z=236850.40549734},{x=295755.45322886,y=0,z=234484.44213131},{x=294956.42193227,y=0,z=235075.32241786}}},
{id=1442,name="SANLIURFA",kind="airbase",owner="red",x=264733.30373907,z=273983.08890504,radius=3000,vertices={{x=266183.64835803,y=0,z=275981.50254559},{x=266771.07903499,y=0,z=275211.96835878},{x=263469.44810364,y=0,z=271865.8134348},{x=262509.03945961,y=0,z=272873.07128098}}},
{id=1443,name="DIYARBAKIR",kind="airbase",owner="red",x=314769.36050031,z=388269.75562226,radius=3000,vertices={{x=312856.48198048,y=0,z=389993.36897132},{x=317069.43799545,y=0,z=388490.80578354},{x=316711.13446606,y=0,z=386537.47363942},{x=312440.38755925,y=0,z=388057.37409476}}},
{id=1444,name="HATAY",kind="airbase",owner="red",x=147829.33356235,z=39282.794952467,radius=3000,vertices={{x=148831.9228132,y=0,z=41048.837351378},{x=149182.45772165,y=0,z=40240.824681061},{x=147269.36889928,y=0,z=37460.310492027},{x=146033.58481526,y=0,z=38381.207285404}}},
{id=1445,name="ALEPPO",kind="airbase",owner="red",x=125794.90458897,z=123206.59166617,radius=3000,vertices={{x=125087.34728373,y=0,z=124945.8028201},{x=126210.45411744,y=0,z=124900.87854675},{x=126479.99975754,y=0,z=121518.72253893},{x=125401.81719717,y=0,z=121460.96275891}}},
{id=1446,name="ABU AL-DUHUR",kind="airbase",owner="red",x=76227.493111261,z=111295.45265393,radius=3000,vertices={{x=75310.82410674,y=0,z=113584.16816844},{x=76901.688379103,y=0,z=113637.39411064},{x=77102.76416074,y=0,z=108923.94122933},{x=75594.695798463,y=0,z=109036.3071073}}},
{id=1447,name="TABQA",kind="airbase",owner="red",x=77287.051017883,z=243763.52510451,radius=3000,vertices={{x=76383.626233511,y=0,z=245857.81662685},{x=77857.603822939,y=0,z=245786.70367297},{x=78174.552965401,y=0,z=241829.91621062},{x=76732.421049682,y=0,z=241579.6639076}}},
{id=1448,name="DEIR EZ-ZOR",kind="airbase",owner="red",x=25601.014050873,z=389549.77518643,radius=3000,vertices={{x=24050.732814598,y=0,z=391095.70495223},{x=25764.248944837,y=0,z=391939.25384531},{x=27015.978030468,y=0,z=387967.76432937},{x=25573.096413588,y=0,z=387196.37761881}}},
{id=1600,name="A1",kind="outpost",owner="neutral",x=287000.37129948,z=-286968.35113502,radius=1000,vertices={}},
{id=1601,name="A2",kind="outpost",owner="neutral",x=78043.980958207,z=166921.2427115,radius=1000,vertices={}},
{id=1602,name="A3",kind="outpost",owner="neutral",x=60413.115225571,z=122063.47617916,radius=1000,vertices={}},
{id=1603,name="A4",kind="sam",owner="neutral",x=253438.19416598,z=-232405.79312881,radius=1000,vertices={}},
{id=1604,name="A5",kind="outpost",owner="red",x=276910.82516949,z=-199763.10055532,radius=1000,vertices={}},
{id=1605,name="A6",kind="outpost",owner="neutral",x=319908.51054368,z=-211423.81181489,radius=1000,vertices={}},
{id=1606,name="A7",kind="oil",owner="red",x=364269.78282703,z=-274432.36860749,radius=1000,vertices={}},
{id=1607,name="A8",kind="factory",owner="neutral",x=330817.60239676,z=-263472.19768013,radius=1000,vertices={}},
{id=1608,name="A9",kind="sam",owner="neutral",x=308350.19941632,z=-146748.81977027,radius=1000,vertices={}},
{id=1609,name="A10",kind="oil",owner="red",x=268044.3614561,z=-81137.797093972,radius=1000,vertices={}},
{id=1610,name="AKSIFAT DAM",kind="outpost",owner="neutral",x=207381.38976481,z=-174193.1973676,radius=1000,vertices={}},
{id=1611,name="A11",kind="oil",owner="red",x=201348.56645161,z=-314886.86810405,radius=1000,vertices={}},
{id=1612,name="A12",kind="sam",owner="neutral",x=275708.81711705,z=-338955.44506808,radius=1000,vertices={}},
{id=1613,name="A13",kind="factory",owner="neutral",x=130168.36412629,z=-268640.11898287,radius=1000,vertices={}},
{id=1614,name="A14",kind="sam",owner="red",x=140315.50047067,z=-248743.40959218,radius=1000,vertices={}},
{id=1615,name="A15",kind="factory",owner="red",x=181376.30567328,z=-138945.75074455,radius=1000,vertices={}},
{id=1616,name="B1",kind="sam",owner="neutral",x=257082.97535117,z=18362.115315394,radius=1000,vertices={}},
{id=1617,name="B2",kind="outpost",owner="neutral",x=250964.89463498,z=110524.1406394,radius=1000,vertices={}},
{id=1618,name="B3",kind="outpost",owner="neutral",x=202626.17900253,z=32824.359621646,radius=1000,vertices={}},
{id=1619,name="B4",kind="factory",owner="red",x=208022.21793772,z=70358.459954908,radius=1000,vertices={}},
{id=1620,name="B5",kind="outpost",owner="neutral",x=234643.28671877,z=81019.556680375,radius=1000,vertices={}},
{id=1621,name="B6",kind="outpost",owner="neutral",x=165679.15483741,z=119298.91033202,radius=1000,vertices={}},
{id=1622,name="MINAKH",kind="airbase",owner="red",x=163915.55629881,z=106991.18514952,radius=1300,vertices={}},
{id=1623,name="B7",kind="outpost",owner="neutral",x=263956.67355731,z=162292.95610018,radius=1000,vertices={}},
{id=1624,name="B8",kind="sam",owner="red",x=298047.03330466,z=155700.91865936,radius=1000,vertices={}},
{id=1625,name="B9",kind="oil",owner="neutral",x=294167.2192524,z=204768.48058945,radius=1000,vertices={}},
{id=1626,name="B10",kind="outpost",owner="red",x=292726.69197192,z=251429.83160507,radius=1000,vertices={}},
{id=1627,name="B11",kind="outpost",owner="neutral",x=255931.96693457,z=207418.18265533,radius=1000,vertices={}},
{id=1628,name="C1",kind="outpost",owner="neutral",x=283623.54127661,z=272678.35617508,radius=1000,vertices={}},
{id=1629,name="C2",kind="factory",owner="neutral",x=233175.61305983,z=232502.86987315,radius=1000,vertices={}},
{id=1630,name="C3",kind="sam",owner="neutral",x=240578.29551363,z=374746.74127855,radius=1000,vertices={}},
{id=1631,name="C4",kind="oil",owner="red",x=309876.48913184,z=414912.34340091,radius=1000,vertices={}},
{id=1632,name="C5",kind="factory",owner="neutral",x=321777.862909,z=391517.35866986,radius=1000,vertices={}},
{id=1633,name="C6",kind="sam",owner="neutral",x=317976.07056515,z=321286.83637416,radius=1000,vertices={}},
{id=1785,name="D1",kind="outpost",owner="neutral",x=171317.04268191,z=149898.19691222,radius=1000,vertices={}},
{id=1786,name="D2",kind="sam",owner="neutral",x=157578.79540694,z=187955.05921391,radius=1000,vertices={}},
{id=1787,name="D3",kind="outpost",owner="red",x=141619.45070359,z=162790.5958128,radius=1000,vertices={}},
{id=1788,name="D4",kind="oil",owner="neutral",x=173193.92474008,z=58373.117200878,radius=1000,vertices={}},
{id=1789,name="D5",kind="sam",owner="neutral",x=137302.83770696,z=66129.993639671,radius=1000,vertices={}},
{id=1790,name="D6",kind="factory",owner="neutral",x=71614.539188433,z=-8976.2150345705,radius=1000,vertices={}},
{id=1791,name="D7",kind="outpost",owner="red",x=7188.5251288828,z=225499.35392521,radius=1000,vertices={}},
{id=1792,name="E1",kind="outpost",owner="neutral",x=59220.749335771,z=287064.67912683,radius=1000,vertices={}},
{id=1793,name="E2",kind="factory",owner="neutral",x=101861.59228261,z=282472.54000498,radius=1000,vertices={}},
{id=1794,name="E3",kind="oil",owner="red",x=131301.91151698,z=254048.67823677,radius=1000,vertices={}},
{id=1795,name="E4",kind="sam",owner="neutral",x=128771.94011173,z=307362.99794135,radius=1000,vertices={}},
{id=1796,name="E5",kind="sam",owner="neutral",x=15447.671279869,z=376538.01700442,radius=1000,vertices={}},
{id=1797,name="E6",kind="outpost",owner="neutral",x=30015.183038193,z=404950.14708064,radius=1000,vertices={}},
{id=1798,name="E7",kind="factory",owner="neutral",x=11360.353993579,z=401816.84639908,radius=1000,vertices={}},
{id=1799,name="E8",kind="outpost",owner="red",x=63234.479329487,z=356461.70234666,radius=1000,vertices={}},
{id=1800,name="E9",kind="oil",owner="red",x=-51093.828515925,z=315827.39566075,radius=1000,vertices={}},
{id=1801,name="F1",kind="outpost",owner="neutral",x=59599.790371152,z=84383.295871251,radius=1000,vertices={}},
{id=1802,name="F2",kind="outpost",owner="neutral",x=89528.882278142,z=81141.277758441,radius=1000,vertices={}},
{id=1803,name="F3",kind="outpost",owner="red",x=89094.371706835,z=53605.272541865,radius=1000,vertices={}},
{id=1804,name="F4",kind="outpost",owner="neutral",x=41112.481235607,z=39474.895380283,radius=1000,vertices={}},
{id=1805,name="F5",kind="outpost",owner="neutral",x=-30185.247758428,z=38291.543838812,radius=1000,vertices={}},
{id=1806,name="F6",kind="sam",owner="neutral",x=-37192.95616939,z=7877.88393877,radius=1000,vertices={}},
{id=1807,name="F7",kind="outpost",owner="red",x=-10483.759729352,z=898.65188949039,radius=1000,vertices={}},
{id=1808,name="F8",kind="oil",owner="neutral",x=-25207.797645268,z=80506.157432917,radius=1000,vertices={}},
{id=1809,name="G1",kind="outpost",owner="neutral",x=-9760.5646018374,z=76190.768051888,radius=1000,vertices={}},
{id=1810,name="G2",kind="outpost",owner="neutral",x=16508.125424055,z=51146.269364855,radius=1000,vertices={}},
{id=1811,name="G3",kind="factory",owner="red",x=9280.0721242373,z=124681.28352832,radius=1000,vertices={}},
{id=1812,name="G4",kind="sam",owner="neutral",x=41179.166985582,z=172223.86450923,radius=1000,vertices={}},
{id=1813,name="G5",kind="outpost",owner="neutral",x=-21333.872423777,z=270356.6358533,radius=1000,vertices={}},
{id=1814,name="G6",kind="sam",owner="neutral",x=-72602.89516401,z=209122.01309757,radius=1000,vertices={}},
{id=1815,name="G7",kind="oil",owner="red",x=-136231.49820482,z=180365.55885437,radius=1000,vertices={}},
{id=1816,name="H1",kind="outpost",owner="neutral",x=-189139.77065653,z=107933.80705365,radius=1000,vertices={}},
{id=1968,name="H2",kind="outpost",owner="neutral",x=-152714.64175078,z=-16776.648807237,radius=1000,vertices={}},
{id=1969,name="H3",kind="outpost",owner="neutral",x=-134987.59326147,z=-9417.495610577,radius=1000,vertices={}},
{id=1970,name="J1",kind="outpost",owner="neutral",x=-188750.72236676,z=-34514.838910486,radius=1000,vertices={}},
{id=1971,name="J2",kind="sam",owner="neutral",x=-168825.82463217,z=-58291.558124183,radius=1000,vertices={}},
{id=1972,name="J3",kind="outpost",owner="neutral",x=-149138.74428451,z=-32388.950151622,radius=1000,vertices={}},
{id=1973,name="J4",kind="outpost",owner="neutral",x=-5250.7815561278,z=40027.46930598,radius=1000,vertices={}},
{id=1974,name="K1",kind="sam",owner="neutral",x=-336270.61965918,z=88547.361091022,radius=1000,vertices={}},
{id=1975,name="K2",kind="outpost",owner="neutral",x=-324999.06339017,z=91618.8680141,radius=1000,vertices={}},
{id=1976,name="K3",kind="factory",owner="neutral",x=-324575.57031175,z=117241.87311688,radius=1000,vertices={}},
{id=1977,name="K4",kind="outpost",owner="neutral",x=-314383.54079396,z=108837.5122947,radius=1000,vertices={}},
{id=1978,name="K5",kind="outpost",owner="red",x=-276685.50904622,z=155386.05774258,radius=1000,vertices={}},
{id=1979,name="K6",kind="oil",owner="neutral",x=-391427.95301043,z=89532.562892186,radius=1000,vertices={}},
{id=1980,name="K7",kind="outpost",owner="red",x=-349209.2034349,z=-46310.359847272,radius=1000,vertices={}},
{id=1981,name="K8",kind="outpost",owner="neutral",x=-411620.02390488,z=-59457.634250189,radius=1000,vertices={}},
{id=1982,name="K9",kind="sam",owner="red",x=-438011.69144867,z=-55598.6799964,radius=1000,vertices={}},
{id=1983,name="K10",kind="outpost",owner="neutral",x=-417137.61984571,z=-82998.067258952,radius=1000,vertices={}},
{id=1984,name="L1",kind="outpost",owner="neutral",x=-407653.59412132,z=-114003.89978873,radius=1000,vertices={}},
{id=1985,name="L2",kind="sam",owner="neutral",x=-411012.32277046,z=-141192.35616223,radius=1000,vertices={}},
{id=1986,name="L3",kind="factory",owner="red",x=-421407.30534825,z=-138175.58292696,radius=1000,vertices={}},
{id=1987,name="L4",kind="outpost",owner="neutral",x=-422836.73406809,z=-122063.4123452,radius=1000,vertices={}},
{id=1988,name="L5",kind="outpost",owner="neutral",x=-386060.85242956,z=-140558.33705237,radius=1000,vertices={}},
{id=1989,name="L6",kind="oil",owner="neutral",x=-404394.68929652,z=-168343.76995884,radius=1000,vertices={}},
{id=1990,name="L7",kind="outpost",owner="neutral",x=-387867.96362767,z=-154264.61608297,radius=1000,vertices={}},
{id=1991,name="L8",kind="outpost",owner="neutral",x=-378248.68857658,z=-131119.36261071,radius=1000,vertices={}},
{id=1992,name="L9",kind="outpost",owner="neutral",x=-362344.95089931,z=-112746.55114692,radius=1000,vertices={}},
{id=1993,name="N1",kind="factory",owner="neutral",x=-284331.9094551,z=-93383.968552838,radius=1000,vertices={}},
{id=1994,name="N2",kind="outpost",owner="neutral",x=-286039.71402346,z=-39427.131456015,radius=1000,vertices={}},
{id=1995,name="N3",kind="outpost",owner="neutral",x=-267505.92872429,z=-51973.80732937,radius=1000,vertices={}},
{id=1996,name="N4",kind="outpost",owner="red",x=-247278.13767922,z=-82764.959100567,radius=1000,vertices={}},
{id=1997,name="N5",kind="outpost",owner="neutral",x=-228266.62868694,z=-79132.152494956,radius=1000,vertices={}},
{id=1998,name="N6",kind="outpost",owner="neutral",x=-233742.42848245,z=-41600.488571679,radius=1000,vertices={}},
{id=1999,name="N7",kind="outpost",owner="neutral",x=-246337.734357,z=-21977.147932971,radius=1000,vertices={}},
{id=2000,name="N8",kind="outpost",owner="neutral",x=-248882.84616008,z=14010.038787487,radius=1000,vertices={}},
{id=2001,name="N9",kind="sam",owner="neutral",x=-312339.70493583,z=-39994.758952814,radius=1000,vertices={}},
{id=2002,name="N10",kind="outpost",owner="neutral",x=-350303.2067348,z=-79058.748432991,radius=1000,vertices={}},
{id=2003,name="O1",kind="outpost",owner="neutral",x=-347676.49397736,z=-93049.236950012,radius=1000,vertices={}},
{id=2004,name="O2",kind="outpost",owner="neutral",x=-327173.37273829,z=-93471.144353496,radius=1000,vertices={}},
{id=2005,name="O3",kind="outpost",owner="neutral",x=-308890.03417375,z=-107505.25226793,radius=1000,vertices={}},
{id=2006,name="O4",kind="outpost",owner="red",x=-322239.81150752,z=56362.956222085,radius=1000,vertices={}},
{id=2007,name="O5",kind="outpost",owner="neutral",x=-274108.19794341,z=-684.35220288728,radius=1000,vertices={}},
{id=2008,name="P1",kind="oil",owner="red",x=-302578.22881126,z=266964.91053757,radius=1000,vertices={}},
{id=2009,name="P2",kind="factory",owner="neutral",x=-239813.75599478,z=287452.00540184,radius=1000,vertices={}},
{id=2010,name="P3",kind="outpost",owner="neutral",x=-23774.015373635,z=-288231.69867932,radius=1000,vertices={}},
{id=2011,name="P4",kind="oil",owner="neutral",x=-14854.335158053,z=-318156.35642403,radius=1000,vertices={}},
{id=2012,name="P5",kind="outpost",owner="neutral",x=24863.648694914,z=-268547.28912753,radius=1000,vertices={}},
{id=2013,name="Q1",kind="outpost",owner="neutral",x=-14642.585246132,z=-243825.07067429,radius=1000,vertices={}},
{id=2014,name="Q2",kind="sam",owner="neutral",x=-20572.743806889,z=-246135.30230309,radius=1000,vertices={}},
{id=2015,name="Q3",kind="outpost",owner="neutral",x=-26280.619621897,z=-282531.12693706,radius=1000,vertices={}},
{id=2016,name="Q4",kind="outpost",owner="neutral",x=11035.352920256,z=-197117.94103179,radius=1000,vertices={}},
{id=2017,name="Q5",kind="outpost",owner="neutral",x=26977.788700373,z=-189326.01986497,radius=1000,vertices={}},
{id=2018,name="Q6",kind="sam",owner="neutral",x=51347.137603127,z=-167867.73829786,radius=1000,vertices={}},
{id=2019,name="Q7",kind="oil",owner="red",x=74347.977394659,z=-121094.31829002,radius=1000,vertices={}},
{id=2020,name="Q8",kind="outpost",owner="neutral",x=38483.988119399,z=-242342.76972539,radius=1000,vertices={}},
{id=2021,name="Q9",kind="outpost",owner="neutral",x=45045.227746472,z=-267963.07315269,radius=1000,vertices={}},
{id=2022,name="Q10",kind="outpost",owner="red",x=16906.474886513,z=-324825.34749682,radius=1000,vertices={}},
{id=2023,name="R1",kind="factory",owner="neutral",x=-21778.101987945,z=-296864.70679416,radius=1000,vertices={}},
{id=2024,name="R2",kind="outpost",owner="neutral",x=7182.4118409127,z=-309501.90670578,radius=1000,vertices={}},
{id=2025,name="R3",kind="outpost",owner="neutral",x=-16692.40213803,z=-265592.62539279,radius=1000,vertices={}},
{id=2026,name="R4",kind="outpost",owner="neutral",x=11342.993165397,z=-221540.67648762,radius=1000,vertices={}},
{id=2027,name="R5",kind="outpost",owner="neutral",x=21174.176166175,z=-245538.49482233,radius=1000,vertices={}},
{id=2028,name="R6",kind="outpost",owner="red",x=36534.803597172,z=-218494.52178039,radius=1000,vertices={}}
},index=1}
function territoryMap.mark(s)
    local colors={blue={0.25,0.55,1,0.9},red={1,0.30,0.30,0.9},neutral={0.60,0.60,0.60,0.95}}
    local p={x=s.x,y=0,z=s.z}
    local c=colors[s.owner]
    local fill={c[1],c[2],c[3],s.owner=="neutral" and 0.19 or 0.12}
    local id=700000+s.id*2
    if s.marked and s.markedOwner==s.owner then return end
    if s.marked then
        -- Ownership changes do not change geometry. Prefer native in-place
        -- recolouring to avoid stale shapes after removing/reusing markup IDs.
        local ok=pcall(function()
            trigger.action.setMarkupColor(id,c)
            trigger.action.setMarkupColorFill(id,fill)
            trigger.action.setMarkupColor(id+1,c)
        end)
        if ok then s.markedOwner=s.owner;return end
        trigger.action.removeMark(id);trigger.action.removeMark(id+1)
        s.marked=false
    end
    if #s.vertices==4 then
        trigger.action.quadToAll(BLUE,id,s.vertices[4],s.vertices[3],s.vertices[2],s.vertices[1],c,fill,1,true)
    else
        trigger.action.circleToAll(BLUE,id,p,s.radius,c,fill,1,true)
    end
    trigger.action.textToAll(BLUE,id+1,p,c,{0,0,0,0.55},11,true,s.name.." / "..s.kind)
    s.marked=true;s.markedOwner=s.owner
end
function territoryMap.draw(_,now)
    for i=territoryMap.index,math.min(#territoryMap.sites,territoryMap.index+7) do
        local s=territoryMap.sites[i]
        local ok,err=pcall(territoryMap.mark,s)
        if not ok then warn("territory map mark deferred: "..tostring(err)) end
        territoryMap.index=i+1
    end
    if territoryMap.index<=#territoryMap.sites then return now+0.25 end
    log("territory map ready sites="..#territoryMap.sites)
    return nil
end
function territoryMap.start()
    if territoryMap.started then return end
    territoryMap.started=true
    if territoryMap.prepareAirbases then territoryMap.prepareAirbases() end
    timer.scheduleFunction(territoryMap.draw,{},timer.getTime()+1)
end

local function base()
    local name,expected="Rayak",32
    local b=Airbase.getByName(name)
    if not b then return nil,name.." HQ not found" end
    local id,side=b:getID(),b:getCoalition()
    if id~=expected then return nil,name.." HQ airfield ID "..tostring(id)..", expected "..expected end
    if side~=BLUE then return nil,name.." HQ not Blue, coalition "..tostring(side) end
    return b
end
local function key(u) return u:getName().."#"..tostring(u:getID()) end
local function distance(p,q)
    return (p.x-q.x)^2+(p.z-q.z)^2
end
-- Use the previous fleet's bounding-box radii and conservative fallbacks.
local radii={["Su-25T"]=12,["A-10A"]=12.45,["MiG-21Bis"]=9.61,["AH-64D_BLK_II"]=13.6,["C-130J-30"]=28}
local function footprint(desc,fallback)
    local b=desc and desc.box
    if not b or not b.min or not b.max or not finite(b.min.x) or not finite(b.max.x) or not finite(b.min.z) or not finite(b.max.z) then return fallback end
    return math.max(fallback,math.sqrt(math.max(math.abs(b.min.x),math.abs(b.max.x))^2+
        math.max(math.abs(b.min.z),math.abs(b.max.z))^2))
end
local function spec(kind)
    local ok,d=pcall(Unit.getDescByName,kind)
    if not ok or not d then return nil end
    local mode=d.category==Unit.Category.HELICOPTER and "helicopter" or
        d.category==Unit.Category.AIRPLANE and "plane" or nil
    if not mode then return nil end
    local rad=footprint(d,radii[kind] or 16)
    if mode=="plane" and rad>=24 then mode="large" end
    return {mode=mode,rad=rad,desc=d}
end
local function rows(b)
    local list={}
    for _,s in pairs(assert(b:getParking(true),"parking unavailable")) do
        local p=s.vTerminalPos
        if p and type(p.x)=="number" and type(p.y)=="number" and type(p.z)=="number" and type(s.Term_Index)=="number" and s.TO_AC~=true and s.TO_AC~=1 and (s.Term_Type==40 or s.Term_Type==72 or s.Term_Type==104) then
            list[#list+1]={id=s.Term_Index,kind=s.Term_Type,x=p.x,y=p.y,z=p.z,free=true}
        end
    end
    return list
end
local function clear(s,rad,ignore)
    local ok=true
    local p={x=s.x,y=s.y,z=s.z}
    local cats={Object.Category.UNIT,Object.Category.STATIC}
    if Object.Category.CARGO then cats[#cats+1]=Object.Category.CARGO end
    if Object.Category.SCENERY then cats[#cats+1]=Object.Category.SCENERY end
    world.searchObjects(cats,{id=world.VolumeType.SPHERE,params={point=p,radius=rad+65}},function(o)
        if ignore and o.getName and o:getName()==ignore then return true end
        if not o:isExist() then return true end
        local q=o:getPoint()
        local desc=o.getDesc and o:getDesc()
        local r=desc and desc.box and footprint(desc,3) or 18
        if q and math.abs(p.y-q.y)<32 and distance(p,q)<(rad+r+4)^2 then ok=false;return false end
        return true
    end)
    return ok
end
local function blocks()
    local list={}
    for _,r in ipairs(fleet.records) do
        local d=r.display
        if d then list[#list+1]={x=d.stand.x,z=d.stand.z,rad=d.rad} end
    end
    return list
end
local function reserve(b)
    local list=rows(b)
    local keep,reserved=Parking.reserve(list,blocks(),clear)
    return list,keep,reserved
end
local function failDisplay(r,why,isolated)
    -- Uncertain native mutations are not retried; never manufacture stock.
    -- A ramp-display fault holds the airframe for this session only. The display
    -- layer is rebuilt from nothing at the next host, so the fault must not be saved.
    if r.state=="available" then r.state="held" end
    r.fault=true
    if not isolated then rampDisabled=true end
    warn(r.id.." "..why..(isolated and "; airframe display quarantined" or "; ramp changes suspended"))
end
local function create(b,r,now,list,keep,reserved)
    local info=spec(r.kind)
    if not info then r.noDisplay=true;warn("no model descriptor "..r.kind);return false end
    local excluded={}
    for _,v in ipairs(list) do
        if (retryAt[r.kind..":"..v.id] or 0)>now then excluded[v.id]=true end
    end
    for _,other in ipairs(fleet.records) do
        if other~=r and other.state=="available" and not other.display and other.homeStand then
            excluded[other.homeStand]=true
        end
    end
    local s=Parking.choose(list,{},info.mode,info.rad,clear,excluded,r.homeStand)
    if not s then return false,"no clear compatible stand" end
    local fresh=false
    for _,v in ipairs(rows(b)) do
        if v.id==s.id and v.kind==s.kind and distance(s,v)<1 then fresh=true end
    end
    if not fresh or not clear(s,info.rad) then return false,"stand changed" end
    sequence=sequence+1
    local name="AS-PARK-"..r.id.."-"..sequence
    local calls={"Enfield","Springfield","Uzi","Colt","Dodge","Ford","Chevy","Pontiac"}
    local call=math.floor((sequence-1)/9)%#calls+1
    local flight=(sequence-1)%9+1
    local d={name=name,stand=s,rad=info.rad,phase="creating",since=now}
    r.display=d;r.homeStand=s.id
    local p={type="TakeOffParking",action="From Parking Area",airdromeId=b:getID(),
        x=s.x,y=s.z,alt=s.y,alt_type="BARO",speed=0,task={id="ComboTask",params={tasks={}}}}
    local data={name=name.."-GROUP",task="Nothing",uncontrolled=true,lateActivation=false,
        route={points={p}},units={{name=name,type=r.kind,skill="High",parking=s.id,x=s.x,y=s.z,
        alt=s.y,speed=0,callsign={call,flight,1,name=calls[call]..flight.."1"},
        onboard_num=string.format("%03d",sequence%999+1),payload={pylons={},fuel=0,flare=0,chaff=0,gun=0}}}}
    local cat=info.mode=="helicopter" and Group.Category.HELICOPTER or Group.Category.AIRPLANE
    log("BEFORE addGroup "..r.id.." "..r.kind.." stand="..s.id)
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,cat,data)
    if not ok or not g then failDisplay(r,"addGroup uncertain");return true end
    log("AFTER addGroup "..r.id)
    return true
end
local function retire(r,d,now)
    if d.phase=="retiring" then return false end
    local u=Unit.getByName(d.name)
    if not u or not u:isExist() then
        failDisplay(r,"display absent before retirement");return false
    end
    if d.unitId~=u:getID() or u:getPlayerName() then
        failDisplay(r,"display identity changed");return false
    end
    local g=Group.getByName(d.name.."-GROUP")
    if not g or not g:isExist() or g:getID()~=d.groupId then
        failDisplay(r,"display group identity changed");return false
    end
    d.phase="retiring";d.since=now
    log("BEFORE retire "..r.id)
    local ok=pcall(g.destroy,g)
    if not ok then failDisplay(r,"retirement uncertain") else log("AFTER retire "..r.id) end
    -- No further access to this native handle.
    return true
end
local function updateDisplays(now,players)
    -- Observe existing representations before allowing any new native operation.
    local pending=false
    local removeR,removeD
    for _,r in ipairs(fleet.records) do
        local d=r.display
        if d and not r.fault then
            local u=Unit.getByName(d.name)
            if d.phase=="retiring" then
                if not u or not u:isExist() then r.display=nil
                elseif now-d.since>8 then failDisplay(r,"retirement still present")
                else pending=true end
            elseif d.phase=="creating" then
                if u and u:isExist() then
                    local g=Group.getByName(d.name.."-GROUP")
                    local p=u:getPoint()
                    if g and g:isExist() and u:getTypeName()==r.kind and not u:getPlayerName() then
                        d.unitId=u:getID();d.groupId=g:getID();d.phase="visible"
                        if u:inAir() or distance(p,d.stand)>16^2 or not clear(p,d.rad,d.name) then
                            retryAt[r.kind..":"..d.stand.id]=now+60
                            log("postcheck blocked "..r.id.." stand="..d.stand.id.."; cooling down stand")
                            d.blocked=true;removeR,removeD=r,d
                        else log("parked "..r.id.." "..r.kind.." stand="..d.stand.id) end
                    else failDisplay(r,"post-spawn identity not confirmed") end
                elseif now-d.since>8 then failDisplay(r,"display not observed",true)
                else pending=true end
            elseif d.phase=="visible" then
                if not u or not u:isExist() or u:getID()~=d.unitId then
                    if losses[d.name.."#"..tostring(d.unitId)] then
                        if r.state=="available" then Fleet.loss(r) end
                        r.display=nil
                    else failDisplay(r,"display disappeared without verified loss",true) end
                elseif u:getLife()<=0 then
                    if r.state=="available" then Fleet.loss(r) end
                    r.display=nil
                elseif r.state~="available" or d.blocked then
                    removeR,removeD=r,d
                else
                    for _,p in pairs(players) do
                        if not p.airborne and distance(p.point,d.stand)<(p.rad+d.rad+4)^2 then
                            removeR,removeD=r,d;break
                        end
                    end
                end
            end
        end
    end
    if removeR and not pending and not rampDisabled then
        retire(removeR,removeD,now);return true
    end
    return pending or removeR~=nil
end
local function roster(b)
    local list=coalition.getPlayers(BLUE)
    assert(type(list)=="table","roster unavailable")
    local out={}
    for _,u in pairs(list) do
        local id=key(u)
        local kind=u:getTypeName()
        local info=spec(kind)
        if info then
            local p=u:getPoint()
            local air=u:inAir()
            assert(type(air)=="boolean" and p,"invalid player observation")
            -- DCS may report the same multicrew unit more than once.
            out[id]={kind=kind,point=p,airborne=air,rad=info.rad,
                near=not air and distance(p,b:getPoint())<=4000^2}
        end
    end
    return out
end
local terminalCache
local function reconcile(b,players)
    local unknown=false
    for id,p in pairs(players) do
        local r=active[id]
        if not r then
            if p.near and not losses[id] then
                r=Fleet.claim(fleet,p.kind,id)
                if r then
                    active[id]=r
                    log("checkout "..r.id.." "..r.kind)
                end
            end
        end
        if r and r.kind==p.kind then
            r.missing=0
            if not p.near then r.lastStand=nil;r.lastParkPoint=nil
            elseif not r.lastParkPoint or distance(p.point,r.lastParkPoint)>4^2 then
                -- Remember only a nearby terminal. Never use an arbitrary player position as a spawn.
                r.lastParkPoint=p.point;r.lastStand=nil
                local best=12^2
                if not terminalCache then terminalCache=b:getParking(false) or {} end
                for _,spot in pairs(terminalCache) do
                    if spot.Term_Type~=16 and spot.vTerminalPos and spot.Term_Index then
                        local d=distance(p.point,spot.vTerminalPos)
                        if d<best then r.lastStand=spot.Term_Index;best=d end
                    end
                end
            end
        else
            unknown=true
            warn("unclaimed native aircraft "..p.kind.."; stock writes paused until resolved")
        end
    end
    for id,r in pairs(active) do
        if losses[id] then
            Fleet.loss(r);active[id]=nil
            log("confirmed loss "..r.id)
        elseif not players[id] then
            -- A roster absence is not a loss or permission to duplicate a live unit.
            local name=id:match("^(.*)#%d+$")
            assert(name,"invalid active identity")
            local u=Unit.getByName(name)
            if u and u:isExist() and key(u)==id then
                r.missing=0 -- native AI/disconnected entity still exists
            else
                r.missing=(r.missing or 0)+1
                if r.missing>=2 and not r.display then
                    Fleet.release(r,id);active[id]=nil
                    r.homeStand=r.lastStand;r.lastStand=nil;r.lastParkPoint=nil
                    log("return/recover to Rayak "..r.id)
                end
            end
        end
    end
    return not unknown
end
-- The native warehouse is a projection, not a source of aircraft ownership.
-- Enumerate the simulator's own aircraft category, including newly installed
-- modules and inherited template stock that never entered Fleet.records.
local function publish(b,stock,allowCredit)
    local w=assert(b:getWarehouse(),"warehouse unavailable")
    local inventory=assert(w:getInventory(),"native inventory unavailable")
    local aircraft=assert(inventory.aircraft,"native aircraft inventory unavailable")
    assert(type(aircraft)=="table","native aircraft inventory invalid")
    local types,seen={},{}
    for k in pairs(aircraft) do
        assert(type(k)=="string","invalid native aircraft key")
        types[#types+1]=k;seen[k]=true
    end
    for k in pairs(stock) do if not seen[k] then types[#types+1]=k end end
    table.sort(types)
    for _,k in ipairs(types) do
        local target=stock[k] or 0
        -- While an unknown pilot or recent slot transition is being resolved,
        -- remove unowned supply only. Never replenish an owned slot early.
        if allowCredit or target==0 then
            local before=w:getItemCount(k)
            assert(type(before)=="number","native stock unavailable "..k)
            if before~=target then
                w:setItem(k,target)
                if w:getItemCount(k)~=target then error("native stock not verified "..k) end
                log("warehouse "..k.." "..before.." -> "..target)
            end
        end
    end
end
local function status(event)
    local stock,sum=Fleet.counts(fleet)
    local parts={}
    for k,n in pairs(stock) do parts[#parts+1]=k..":"..n end
    table.sort(parts)
    local line=string.format("[STASI-06a104] elapsed=%.1f %s Rayak | stock=%s | occupied=%d | parked=%d | held=%d | lost=%d",
        (terminalTime or timer.getTime()-started+campaignOffset),event,table.concat(parts,","),sum.occupied,sum.parked,sum.held,sum.lost)
    env.info(line);return line
end
-- Internal delivery receipt entry point. Only a future delivery adapter may call
-- this AFTER physical arrival and handoff are verified; not a public purchase command.
StasiFleet={}
function StasiFleet.acceptDelivered(receipt,kind,destination)
    if destination~="Rayak" or not base() then return nil,"destination unavailable" end
    if type(kind)~="string" then return nil,"invalid aircraft" end
    local ok,info=pcall(spec,kind)
    if not ok or not info then return nil,"unsupported aircraft" end
    local r,result=Fleet.credit(fleet,receipt,kind)
    if not r then return nil,result end
    if result=="accepted" then log("delivery credited "..r.id.." "..kind) end
    return r.id,result
end
local E=world.event
world.addEventHandler({onEvent=function(_,e)
    if not e.initiator then return end
    if e.id==E.S_EVENT_BIRTH or e.id==E.S_EVENT_PLAYER_ENTER_UNIT then
        -- Defer stock sync after native entry; do not mutate the world in callbacks.
        local ok,name=pcall(function()return e.initiator:getName()end)
        if ok and type(name)=="string" and not name:match("^AS%-PARK%-") then pauseSyncUntil=timer.getTime()+3 end
    elseif e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_EJECTION or
        (E.S_EVENT_UNIT_LOST and e.id==E.S_EVENT_UNIT_LOST) then
        local ok,id=pcall(key,e.initiator)
        if ok and (active[id] or id:match("^AS%-PARK%-")) then losses[id]=true end
    end
end})
-- Host debug controls, called via typed hook messages. Native operations run on mission tick.
local debugSession=""
for i=1,8 do debugSession=debugSession..string.format("%04x",math.random(0,65535)) end
-- Sample one row per tick, then replay cached rows for a late host.
do
    local rows,index,session={},0,debugSession
    local alphabet="0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
    local function terrain(_,now)
        if session~=debugSession then session=debugSession;index=0 end
        if not rows[index] then
            local row={}
            for col=0,223 do
                local p={x=446000-index*4000,y=-446000+col*4000}
                local h=land.getHeight(p)
                local water=land.getSurfaceType(p)
                local band=(water==2 or water==3) and 0 or math.max(1,math.min(63,1+math.floor(h/55)))
                row[col+1]=alphabet:sub(band+1,band+1)
            end
            rows[index]=table.concat(row)
        end
        log("terrain "..debugSession.." "..index.." "..rows[index])
        index=(index+1)%224
        return now+(rows[223] and 1 or 0.2)
    end
    timer.scheduleFunction(terrain,{},timer.getTime()+5)
end
local debugQueue={}
local debugSeen={}
local debugTotal=0
local debugFlights={}
local landingTests={straightIn=true,serial=0,rapid=false,atc="unknown",blockerState="none",cleared=0,runway="22",realign=false,runwayHistory={},runwayCounts={["04"]=0,["22"]=0},realigned=0}
local debugFlightSerial=0
local debugLastReport=-100
local checkpointRequested=false
-- Finite, stationary game garrisons. No replacements, patrols, or capture
-- in this release. Dormant units have no native handles; losses survive saves.
local garrison={profiles={
    airbase={"BTR-80","BTR-80","Infantry AK","Infantry AK","ZSU-23-4 Shilka"},
    outpost={"BTR-80","Infantry AK","Infantry AK"},
    oil={"Ural-375","Infantry AK","Infantry AK"},
    factory={"BTR-80","Ural-375","Infantry AK","Infantry AK"},
    sam={"Strela-10M3","ZSU-23-4 Shilka","Infantry AK","Infantry AK"}
},airbases={[120]="Khalkhalah",[127]="Marj_Ruhayyil",[129]="Al_Dumayr",[130]="Sayqal",[132]="Mezzeh",[736]="Shayrat",[737]="An_Nasiriyah",[1263]="Tiyas",[1264]="Palmyra",[1265]="Tha_lah",[1266]="King_Hussein_Air_College",[1267]="King_Abdullah_II",[1268]="Marka",[1269]="Nevatim",[1270]="Hatzerim",[1271]="Hatzor",[1272]="Prince_Hassan",[1273]="Ruwayshid",[1274]="Tel_Nof",[1275]="Palmachim",[1276]="Herzliya",[1277]="Ramat_David",[1278]="Kiryat_Shmona",[1279]="Rene_Mouawad",[1280]="Al_Qusayr",[1281]="Hama",[1433]="Bassel_Al_Assad",[1434]="Incirlik",[1435]="Konya",[1436]="Gazipasa",[1437]="Larnaca",[1438]="Akrotiri",[1439]="Ercan",[1440]="Kahramanmaras",[1441]="Adiyaman",[1442]="Sanliurfa",[1443]="Diyarbakir",[1444]="Hatay",[1445]="Aleppo",[1446]="Abu_al_Duhur",[1447]="Tabqa",[1448]="Deir_ez_Zor",[1622]="Minakh"},sites={},lost={},serial=0,limit=12,nextReport=0}
for _,s in ipairs(territoryMap.sites) do
    if s.owner=="red" then garrison.sites[s.id]={site=s,phase="dormant",units=garrison.profiles[s.kind]} end
end
function garrison.parse(raw)
    local out={}
    if raw=="none" then return out end
    for token in raw:gmatch("[^|]+") do
        local id,n=token:match("^(%d+):(%d+)$")
        local r=garrison.sites[tonumber(id)]
        local index=tonumber(n)
        if not r or not index or index<1 or index>256 or token~=tostring(r.site.id)..":"..index or out[token] then return nil end
        out[token]=true
    end
    local list={}
    for token in pairs(out) do list[#list+1]=token end
    table.sort(list)
    if table.concat(list,"|")~=raw then return nil end
    return out
end
function garrison.wire()
    local list={}
    for token in pairs(garrison.lost) do list[#list+1]=token end
    table.sort(list)
    return #list>0 and table.concat(list,"|") or "none"
end
function garrison.remaining(r)
    local n=0
    for i in ipairs(r.units) do if not garrison.lost[r.site.id..":"..i] then n=n+1 end end
    return n
end
function garrison.inside(s,p)
    if #s.vertices==0 then return distance(s,p)<=(s.radius-25)^2 end
    local inside=false
    local j=#s.vertices
    for i,a in ipairs(s.vertices) do
        local b=s.vertices[j]
        if (a.z>p.z)~=(b.z>p.z) and p.x<(b.x-a.x)*(p.z-a.z)/(b.z-a.z)+a.x then inside=not inside end
        j=i
    end
    return inside
end
function garrison.airfield(s)
    if s.kind~="airbase" then return {},{} end
    local b=Airbase.getByName(garrison.airbases[s.id])
    if not b then return nil end
    local rs,ps=b:getRunways(),b:getParking(false)
    if type(rs)~="table" or not next(rs) or type(ps)~="table" or not next(ps) then return nil end
    for _,r in pairs(rs) do
        if not r.position or not finite(r.course) or not finite(r.length) or not finite(r.width) or r.length<=0 or r.width<=0 then return nil end
    end
    return rs,ps
end
function garrison.clearField(p,rs,ps)
    for _,r in pairs(rs) do
        local dx,dz=p.x-r.position.x,p.z-r.position.z
        local c,s=math.cos(-r.course),math.sin(-r.course)
        if math.abs(dx*c+dz*s)<r.length/2+150 and math.abs(dz*c-dx*s)<r.width/2+150 then return false end
    end
    for _,r in pairs(ps) do
        if r.vTerminalPos and distance(p,r.vTerminalPos)<100^2 then return false end
    end
    return true
end
function garrison.position(r,index,placed,rs,ps)
    local s=r.site
    -- Deterministic bounded simulator placement; never place on water,
    -- runway/parking geometry, steep terrain or an occupied footprint.
    for attempt=1,48 do
        local angle=((s.id*17+index*53+attempt*137)%360)*math.pi/180
        local reach=math.min(s.radius-50,math.max(60,s.radius*(0.25+0.65*((attempt-1)%8)/7)))
        local p={x=s.x+math.cos(angle)*reach,z=s.z+math.sin(angle)*reach}
        local surface=land.getSurfaceType({x=p.x,y=p.z})
        if surface==1 and garrison.inside(s,p) and garrison.clearField(p,rs,ps) then
            p.y=land.getHeight({x=p.x,y=p.z})
            local good=finite(p.y)
            for _,o in ipairs({{12,0},{-12,0},{0,12},{0,-12}}) do
                if math.abs(land.getHeight({x=p.x+o[1],y=p.z+o[2]})-p.y)>3 then good=false;break end
            end
            for _,q in ipairs(placed) do if distance(p,q)<35^2 then good=false;break end end
            if good and clear(p,10) then return p end
        end
    end
end
function garrison.spawn(r,now)
    local rs,ps=garrison.airfield(r.site)
    if not rs then r.retry=now+60;return false end
    local units,placed,expected={},{},{}
    garrison.serial=garrison.serial+1
    local name="Stasi Red "..r.site.id.." "..garrison.serial
    for i,kind in ipairs(r.units) do
        local token=r.site.id..":"..i
        if not garrison.lost[token] then
            local desc=Unit.getDescByName(kind)
            if not desc or desc.category~=Unit.Category.GROUND_UNIT then r.phase="review";warn("garrison model unavailable "..kind);return false end
            local p=garrison.position(r,i,placed,rs,ps)
            if not p then r.retry=now+60;warn("garrison placement deferred "..r.site.name);return false end
            placed[#placed+1]=p
            local unit=name.." "..i
            units[#units+1]={name=unit,type=kind,x=p.x,y=p.z,heading=0,skill="Average",playerCanDrive=false}
            expected[unit]={token=token,kind=kind}
        end
    end
    if #units==0 then r.phase="cleared";return false end
    local p=placed[1]
    r.name=name;r.expected=expected;r.started=now;r.phase="spawning";r.groupId=nil;r.absent=nil;r.farSince=nil
    log("garrison spawn "..r.site.id.." "..name)
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_RED,Group.Category.GROUND,{
        name=name,task="Ground Nothing",visible=true,hidden=false,units=units,
        route={points={{x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=0,type="Turning Point",action="Off Road",
            task={id="ComboTask",params={tasks={}}}}}}})
    if not ok or not g then r.phase="review";warn("uncertain garrison spawn "..name) end
    return true
end
function garrison.observe(r,now)
    local g=Group.getByName(r.name)
    if r.phase=="retiring" then
        if not g or not g:isExist() then
            r.phase="dormant";r.name=nil;r.expected=nil;r.groupId=nil;r.farSince=nil
        elseif now-r.retireAt>20 then r.phase="review";warn("garrison retirement uncertain "..r.name) end
        return nil
    end
    if now-r.started<10 then return nil end
    if g and g:isExist() then
        if r.groupId and r.groupId~=g:getID() then r.phase="review";return nil end
        r.groupId=g:getID()
    end
    local present={}
    for _,u in pairs(g and g:isExist() and g:getUnits() or {}) do
        if u:isExist() then
            local row=r.expected[u:getName()]
            if not row or u:getTypeName()~=row.kind or (row.id and row.id~=u:getID()) or u:getPlayerName() or (garrison.lost[row.token] and u:getLife()>0) then
                r.phase="review";warn("garrison identity mismatch "..r.name);return nil
            end
            row.id=u:getID()
            if u:getLife()>0 then present[row.token]=true;row.missing=nil end
        end
    end
    local allKnown=true
    for _,row in pairs(r.expected) do
        if not garrison.lost[row.token] then
            if not row.id then
                allKnown=false
                if now-r.started>30 then r.phase="review";warn("unverified garrison "..r.name);return nil end
            elseif not present[row.token] then
                row.missing=(row.missing or 0)+1
                if row.missing>=3 then
                    garrison.lost[row.token]=true;checkpointRequested=true;log("garrison loss "..row.token)
                else allKnown=false end
            end
        end
    end
    if allKnown then
        if garrison.remaining(r)==0 then r.phase="cleared";return nil end
        r.phase="active"
        return g
    end
end
function garrison.poll(players,now,mutate)
    local active,nearest,nearestD,retire,retireGroup=0,nil,math.huge,nil,nil
    local cleared,review=0,0
    for _,r in pairs(garrison.sites) do
        local d=math.huge
        for _,p in pairs(players) do d=math.min(d,distance(p.point,r.site)) end
        local range=r.site.kind=="sam" and 45000 or 30000
        if r.phase=="spawning" or r.phase=="active" or r.phase=="retiring" then
            local ok,g=pcall(garrison.observe,r,now)
            if not ok then r.phase="review";warn("garrison observation failed "..r.site.id) end
            if ok and g and r.phase=="active" then
                if d>(range+20000)^2 then
                    r.farSince=r.farSince or now
                    if now-r.farSince>=90 and not retire then retire=r;retireGroup=g end
                else r.farSince=nil end
            end
        end
        if r.phase=="dormant" then
            if garrison.remaining(r)==0 then r.phase="cleared"
            elseif d<=range^2 and d<nearestD and now>=(r.retry or 0) then nearest=r;nearestD=d end
        end
        if r.phase=="cleared" then cleared=cleared+1
        elseif r.phase=="review" then review=review+1;active=active+1
        elseif r.phase~="dormant" then active=active+1 end
    end
    if now>=garrison.nextReport then
        garrison.nextReport=now+10
        log("garrison status "..debugSession.." "..active.." "..cleared.." "..review)
    end
    if not mutate then return false end
    if retire then
        -- All live members were verified this tick and no player is nearby.
        -- Mark before native destruction so cleanup cannot become a combat loss.
        retire.phase="retiring";retire.retireAt=now
        local ok=pcall(retireGroup.destroy,retireGroup)
        if not ok then retire.phase="review";warn("garrison retirement failed "..retire.name) end
        return true
    end
    if nearest and active<garrison.limit then
        local ok,changed=pcall(garrison.spawn,nearest,now)
        if not ok then nearest.phase="review";warn("garrison spawn failed "..nearest.site.id);return true end
        return changed
    end
    return false
end
-- Capture requires real ground presence, not a browser command or flyover.
local territoryCapture={byId={},captured={},hold={},nextPoll=0,nativeReady={},retry={},holdSeconds=20,reported={}}
for _,s in ipairs(territoryMap.sites) do
    territoryCapture.byId[s.id]=s;s.openingOwner=s.owner
end
function territoryCapture.parse(raw,lost)
    local out={}
    if raw=="none" then return out end
    for token in raw:gmatch("[^|]+") do
        local id=tonumber(token)
        local s=id and territoryCapture.byId[id]
        if not s or s.openingOwner=="blue" or tostring(id)~=token or out[id] then return nil end
        local r=garrison.sites[id]
        if r then for i in ipairs(r.units) do if not lost[id..":"..i] then return nil end end end
        out[id]=true
    end
    local parts={}
    for id in pairs(out) do parts[#parts+1]=tostring(id) end
    table.sort(parts)
    if table.concat(parts,"|")~=raw then return nil end
    return out
end
function territoryCapture.wire()
    local parts={}
    for id in pairs(territoryCapture.captured) do parts[#parts+1]=tostring(id) end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function territoryCapture.restore(ids)
    territoryCapture.captured=ids
    for id in pairs(ids) do territoryCapture.byId[id].owner="blue" end
end
function territoryCapture.native(s,side)
    if s.kind~="airbase" then return true end
    local name=garrison.airbases[s.id]
    local b=name and Airbase.getByName(name)
    if not b then return false end
    b:autoCapture(false)
    if b:getCoalition()~=side then b:setCoalition(side) end
    return b:getCoalition()==side
end
function territoryCapture.syncNative(now)
    for _,s in ipairs(territoryMap.sites) do
        if s.kind=="airbase" and s.openingOwner=="red" and not territoryCapture.nativeReady[s.id] and now>=(territoryCapture.retry[s.id] or 0) then
            local side=s.owner=="blue" and BLUE or coalition.side.RED
            local ok,verified=pcall(territoryCapture.native,s,side)
            if ok and verified then territoryCapture.nativeReady[s.id]=true
            else territoryCapture.retry[s.id]=now+60;warn("airbase ownership sync deferred "..s.name) end
            return true
        end
    end
    return false
end
function territoryCapture.ground(side)
    local out={}
    local groups=coalition.getGroups(side,Group.Category.GROUND)
    assert(type(groups)=="table","ground group census unavailable")
    for _,g in pairs(groups) do
        if g:isExist() then
            local units=g:getUnits()
            assert(type(units)=="table","ground unit census unavailable")
            for _,u in pairs(units) do
                if u:isExist() and u:getLife()>0 then
                    local p=u:getPoint()
                    assert(point(p),"invalid ground unit point")
                    if u:getCoalition()==side and not u:inAir() then
                        if side~=coalition.side.RED then out[#out+1]=p
                        elseif not garrison.ammo.groups[g:getName()] then
                            p.redModel=u:getTypeName()
                            out[#out+1]=p
                        end
                    end
                end
            end
        end
    end
    return out
end
function territoryCapture.eligible(s,blue,red)
    return territoryCapture.reason(s,blue,red)=="eligible"
end
-- Why a site cannot be captured yet. A silent refusal is untestable, so the
-- telemetry names the first blocker in the same order the rules apply.
function territoryCapture.reason(s,blue,red)
    if s.owner=="blue" then return nil end
    local r=garrison.sites[s.id]
    if r and (r.phase~="cleared" or garrison.remaining(r)>0) then
        return "garrison="..tostring(r and garrison.remaining(r) or 0)
    end
    if s.kind=="airbase" and not territoryCapture.nativeReady[s.id] then return "native=0" end
    local inside=0
    for _,p in ipairs(blue) do if garrison.inside(s,p) then inside=inside+1 end end
    if inside==0 then return "blue_ground=0" end
    local hostile=0
    for _,p in ipairs(red) do if garrison.inside(s,p) then hostile=hostile+1 end end
    if hostile>0 then return "red_ground="..hostile end
    return "eligible"
end
-- Anchor for ground_manager.py: replaces the inline friendly/hostile check
-- with Fleet.territory.uncontested. Kept so the patch chain still works.
function _uncontested(s,blue,red)
    local friendly=false
    for _,p in ipairs(blue) do if garrison.inside(s,p) then friendly=true;break end end
    if not friendly then return false end
    for _,p in ipairs(red) do if garrison.inside(s,p) then return false end end
    return true
end
function territoryCapture.claim(s)
    if s.kind=="airbase" then
        local ok,verified=pcall(territoryCapture.native,s,BLUE)
        if not ok or not verified then
            territoryCapture.nativeReady[s.id]=nil;warn("capture native transfer uncertain "..s.name);return false
        end
    end
    s.owner="blue";territoryCapture.captured[s.id]=true
    territoryCapture.hold[s.id]=nil;checkpointRequested=true
    if s.marked then pcall(territoryMap.mark,s) end
    log("territory captured "..debugSession.." "..s.id.." "..s.name)
    if trigger and trigger.action and trigger.action.outTextForCoalition then
        pcall(trigger.action.outTextForCoalition,BLUE,"Site captured: "..s.name,15)
    end
    return true
end
function territoryCapture.poll(players,now,mutate)
    if not next(players) then territoryCapture.hold={};territoryCapture.reported={};return false end
    if now<territoryCapture.nextPoll then return false end
    territoryCapture.nextPoll=now+5
    local ok,blue,red=pcall(function()return territoryCapture.ground(BLUE),territoryCapture.ground(coalition.side.RED)end)
    if not ok then territoryCapture.hold={};warn("capture census unavailable");return false end
    territoryCapture.redPoints=red;territoryCapture.redAt=now
    local chosen
    for _,s in ipairs(territoryMap.sites) do
        if territoryCapture.eligible(s,blue,red) then
            local h=territoryCapture.hold[s.id]
            if not h or now-h.last>7 then h={since=now};territoryCapture.hold[s.id]=h end
            h.last=now
            if now-h.since>=territoryCapture.holdSeconds and not chosen then chosen=s end
        else territoryCapture.hold[s.id]=nil end
    end
    -- Report the sites Blue ground troops are standing in and what still blocks
    -- each one. Log a blocker only when it changes, so a live test can read it.
    local armed,ready,oldest=0,0,0
    local changes={}
    for _,s in ipairs(territoryMap.sites) do
        local why=territoryCapture.reason(s,blue,red)
        if why then
            local h=territoryCapture.hold[s.id]
            if h then oldest=math.max(oldest,math.floor(now-h.since)) end
            local inside=false
            for _,p in ipairs(blue) do if garrison.inside(s,p) then inside=true;break end end
            if inside then
                if why=="eligible" then ready=ready+1;territoryCapture.reported[s.id]=nil
                else
                    armed=armed+1
                    if territoryCapture.reported[s.id]~=why then
                        territoryCapture.reported[s.id]=why
                        changes[#changes+1]={id=s.id,why=why}
                    end
                end
            end
        end
    end
    local summary=armed.." "..ready.." "..oldest
    if summary~=territoryCapture.lastReport then
        territoryCapture.lastReport=summary
        log("capture status "..debugSession.." "..armed.." "..ready.." "..oldest)
    end
    for i=1,math.min(#changes,6) do
        log("capture blocked "..debugSession.." "..changes[i].id.." "..changes[i].why)
    end
    if mutate and chosen then return territoryCapture.claim(chosen) end
    return false
end
local outcomes={}
local paid={}
-- Physical airframe orders never use the guaranteed cargo ledger.
local aircraftPending={}
local function aircraftCount()
    local n=0
    for _ in pairs(aircraftPending) do n=n+1 end
    return n
end
local function debugAck(id,state,detail)
    local order=paid[id]
    if order and (state=="rejected" or state=="review") then
        order.reason=detail;state="applied";detail="cargo guaranteed without transport"
    end
    if state~="queued" then outcomes[id]=state;checkpointRequested=true end
    detail=tostring(detail or ""):gsub("[\r\n|]"," "):sub(1,180)
    log("debug ack session="..debugSession.." id="..id.." result="..state.." detail="..detail)
end
-- Four configured DCS warehouse entries. Keep the wire order stable.
local depot={items={"weapons.missiles.AIM_120C","weapons.missiles.AIM_9X","weapons.bombs.GBU_12","weapons.bombs.Mk_82"},mass={160,90,280,250},ready=false,blocked=false,last=-100}
function depot.parse(raw,carrier)
    local a,b,c,d=raw:match("^(%d+):(%d+):(%d+):(%d+)$")
    if not a then return nil end
    local result={tonumber(a),tonumber(b),tonumber(c),tonumber(d)}
    local weight=0
    for i,n in ipairs(result) do
        if n>1000000 then return nil end
        weight=weight+depot.mass[i]*n
    end
    if carrier and weight>(carrier=="C-130" and 18000 or carrier=="IL-76MD" and 40000 or 0) then return nil end
    return result
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        local n=w:getItemCount(item)
        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count")
        stock[i]=n
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        local current=depot.read(w)
        if not depot.ready then
            for i,n in ipairs(depot.desired) do
                if current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch")
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        log("depot "..debugSession.." "..table.concat(current,":"))
    end)
    if not ok then
        depot.blocked=true
        log("depot "..debugSession.." blocked")
        warn("warehouse paused: "..tostring(err))
    end
end
function depot.deliver(b,f,now)
    if not f.cargo then return true end
    if f.checked then return false end
    f.checked=true
    if not depot.ready or depot.blocked then return false end
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        local before=depot.read(w)
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch")
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end

-- A paid manifest belongs to the campaign. Aircraft tracking cannot cancel it.
local function promise(q,now)
    paid[q.id]={id=q.id,kind=q.kind,cargo=q.cargo,due=now+900}
    outcomes[q.id]="applied"
    checkpointRequested=true
end

local function settle(b,order,now,reason,canWrite)
    if order.done then return end
    local before=depot.stock or depot.desired
    local target={}
    if canWrite and depot.ready and not depot.blocked then
        local ok,current=pcall(function() return depot.read(b:getWarehouse()) end)
        if ok then before=current end
    end
    for i,n in ipairs(order.cargo) do target[i]=before[i]+n end
    order.done=true
    local ok,credited=false,false
    if canWrite then ok,credited=pcall(depot.deliver,b,order,now) end
    if not ok or not credited then
        -- Never replay an additive write after an ambiguous result. The next
        -- host restores the absolute post-receipt inventory from this checkpoint.
        depot.stock=target
        depot.blocked=true
        log("depot "..debugSession.." blocked")
        log("cargo recorded for warehouse restore "..order.id)
    end
    outcomes[order.id]="complete"
    checkpointRequested=true
    log("guaranteed delivery "..order.id.." "..reason)
    log("debug flight session="..debugSession.." id="..order.id.." type="..order.kind.." state=complete")
end

local function supplierSlot()
    local used={}
    for _,f in pairs(debugFlights) do
        if not f.finished and f.slot then used[f.slot]=true end
    end
    for _,t in pairs(landingTests.active or {}) do
        if t.slot and t.phase~="complete" and t.phase~="skipped" and t.phase~="cancelled" then used[t.slot]=true end
    end
    local i=1
    while used[i] do i=i+1 end
    return i
end
StasiDebug={}
function StasiDebug.submit(session,id,action,kind,quantity,manifest)
    if session~=debugSession or type(id)~="string" or #id~=32 or not id:match("^[a-f0-9]+$") then return "wrong session" end
    if terminal then return "invalid" end
    if debugSeen[id] then return "duplicate" end
    -- General supplies are campaign points, not a native warehouse payload.
    -- Confirm the purchase immediately; the checkpoint publishes the new build budget.
    if action=="supplies" then
        local n=type(kind)=="string" and tonumber(kind:match("^Supplies%-(%d+)$"))
        if not n or n<1 or n>10000 or quantity~=1 or (manifest and manifest~="") then return "invalid" end
        debugSeen[id]=true
        debugAck(id,"applied","Instant HQ supply purchase")
        outcomes[id]="complete"
        log("debug flight session="..debugSession.." id="..id.." type="..kind.." state=complete")
        return "queued"
    end
    -- Legacy diagnostic fixtures are offline only; use real Market orders.
    if action=="airfield" then return landingTests.control(id,kind,quantity,manifest) end
    if type(kind)~="string" or #kind<1 or #kind>80 or not kind:match("^[%w _/%-%.]+$") or
        type(quantity)~="number" or quantity~=math.floor(quantity) or quantity<1 or quantity>10 or
        (action~="add" and action~="remove" and action~="receipt" and action~="supplier" and action~="aircraft") then return "invalid" end
    if landingTests.reloadPending then
        debugAck(id,"rejected","arrival policy reload pending");return "limit"
    end
    if action=="aircraft" then
        if quantity~=1 or (manifest and manifest~="" and manifest~="batch") then return "invalid" end
        local info=spec(kind)
        if not info or info.mode=="helicopter" then debugAck(id,"rejected","fixed-wing delivery model unavailable");return "limit" end
        if #fleet.records+aircraftCount()>=250 then debugAck(id,"rejected","fleet limit");return "limit" end
    end
    local cargo=nil
    if manifest and manifest~="" and not (action=="aircraft" and manifest=="batch") then
        if action~="supplier" then return "invalid" end

        cargo=depot.parse(manifest,kind)
        if not cargo then return "invalid" end
        if not depot.ready or depot.blocked then debugAck(id,"rejected","warehouse unavailable");return "limit" end
    end
    if debugTotal>=500 then debugAck(id,"rejected","debug command limit");return "limit" end
    debugSeen[id]=true;debugTotal=debugTotal+1
    -- Credits only update campaign records. Native writes stay in publish().
    if action=="add" or action=="receipt" then
        local ok,success,detail=pcall(function()
            if not ready then return false,"campaign not ready" end
            if #fleet.records+quantity+aircraftCount()>250 then return false,"debug fleet limit" end
            if not spec(kind) then return false,"aircraft model unavailable" end
            for i=1,quantity do
                local r,reason=Fleet.credit(fleet,"debug-"..id.."-"..i,kind)
                assert(r,reason)
            end
            return true,(action=="receipt" and "simulated delivery receipt: " or "debug stock added: ")..quantity
        end)
        if not ok then debugAck(id,"review",success);return "review" end
        local state=success and "applied" or "rejected"
        if success then lastReport=-100 end
        debugAck(id,state,detail)
        return state
    end
    debugQueue[#debugQueue+1]={id=id,action=action,kind=kind,quantity=quantity,cargo=cargo,
        batchAt=((action=="aircraft" and manifest=="batch") or cargo) and timer.getTime() or nil}
    if cargo then promise(debugQueue[#debugQueue],timer.getTime()) end
    if action=="aircraft" then
        aircraftPending[id]=true;outcomes[id]="restart";checkpointRequested=true
        if manifest=="batch" then log("debug flight session="..debugSession.." id="..id.." type="..kind.." state=queued") end
    end
    if cargo then log("debug flight session="..debugSession.." id="..id.." type="..kind.." state=queued") end
    debugAck(id,"queued",cargo and "Accepted; collecting compatible arrival orders" or "awaiting mission poll")
    return "queued"
end
local supplierTypes={["C-130"]=true,["C-130J-30"]=true,["C-17A"]=true,["IL-76MD"]=true}
local function flightPoint(p)
    return {x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=155,type="Turning Point",action="Turning Point",
        task={id="ComboTask",params={tasks={}}}}
end
local function flightReport(f,state)
    f.state=state
    if f.slot then log("transport "..debugSession.." "..f.id.." "..f.kind.." "..state) end
    local order=paid[f.id]
    if order then
        if order.done then return end
        if state=="lost" or state=="review" or state=="uncertain_spawn" or state=="complete" then
            order.reason=state
            return
        end
    end
    if state=="complete" or state=="lost" or state=="review" or state=="uncertain_spawn" then
        outcomes[f.id]=state=="uncertain_spawn" and "review" or state
        aircraftPending[f.id]=nil;checkpointRequested=true
    end
    log("debug flight session="..debugSession.." id="..f.id.." type="..f.kind.." state="..state)
end
-- Do not let a ramp refresh claim a taxi destination during an arrival.
local function arrivalActive(b)
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="review" and f.state~="uncertain_spawn" then
            local far=f.resumePoint and distance(f.resumePoint,b:getPoint())>20000^2
            if not ((f.state=="inbound" or f.state=="outbound") and far) then return true end
        end
    end
    return false
end

local function arrivalStand(b,u,f)
    local p,v=u:getPoint(),u:getVelocity()
    if v.x^2+v.z^2>=0.25 then return nil,p,"moving" end
    if not f.runways then
        local ok,list=pcall(b.getRunways,b)
        if not ok or type(list)~="table" or not next(list) then return nil,p,"runway data unavailable" end
        f.runways=list
    end
    for _,r in pairs(f.runways) do
        if not (r.position and r.position.x and r.position.z and r.course and
            r.width and r.width>0 and r.length and r.length>0) then return nil,p,"invalid runway data" end
        local dx,dz=p.x-r.position.x,p.z-r.position.z
        local c,s=math.cos(-r.course),math.sin(-r.course)
        if math.abs(dx*c+dz*s)<=r.length/2+25 and math.abs(dz*c-dx*s)<=r.width/2+15 then
            return nil,p,"runway stop"
        end
    end
    local best,stand=12^2,nil
    for _,t in pairs(b:getParking(false) or {}) do
        if (t.Term_Type==104 or t.Term_Type==72) and t.Term_Index and t.vTerminalPos then
            local d=distance(p,t.vTerminalPos)
            if d<=best then best=d;stand=t.Term_Index end
        end
    end
    if stand then return stand,p,"stand "..stand end
    return nil,p,"off stand"
end

-- Release only our verified display groups, one per safe poll. Never touch
-- player slots, campaign ownership or third-party units.
local function prepareArrival(b,now,q)
    local info=q and spec(q.kind)
    if not info then return false,"arrival model unavailable" end
    if q.action=="aircraft" then return true end
    -- An airborne arrival does not need a parking reservation at departure.
    -- Do not mutate an unverified ramp; the landing handoff still checks it.
    if rampDisabled then log("arrival dispatch without ramp reservation: ramp checks unavailable");return true end
    local _,_,reserved=reserve(b)
    local stand=info.mode=="plane" and (reserved.plane or reserved.large) or reserved.large
    if stand then
        log("arrival reserve stand="..stand.id)
        return true
    end
    -- The old implementation emptied the entire ramp. Release at most one
    -- verified display whose own terminal can actually fit this arrival.
    for _,r in ipairs(fleet.records) do
        local d=r.display
        if d and not r.fault and d.phase=="visible" and r.state=="available" and
            Parking.fits(d.stand,info.mode) and clear(d.stand,info.rad,d.name) then
            log("clearing one compatible display for arrival "..r.id.." stand="..d.stand.id)
            r.homeStand=d.stand.id
            if not retire(r,d,now) then return false,"could not clear arrival stand" end
            return nil
        end
        if d and d.phase=="retiring" and not r.fault then return nil end
    end
    log("arrival dispatch without reserved stand; native ATC and verified handoff will handle congestion")
    return true
end

local compactEnabled=false
-- Direct native landing is the default; the old round trip is a diagnostic option.
local supplierOptions={roundtrip=false,runway="22",directSpeed=false}
supplierOptions.liveries={} -- populated by the host from installed livery folders
-- Plan only simulated transport routes, using live DCS terrain and wind.
-- A deliberately small, versioned, pure policy module. The host extracts
-- only the marked body from the local working tree; the mission owns all
-- native handles, timers, dispatch, persistence and purchase accounting.
local function builtinArrivalModule()
-- STASI_ARRIVAL_MODULE_BEGIN
local M={schema=2,revision="arrival-4",approachSpeed=125,normalRunwayDwell=90,
    earlyDwell=4,diagnosticDwell=20,airframeDwell=20,cargoDwell=10}
function M.plan(b,origin,compact,lowProfile,runwayOverride,preference,learned,height,windAt)
    local bp=b:getPoint()
    local ok,runways=pcall(function()return b:getRunways()end)
    if not ok or type(runways)~="table" then return nil,"runway data unavailable" end
    local wind={x=0,z=0}
    local wok,w=pcall(function()return windAt({x=bp.x,y=bp.y+10,z=bp.z})end)
    if wok and point(w) then wind=w end
    local chosen,best
    preference=runwayOverride or preference
    -- Native landing observations take precedence over the heuristic,
    -- but only in automatic mode and substantially unchanged wind.
    local useLearned=preference=="automatic" and wok and point(w) and learned and
        (wind.x-learned.windX)^2+(wind.z-learned.windZ)^2<=1.5^2
    local source=runwayOverride and "diagnostic" or preference~="automatic" and "manual" or useLearned and "observed" or "wind"
    if preference=="automatic" and not useLearned and math.sqrt(wind.x^2+wind.z^2)<4 then
        preference="22";source="light-wind-default"
    end
    local target=tonumber(preference)
    for _,r in pairs(runways) do
        if point(r.position) and finite(r.position.y) and finite(r.course) and finite(r.length) and r.length>0 then
            for _,sign in ipairs({1,-1}) do
                local x,z=sign*math.cos(-r.course),sign*math.sin(-r.course)
                local headwind=-(wind.x*x+wind.z*z)
                -- Use geometry to pick the matching end even if the
                -- simulator's runway Name is stale or ambiguous.
                local score=headwind
                if useLearned then
                    score=x*learned.x+z*learned.z
                elseif target then
                    local bearing=math.rad(target*10)
                    score=x*math.cos(bearing)+z*math.sin(bearing)
                end
                if not best or score>best+0.0001 then
                    chosen={r=r,x=x,z=z,sign=sign,headwind=headwind};best=score
                end
            end
        end
    end
    if not chosen then return nil,"no valid runway geometry" end
    local r=chosen.r
    local function along(d)
        return {x=r.position.x-chosen.x*(r.length/2+d),z=r.position.z-chosen.z*(r.length/2+d)}
    end
    local function terrain(p)
        local h=height({x=p.x,y=p.z})
        if not finite(h) then error("invalid terrain height") end
        return h
    end
    -- Conservative sampled corridor, not a promise of terrain avoidance
    -- by the native AI, which can turn early or select a different runway.
    local function highest(a,c,buffer)
        local dx,dz=c.x-a.x,c.z-a.z
        local len=math.sqrt(dx*dx+dz*dz)
        local n=math.max(1,math.min(512,math.ceil(len/400)))
        local peak=-1000
        local nx,nz=0,0
        if len>0 then nx,nz=-dz/len,dx/len end
        for i=0,n do
            local t=i/n
            for _,side in ipairs({-1,0,1}) do
                peak=math.max(peak,terrain({x=a.x+dx*t+side*buffer*nx,z=a.z+dz*t+side*buffer*nz}))
            end
        end
        return peak
    end
    -- Distances are measured from the selected runway threshold, not
    -- the airfield reference point. Both profiles use an 8 NM alignment
    -- gate and retain at least 2 NM additional slowdown separation.
    local gateDistance=8*1852
    local gate=along(gateDistance)
    local threshold=along(0)
    -- Search backwards from final alignment. Each new leg is limited by
    -- the NEXT leg's heading, not by the runway heading. In difficult
    -- geometry one extra full-speed waypoint permits a wider smooth turn.
    local nx,nz=-chosen.z,chosen.x
    local function length(a,c)
        return math.sqrt((a.x-c.x)^2+(a.z-c.z)^2)
    end
    local function backVector(h)
        return -chosen.x*math.cos(h)+nx*math.sin(h),-chosen.z*math.cos(h)+nz*math.sin(h)
    end
    local function step(p,h,d)
        local x,z=backVector(h)
        return {x=p.x+x*d,z=p.z+z*d}
    end
    local angles={0,-15,15,-30,30,-45,45}
    local rad=math.pi/180
    local turnCos=math.cos(math.pi/4)
    local bestRoute,bestCost
    local function consider(slow,near,far,h,cost)
        local last=far or near
        local dx,dz=origin.x-last.x,origin.z-last.z
        local d=math.sqrt(dx*dx+dz*dz)
        -- No near-coincident spawn leg. Maintain requested full-speed
        -- cruise before the slowdown waypoint.
        if d<2000 then return end
        local x,z=backVector(h)
        if (dx*x+dz*z)/d<turnCos-0.000001 then return end
        local score=cost+d+(far and 1000 or 0)
        if not bestCost or score<bestCost then
            bestCost=score
            bestRoute={slow=slow,cruise=far and {far,near} or {near}}
        end
    end
    for _,a1 in ipairs(angles) do
        local h1=a1*rad
        -- Keep 4 km of axial separation (>= 2 NM) even with an offset.
        local d1=4000/math.cos(h1)
        local slow=step(gate,h1,d1)
        for _,a2 in ipairs(angles) do
            local h2=h1+a2*rad
            for _,d2 in ipairs({4000,6000,9000,12000}) do
                local near=step(slow,h2,d2)
                local cost=d1+d2
                consider(slow,near,nil,h2,cost)
                for _,a3 in ipairs(angles) do
                    local h3=h2+a3*rad
                    for _,d3 in ipairs({4000,7000,11000}) do
                        consider(slow,near,step(near,h3,d3),h3,cost+d3)
                    end
                end
            end
        end
    end
    if not bestRoute then return nil,"no feeder meets adjacent-turn limit" end
    local slow,cruise=bestRoute.slow,bestRoute.cruise
    local transit=cruise[1]
    -- Work backwards from final approach. Spawn and transit are the
    -- highest planned altitude; descent is requested only after transit.
    local finalPeak=highest(gate,threshold,300)
    -- Fighter ferry flights use a lower simulated profile, with the same
    -- sampled corridor and monotonic altitude constraints as cargo flights.
    local finalHeight=lowProfile and 650 or 1000
    local finalClearance=lowProfile and 300 or 450
    local descentClearance=lowProfile and 350 or 500
    local transitClearance=lowProfile and 400 or 600
    gate.y=math.ceil(math.max(r.position.y+finalHeight,finalPeak+finalClearance,highest(slow,gate,700)+descentClearance)/50)*50
    slow.y=math.ceil(math.max(gate.y,highest(cruise[#cruise],slow,700)+descentClearance)/50)*50
    local nextPoint=slow
    for i=#cruise,1,-1 do
        local p=cruise[i]
        p.y=math.ceil(math.max(nextPoint.y,highest(i>1 and cruise[i-1] or origin,p,1000)+transitClearance)/50)*50
        nextPoint=p
    end
    local start={x=origin.x,y=transit.y,z=origin.z}
    if start.y>7500 then return nil,"terrain profile exceeds supplier altitude bound" end
    local total,previous=0,start
    for _,p in ipairs(cruise) do total=total+length(previous,p);previous=p end
    return {start=start,transit=transit,cruise=cruise,slow=slow,gate=gate,
        distance=total+length(previous,slow)+length(slow,gate)+length(gate,bp),
        heading=math.atan2(transit.z-start.z,transit.x-start.x),
        runway=target and preference or string.format("%.0f deg",math.deg(math.atan2(chosen.z,chosen.x))%360),
        headwind=chosen.headwind,source=source,
        observation={x=chosen.x,z=chosen.z,cx=r.position.x,cz=r.position.z,
            length=r.length,width=finite(r.width) and math.max(0,r.width) or 50,
            windX=wind.x,windZ=wind.z,windValid=wok and point(w)}}
end
function M.onRunway(b,p)
    local ok,rs=pcall(b.getRunways,b)
    if not ok or type(rs)~="table" then return false end
    for _,r in pairs(rs) do
        if r.position and finite(r.course) and finite(r.length) and finite(r.width) and r.length>0 and r.width>0 then
            local dx,dz=p.x-r.position.x,p.z-r.position.z
            local c,s=math.cos(-r.course),math.sin(-r.course)
            if math.abs(dx*c+dz*s)<=r.length/2+25 and math.abs(dz*c-dx*s)<=r.width/2+15 then return true end
        end
    end
    return false
end
function M.approaching(b,p,v)
    if not p or not v or not finite(v.x) or not finite(v.z) or not finite(p.y) then return false end
    local bp=b:getPoint()
    if p.y-bp.y>1800 or p.y-bp.y<0 then return false end
    local ok,rs=pcall(b.getRunways,b)
    if not ok or type(rs)~="table" then return false end
    for _,r in pairs(rs) do
        if r.position and finite(r.course) and finite(r.length) and r.length>0 then
            local dx,dz=p.x-r.position.x,p.z-r.position.z
            local c,s=math.cos(-r.course),math.sin(-r.course)
            local along,across=dx*c+dz*s,dz*c-dx*s
            local inbound=math.abs(along)-r.length/2
            local closing=-(along>=0 and 1 or -1)*(v.x*c+v.z*s)
            if inbound>0 and inbound<=12000 and math.abs(across)<=1200 and closing>=35 and
                inbound/closing<=90 and math.abs(v.z*c-v.x*s)<=closing*0.4 then return true end
        end
    end
    return false
end
return M
-- STASI_ARRIVAL_MODULE_END
end
local arrivalModule=builtinArrivalModule()
local previousArrivalModule
local function arrivalBaseView(b)
    -- Do not expose native Airbase objects to reloadable code.
    return {getPoint=function()return b:getPoint()end,getRunways=function()return b:getRunways()end}
end
function supplierOptions.plan(b,origin,compact,lowProfile,runwayOverride)
    local learned=supplierOptions.learned
    local observation=learned and timer.getTime()-learned.at<=900 and {x=learned.x,z=learned.z,windX=learned.windX,windZ=learned.windZ} or nil
    return arrivalModule.plan(arrivalBaseView(b),origin,compact,lowProfile,runwayOverride,supplierOptions.runway,observation,
        function(p)return land.getHeight(p)end,function(p)return atmosphere.getWind(p)end)
end
function landingTests.moduleStatus()
    log("arrival module "..debugSession.." "..arrivalModule.revision.." "..(landingTests.generation or 0).." "..(previousArrivalModule and "yes" or "no"))
end
-- This is trusted LOCAL developer source, not a general-purpose Lua sandbox.
-- The restricted environment also prevents accidental access to mission globals.
function landingTests.compileModule(source)
    if type(source)~="string" or #source==0 or #source>16384 or source:byte(1)==27 then return nil,"Invalid module source" end
    if type(loadstring)~="function" or type(setfenv)~="function" then return nil,"Lua reload APIs unavailable" end
    local fn,err=loadstring(source,"@stasi-arrival-module")
    if not fn then return nil,err end
    local function shallow(t)local out={};for k,v in pairs(t) do out[k]=v end;return out end
    setfenv(fn,{math=shallow(math),string=shallow(string),table=shallow(table),pairs=pairs,ipairs=ipairs,
        type=type,tonumber=tonumber,tostring=tostring,pcall=pcall,error=error,assert=assert,finite=finite,point=point})
    local ok,m=pcall(fn)
    if not ok then return nil,m end
    if type(m)~="table" or m.schema~=2 or type(m.revision)~="string" or #m.revision>48 or not m.revision:match("^[%w_.%-]+$") or
        type(m.plan)~="function" or type(m.onRunway)~="function" or type(m.approaching)~="function" then return nil,"Module ABI mismatch" end
    local bounds={approachSpeed={60,180},normalRunwayDwell={4,600},earlyDwell={4,60},diagnosticDwell={4,180},
        airframeDwell={4,180},cargoDwell={4,180}}
    for key,range in pairs(bounds) do
        if not finite(m[key]) or m[key]<range[1] or m[key]>range[2] then return nil,"Invalid policy setting "..key end
    end
    -- Verify both runway ends and the minimum approach distances before
    -- switching the one live reference. No simulator APIs in the self-test.
    local mock={getPoint=function()return {x=0,y=800,z=0}end,
        getRunways=function()return {{position={x=0,y=800,z=0},course=0,length=2500,width=50}}end}
    local function height()return 800 end
    local function wind()return {x=0,y=0,z=0}end
    local tested,why=pcall(function()
        for _,pref in ipairs({"04","22"}) do
            local p=assert(m.plan(mock,{x=-40000,y=3800,z=-64000},false,true,pref,"automatic",nil,height,wind))
            assert(p.runway==pref and point(p.start) and point(p.transit) and point(p.slow) and point(p.gate))
            assert(finite(p.start.y) and finite(p.transit.y) and finite(p.slow.y) and finite(p.gate.y))
            assert(p.start.y>=p.transit.y and p.transit.y>=p.slow.y and p.slow.y>=p.gate.y)
            local direction=pref=="04" and 1 or -1
            assert(-direction*p.gate.x-1250>=8*1852-0.001 and direction*(p.gate.x-p.slow.x)>=2*1852)
            assert(finite(p.distance) and p.distance>0 and finite(p.heading))
            assert(type(p.cruise)=="table" and #p.cruise>=1 and #p.cruise<=2 and p.cruise[1]==p.transit)
            local path={p.start}
            for _,wp in ipairs(p.cruise) do path[#path+1]=wp end
            path[#path+1]=p.slow;path[#path+1]=p.gate
            path[#path+1]={x=-direction*1250,y=800,z=0}
            for i=2,#path do
                assert(finite(path[i].y) and path[i-1].y>=path[i].y)
                if i<#path then
                    local a,c,d=path[i-1],path[i],path[i+1]
                    local ax,az=c.x-a.x,c.z-a.z
                    local bx,bz=d.x-c.x,d.z-c.z
                    local len=math.sqrt((ax*ax+az*az)*(bx*bx+bz*bz))
                    assert(len>0 and (ax*bx+az*bz)/len>=math.cos(math.pi/4)-0.00001)
                end
            end
        end
        assert(m.onRunway(mock,{x=0,y=800,z=0})==true and m.onRunway(mock,{x=0,y=800,z=400})==false)
        assert(m.approaching(mock,{x=-7000,y=1000,z=0},{x=100,z=0})==true)
        assert(m.approaching(mock,{x=-7000,y=1000,z=0},{x=-100,z=0})==false)
    end)
    if not tested then return nil,"Module self-test: "..tostring(why) end
    return m
end
function landingTests.applyReload()
    local request=landingTests.reloadPending
    if not request then return false end
    landingTests.reloadPending=nil
    local ok,m,why
    if request.kind=="Rollback" then
        ok=true;m=previousArrivalModule;why="No previous module"
    else
        ok,m,why=pcall(landingTests.compileModule,request.source)
    end
    if not ok or not m then
        landingTests.ack(request.id,"rejected",ok and why or m)
        return true
    end
    previousArrivalModule=arrivalModule
    arrivalModule=m
    landingTests.generation=(landingTests.generation or 0)+1
    landingTests.moduleStatus()
    landingTests.ack(request.id,"applied","Arrival module "..arrivalModule.revision.." active; generation "..landingTests.generation)
    return true
end
-- Learn only from a verified native landing on the expected runway
-- geometry, with sufficient rolling speed and alignment. Do not infer
-- direction from taxiing, an overflight or a parking position.
-- A runway direction is a direction of travel, not the side of the field.
-- Identify the actual rolling direction independently of the assigned route.
function landingTests.runwayLabel(x,z)
    return x*math.cos(math.rad(40))+z*math.sin(math.rad(40))>=0 and "04" or "22"
end
function landingTests.detectDirection(b,p,v)
    if not b or not point(p) or not point(v) or not finite(p.y) then return nil end
    local speed=math.sqrt(v.x*v.x+v.z*v.z)
    if speed<25 then return nil end
    local ok,rs=pcall(b.getRunways,b)
    if not ok or type(rs)~="table" then return nil end
    local chosen,best
    for _,r in pairs(rs) do
        if point(r.position) and finite(r.position.y) and finite(r.course) and finite(r.length) and finite(r.width) and r.length>0 and r.width>0 then
            local x,z=math.cos(-r.course),math.sin(-r.course)
            local dx,dz=p.x-r.position.x,p.z-r.position.z
            local cross=math.abs(-dx*z+dz*x)
            local alignment=(v.x*x+v.z*z)/speed
            if math.abs(dx*x+dz*z)<=r.length/2+150 and cross<=r.width/2+35 and
                math.abs(p.y-r.position.y)<=30 and math.abs(alignment)>=0.90 and (not best or cross<best) then
                local sign=alignment>=0 and 1 or -1
                chosen={x=x*sign,z=z*sign};best=cross
            end
        end
    end
    if not chosen then return nil end
    chosen.label=landingTests.runwayLabel(chosen.x,chosen.z)
    return chosen
end
function landingTests.recordDirection(b,row,name,kind,planned,p,v,source)
    if row.runwayObserved then return false end
    local r=landingTests.detectDirection(b,p,v)
    if not r then return false end
    local now=timer.getTime()
    row.runwayObserved=true;row.actualRunway=r.label
    local bp=b:getPoint()
    local ok,w=pcall(function()return atmosphere.getWind({x=bp.x,y=bp.y+10,z=bp.z})end)
    if ok and point(w) then
        supplierOptions.learned={x=r.x,z=r.z,windX=w.x,windZ=w.z,at=now,label=r.label}
    end
    landingTests.runwayCounts[r.label]=landingTests.runwayCounts[r.label]+1
    local history=landingTests.runwayHistory
    history[#history+1]={at=math.floor(now),name=name,kind=kind,planned=planned or "-",actual=r.label,source=source}
    if #history>20 then table.remove(history,1) end
    log("runway touchdown "..name.." planned="..tostring(planned).." actual="..r.label.." source="..source)
    return true
end
function supplierOptions.observeRunway(f,pos,velocity,b,source)
    return landingTests.recordDirection(b or base(),f,f.unitName or f.name,f.kind,f.plannedRunway,pos,velocity,source or "rollout")
end
function landingTests.currentDirection(b,now)
    local r=supplierOptions.learned
    if not r or now-r.at>900 then return nil end
    local bp=b:getPoint()
    local ok,w=pcall(function()return atmosphere.getWind({x=bp.x,y=bp.y+10,z=bp.z})end)
    if not ok or not point(w) or (w.x-r.windX)^2+(w.z-r.windZ)^2>1.5^2 then return nil end
    return r.label
end
function landingTests.runwayReport(b,now)
    local rows={}
    for _,r in ipairs(landingTests.runwayHistory) do
        rows[#rows+1]=table.concat({r.at,r.name,r.kind,r.planned,r.actual,r.source},":")
    end
    log("runway manifest "..debugSession.." "..(landingTests.currentDirection(b,now) or "-").." "..(landingTests.realign and "on" or "off").." "..
        landingTests.runwayCounts["04"].." "..landingTests.runwayCounts["22"].." "..landingTests.realigned.." "..(#rows>0 and table.concat(rows,"|") or "-"))
end
-- Optional simulator-only experiment. Access only an observed, settled
-- inbound group, once, on its first ordinary route leg. keep=false
-- returns speed selection to the native route at the next waypoint.
function supplierOptions.applyDirectSpeed(f,g,pos,safe,busy)
    if not f.directSpeed or f.directAttempt or not safe or busy or f.state~="inbound" or
        f.landed or f.touched or f.touchAtBase or f.airAfterTouch then return false end
    local a,c=f.directStart,f.directEnd
    if not a or not c then return false end
    local dx,dz=c.x-a.x,c.z-a.z
    local d2=dx*dx+dz*dz
    -- Reject passed waypoints and the late part of the leg.
    if d2<=0 then return false end
    local t=((pos.x-a.x)*dx+(pos.z-a.z)*dz)/d2
    if t<0 or t>=0.70 then return false end
    f.directAttempt=true
    log("BEFORE experimental supplier setSpeed "..f.name)
    local ok,err=pcall(function()
        local controller=assert(g:getController(),"controller unavailable")
        controller:setSpeed(f.directSpeed,false)
    end)
    log("AFTER experimental supplier setSpeed "..f.name.." ok="..tostring(ok))
    if not ok then warn("experimental supplier speed: "..tostring(err)) end
    return true
end
-- Cinematic game effects only; no threat simulation.
local visualArrivalFlares=true
-- MOOSE landing options are native DCS option 36: 0 straight-in, 1 pair.
-- Use a waypoint action rather than touching a freshly spawned controller.
function landingTests.option(wp,value)
    local tasks=wp.task.params.tasks
    tasks[#tasks+1]={enabled=true,auto=false,id="WrappedAction",number=#tasks+1,
        params={action={id="Option",params={name=36,value=value}}}}
end
landingTests.cases={
    {label="Single F-16 straight-in",types={"F-16C_50"},mode=0},
    {label="Two F-16s",types={"F-16C_50","F-16C_50"},mode=1},
    {label="F-16 + F/A-18",types={"F-16C_50","FA-18C_hornet"},mode=1},
    {label="F-16 + MiG-29",types={"F-16C_50","MiG-29A"},mode=1},
    {label="Four mixed fighters",types={"F-16C_50","FA-18C_hornet","MiG-29A","F-15C"},mode=1},
    {label="Two C-130J-30s",types={"C-130J-30","C-130J-30"},mode=1,transport=true},
    {label="Two C-130s",types={"C-130","C-130"},mode=1,transport=true},
    {label="Two IL-76MDs",types={"IL-76MD","IL-76MD"},mode=1,transport=true},
    {label="Two C-17As",types={"C-17A","C-17A"},mode=1,transport=true}
}
landingTests.fighterCount=5
landingTests.transportCases={PairC130J=6,PairC130=7,PairIL76=8,PairC17=9}
function landingTests.say(s)
    log("landing test "..s)
    -- Diagnostics are reported through Commander and the mission log.
end
function landingTests.spawn(b,q,now,data,plan)
    local case=q.testCase
    if not plan then return false,"runway planner unavailable" end
    local leader=data.units[1]
    local units,expected={},{}
    local speed=leader.speed
    landingTests.serial=landingTests.serial+1
    local name=string.format("Stasi Landing Test %03d",landingTests.serial)
    for i,kind in ipairs(case.types) do
        local info=spec(kind)
        if not info or (info.mode~="plane" and not (case.transport and info.mode=="large")) then return false,"model unavailable: "..kind end
        local d=info.desc or {}
        local v=tonumber(d.speedMax0)
        if not v or not finite(v) or v<=0 then v=tonumber(d.speedMax) end
        if v and finite(v) and v>0 then speed=math.min(speed,v) end
        local u={}
        for k,x in pairs(leader) do u[k]=x end
        u.name=name.." "..i;u.type=kind
        -- Separate spawn positions; DCS controls actual formation.
        local offset=(i-1)*(case.transport and math.max(200,2*info.rad+100) or 100)
        u.x=leader.x-math.sin(leader.heading)*offset
        u.y=leader.y+math.cos(leader.heading)*offset
        local surface=land.getSurfaceType({x=u.x,y=u.y})
        if case.transport and i>1 and surface~=2 and surface~=3 then
            -- Try the other side before declining an unsafe coastal spawn.
            u.x=leader.x+math.sin(leader.heading)*offset
            u.y=leader.y-math.cos(leader.heading)*offset
            surface=land.getSurfaceType({x=u.x,y=u.y})
        end
        if surface~=2 and surface~=3 then return false,"test spawn is not offshore" end
        local flight=q.testIndex or 5
        u.callsign={1,flight,i,name="Enfield"..flight..i}
        u.onboard_num=string.format("%03d",flight*10+i)
        u.payload={pylons={},fuel=math.min(18000,tonumber(d.fuelMassMax) or 18000),flare=0,chaff=0,gun=0}
        local skins=supplierOptions.liveries[kind:lower()]
        u.livery_id=skins and skins[1] or nil
        units[i]=u;expected[u.name]={kind=kind,index=i}
    end
    for _,u in ipairs(units) do u.speed=speed end
    for _,wp in ipairs(data.route.points) do
        if wp.type=="Turning Point" then wp.speed=math.min(wp.speed,speed) end
    end
    data.name=name;data.units=units
    landingTests.active=landingTests.active or {}
    local t={name=name,expected=expected,count=#units,started=now,case=case,
        deadline=now+3600,phase="inbound",slot=q.offshoreSlot,plannedRunway=landingTests.runwayLabel(plan.observation.x,plan.observation.z),speed=speed,lowProfile=not case.transport,mode=case.mode}
    landingTests.active[q.testIndex or 5]=t
    landingTests.say("BEFORE addGroup "..name.." "..table.concat(case.types,","))
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,data)
    if not ok or not g then
        t.phase="review"
        landingTests.say("Spawn uncertain; restart before further tests.")
        return false,"uncertain test spawn"
    end
    landingTests.say("AFTER addGroup "..name.."; waiting for verified native aircraft")
    return true,"test dispatched"
end
-- A complete bounded snapshot is emitted repeatedly, so the browser
-- can reconnect without reconstructing individual historical events.
function landingTests.publish()
    local rows={}
    local groups=landingTests.active or landingTests.results or {}
    local state=landingTests.cancelling and "clearing" or landingTests.active and "running" or landingTests.cancelled and "cancelled" or landingTests.run and "complete" or "idle"
    for i,case in ipairs(landingTests.cases) do
        local t=groups[i]
        local phase=t and t.phase or (landingTests.active and "queued" or "idle")
        local verified,times,approx=0,{},false
        for _,u in pairs(t and t.expected or {}) do
            if u.id then verified=verified+1 end
            if u.touch then times[#times+1]=u.touch;approx=approx or not u.runwayEvent end
        end
        table.sort(times)
        local gaps={}
        for j=2,#times do gaps[#gaps+1]=string.format("%.1f",times[j]-times[j-1]) end
        if phase=="review" and landingTests.active and not landingTests.cancelling then state="review" end
        rows[i]=table.concat({phase,verified,#times,#case.types,#gaps>0 and table.concat(gaps,",") or "-",approx and 1 or 0},":")
    end
    log("landing suite "..debugSession.." "..(landingTests.run or "-").." "..state.." "..table.concat(rows,"|"))
end
function landingTests.event(e,name,touch,death)
    local t,u
    for _,row in pairs(landingTests.active or {}) do
        if row.expected and row.expected[name] then t=row;u=row.expected[name];break end
    end
    if not u then return false end
    if landingTests.cancelling or t.phase~="inbound" then return true end
    if death then
        t.phase="review";landingTests.say(name.." lost; restart before further tests.")
        return true
    end
    local ok,place=pcall(function()return e.place:getName()end)
    if ok and place=="Rayak" then
        if not u.runwayObserved and e.initiator then
            pcall(function()
                local id=e.initiator:getID()
                if (not u.id or u.id==id) and not e.initiator:getPlayerName() then
                    landingTests.recordDirection(base(),u,name,u.kind,t.plannedRunway,e.initiator:getPoint(),e.initiator:getVelocity(),touch and "touch" or "land")
                end
            end)
        end
        if (touch and not u.runwayEvent) or not u.touch then
            u.touch=timer.getTime()
            u.runwayEvent=not not touch
            landingTests.say(name.." "..(touch and "runway touch" or "land").." event at +"..string.format("%.1f",u.touch-t.started).." s")
        end
    end
    return true
end
-- Find the closest sampled open Mediterranean water to the airbase.
-- The old known offshore point is a connectivity seed, not a spawn target.
-- Cache the bounded terrain scan and reserve distinct horizontal slots.
function supplierOptions.offshoreOrigin(b,slot)
    local bp=b:getPoint()
    local seed=coord.LLtoLO(33.90,35.30,3800)
    -- Coastal HQs need room for the slowdown leg and the 8 NM final gate.
    -- Select the closest verified open water to the theatre's arrival area.
    local arrivalArea=supplierOptions.arrivalArea
    local function rank(p)
        if not arrivalArea then return p.d2 end
        return (p.x-bp.x-arrivalArea.x)^2+(p.z-bp.z-arrivalArea.z)^2
    end
    local function water(x,z)
        return land.getSurfaceType({x=x,y=z})==3
    end
    if not point(seed) or not water(seed.x,seed.z) then return nil,"Mediterranean seed unavailable" end
    local cache=supplierOptions.offshoreCache
    if not cache or cache.x~=bp.x or cache.z~=bp.z then
        local extent=math.min(100000,math.sqrt(distance(bp,seed))+20000)
        local n=math.ceil(extent/2000)
        cache={x=bp.x,z=bp.z,slots={},grid={},wet={}}
        for ix=-n,n do
            for iz=-n,n do
                local dx,dz=ix*2000,iz*2000
                local d2=dx*dx+dz*dz
                if d2>=2000^2 and d2<=extent^2 then
                    cache.grid[#cache.grid+1]={x=bp.x+dx,z=bp.z+dz,d2=d2}
                end
            end
        end
        table.sort(cache.grid,function(a,c)
            if rank(a)~=rank(c) then return rank(a)<rank(c) end
            if a.x~=c.x then return a.x<c.x end
            return a.z<c.z
        end)
        supplierOptions.offshoreCache=cache
    end
    local function separated(p)
        for _,other in ipairs(cache.slots) do if distance(p,other)<2000^2 then return false end end
        return true
    end
    local function openSea(p)
        if not water(p.x,p.z) then return false end
        -- Buffer for a four-aircraft formation and shoreline sampling.
        for i=0,7 do
            local h=i*math.pi/4
            if not water(p.x+500*math.cos(h),p.z+500*math.sin(h)) then return false end
        end
        -- Reject lakes and isolated coastal pockets: a sampled all-water
        -- connection to the known offshore seed is deliberately conservative.
        local n=math.max(1,math.ceil(math.sqrt(distance(p,seed))/1000))
        for i=1,n do
            local t=i/n
            if not water(p.x+(seed.x-p.x)*t,p.z+(seed.z-p.z)*t) then return false end
        end
        return true
    end
    while #cache.slots<slot do
        local coarse
        for i,p in ipairs(cache.grid) do
            if separated(p) then
                if cache.wet[i]==nil then cache.wet[i]=openSea(p) end
                if cache.wet[i] then coarse=p;break end
            end
        end
        if not coarse then return nil,"no separated open-ocean spawn slot" end
        local best={x=coarse.x,z=coarse.z,d2=coarse.d2}
        -- Refine the nearest coarse point on a 250 m grid. Only candidates
        -- closer to the base can replace it; keep the same water safeguards.
        for ix=-8,8 do
            for iz=-8,8 do
                local p={x=coarse.x+ix*250,z=coarse.z+iz*250}
                p.d2=distance(p,bp)
                if p.d2>=2000^2 and rank(p)<rank(best) and separated(p) and openSea(p) then best=p end
            end
        end
        cache.slots[#cache.slots+1]=best
        log(string.format("offshore slot %d x=%.0f z=%.0f range=%.1fkm",#cache.slots,best.x,best.z,math.sqrt(best.d2)/1000))
    end
    local p=cache.slots[slot]
    if not openSea(p) then return nil,"cached ocean slot no longer verified" end
    return {x=p.x,y=3800,z=p.z}
end
-- Purchased ferries are assembled only before spawning. DCS does not
-- provide a safe live merge of existing native air groups. Keep each order ID
-- and member identity independent, even while sharing the same route.
supplierOptions.batchWindow=30
supplierOptions.batchLimit=4
function supplierOptions.transitSpeed(info)
    local d=info.desc or {}
    local v=tonumber(d.speedMax0)
    if not v or not finite(v) or v<=0 then v=tonumber(d.speedMax) end
    return v and finite(v) and v>0 and v or 155
end
function supplierOptions.isTransport(q)
    local info=spec(q.kind)
    return q.action=="supplier" or supplierTypes[q.kind] or (info and info.mode=="large")
end
function supplierOptions.groupLimit(q)
    -- Each bought plane needs an independent route to retire on touchdown.
    -- Deleting one member of a shared group can strand the other aircraft.
    if q.action=="aircraft" then return 1 end
    return supplierOptions.isTransport(q) and 2 or supplierOptions.batchLimit
end
function supplierOptions.compatibleFerry(a,c)
    if a==c or a.action~=c.action or (a.action~="aircraft" and a.action~="supplier") or not a.batchAt or not c.batchAt or
        a.resumePoint or c.resumePoint or math.abs(a.batchAt-c.batchAt)>supplierOptions.batchWindow then return false end
    local x,y=spec(a.kind),spec(c.kind)
    if not x or not y or x.mode~=y.mode or x.mode=="helicopter" then return false end
    -- Cargo pairs must be matching carriers, with independent manifests.
    -- Purchased transports also pair only with the same model.
    if a.action=="supplier" and (not a.cargo or not c.cargo) then return false end
    if supplierOptions.isTransport(a) or supplierOptions.isTransport(c) then return a.kind==c.kind end
    if a.kind==c.kind then return true end
    if x.mode~="plane" then return false end
    local u,v=supplierOptions.transitSpeed(x),supplierOptions.transitSpeed(y)
    return math.min(u,v)>=0.75*math.max(u,v)
end
function supplierOptions.collectFerries(q)
    local batch={}
    if q.batchAt and not q.resumePoint then
        for _,c in ipairs(debugQueue) do
            if #batch>=supplierOptions.groupLimit(q)-1 then break end
            if supplierOptions.compatibleFerry(q,c) then
                local fits=true
                for _,other in ipairs(batch) do
                    if not supplierOptions.compatibleFerry(other,c) then fits=false;break end
                end
                if fits then batch[#batch+1]=c end
            end
        end
    end
    return batch
end
function supplierOptions.flightUnit(g,f)
    if not g or not g:isExist() then return nil end
    if not f.grouped then return g:getUnit(1) end
    -- Unit indexes may shift after individual retirement; resolve by name.
    for _,u in pairs(g:getUnits() or {}) do
        if u:isExist() and u:getName()==f.unitName then return u end
    end
end
function supplierOptions.followingArrival(f,b,now)
    for _,other in pairs(debugFlights) do
        if other~=f and not other.finished and other.state=="inbound" and
            not other.touched and other.unitId and other.resumePoint and other.positionAt and now-other.positionAt<=8 and
            (other.name==f.name or (f.plannedRunway and other.plannedRunway==f.plannedRunway)) then
            if other.nearApproach or (other.name==f.name and distance(other.resumePoint,b:getPoint())<=25000^2) then return true end
        end
    end
    return false
end
local function startSupplier(b,q,now)
    local delivery=q.action=="aircraft"
    if q.quantity~=1 or (not delivery and not supplierTypes[q.kind]) then return false,"invalid supplier type" end
    local info=spec(q.kind)
    if not info or info.mode=="helicopter" then return false,"fixed-wing model unavailable" end
    local slot=supplierSlot()
    q.offshoreSlot=slot
    debugFlightSerial=debugFlightSerial+1
    local bp=b:getPoint()
    local origin,why=supplierOptions.offshoreOrigin(b,slot)
    if not origin then return false,why end
    local start=origin
    -- Ask for fast transit using the low-altitude simulator descriptor.
    -- Native DCS remains responsible for the actual flight envelope.
    local speed=supplierOptions.transitSpeed(info)
    local spawnSpeed=speed
    local candidate=q.resumePoint
    if candidate then
        -- Only resume an observed airborne transport in the arrival region.
        local dist2=(candidate.x-bp.x)^2+(candidate.z-bp.z)^2
        if dist2>=12000^2 and dist2<=95000^2 and candidate.y<=7500 and
           candidate.y>=land.getHeight({x=candidate.x,y=candidate.z})+750 then
            start=candidate
            log("resuming supplier "..q.id)
        else
            log("supplier "..q.id.." position unsuitable; restarting offshore")
        end
    end
    local plan
    local lowProfile=delivery and info.mode=="plane" and not supplierTypes[q.kind] and not (q.testCase and q.testCase.transport)
    do
        -- Both normal and diagnostic arrivals default to runway 22.
        -- Live controls can select 04 or observed automatic routing.
        local pok,p,why=pcall(supplierOptions.plan,b,start,compactEnabled,lowProfile,q.testCase and landingTests.runway or nil)
        if pok and p then
            plan=p;start=p.start
            -- A new spawned instance starts at the computed route ceiling.
            origin={x=origin.x,y=start.y,z=origin.z}
        else
            log("supplier planner unavailable "..tostring(pok and why or p))
            -- Do not silently bypass the new adjacent-turn or terrain
            -- requirements when runway geometry exists but a route fails.
            local rok,rs=pcall(b.getRunways,b)
            if rok and type(rs)=="table" and next(rs) then return false,"no verified arrival route" end
        end
    end
    local dx,dz=bp.x-start.x,bp.z-start.z
    local length=math.sqrt(dx*dx+dz*dz)
    local heading=math.atan2(dz,dx)
    if plan then length=plan.distance;heading=plan.heading end
    local approach={x=bp.x-28000*dx/length,y=bp.y+2350,z=bp.z-28000*dz/length}
    approach.y=math.max(approach.y,land.getHeight({x=approach.x,y=approach.z})+1100)
    -- Compact game approach. DCS chooses runway, final circuit and touchdown.
    local compact=false
    if not plan and compactEnabled and length>20000 then
        local gate={x=bp.x-16000*dx/length,z=bp.z-16000*dz/length}
        local terrain=land.getHeight({x=gate.x,y=gate.z})
        gate.y=math.max(bp.y+1700,terrain+1100)
        if gate.y<=start.y and gate.y<=bp.y+2400 then
            approach=gate;compact=true
        end
    end
    -- Human-readable map labels, unique across concurrent and retired flights.
    local companies={"Wing It Express","Cargo Go Go","Freight Expectations",
        "Airmail and Error","Sky Parcel Express","Overnight-ish Air",
        "Load and Behold","Flying Cart Logistics"}
    local company=delivery and "Stasi Ferry" or companies[(debugFlightSerial-1)%#companies+1]
    local unitName=string.format("%s %03d",company,debugFlightSerial)
    local name=unitName.." Flight"
    -- DCS overhead labels use the AI pilot callsign, not the unit name.
    -- Use a native callsign and tail number; retain the company in group/unit names.
    local calls={"Enfield","Springfield","Uzi","Colt","Dodge","Ford","Chevy","Pontiac"}
    local call=math.floor((debugFlightSerial-1)/9)%#calls+1
    local flight=(debugFlightSerial-1)%9+1
    local callsign={call,flight,1,name=calls[call]..flight.."1"}
    local skins=supplierOptions.liveries[q.kind:lower()]
    local livery=skins and #skins>0 and skins[(debugFlightSerial-1)%#skins+1] or nil
    log("arrival livery "..unitName..": "..(livery or "default"))
    local first=flightPoint(start);first.speed=speed
    first.speed_locked=true;first.ETA=0;first.ETA_locked=true
    -- Give the native route its starting time reference and explicitly lock
    -- cruise/approach speed, never the native landing point.
    for n,cmd in ipairs({"SetImmortal","SetInvisible","SetUnlimitedFuel"}) do
        first.task.params.tasks[n]={enabled=true,auto=false,id="WrappedAction",number=n,params={action={id=cmd,params={value=true}}}}
    end
    local stop=flightPoint(bp);stop.type="Land";stop.action="Landing";stop.airdromeId=b:getID();stop.speed=85
    stop.speed_locked=false;stop.ETA_locked=false
    local gate=flightPoint(approach)
    local slowdown
    local route=compact and {first,gate,stop} or {first,stop}
    if plan then
        route={first}
        for _,p in ipairs(plan.cruise) do
            local transit=flightPoint(p)
            transit.speed=speed;transit.speed_locked=true;transit.ETA_locked=false
            route[#route+1]=transit
        end
        slowdown=flightPoint(plan.slow)
        gate=flightPoint(plan.gate)
        route[#route+1]=slowdown;route[#route+1]=gate;route[#route+1]=stop
        log(string.format("supplier planned runway %s source=%s heading=%.0f profile=%s headwind=%.1f ceiling=%.0f gate=%.0f",
            plan.runway,plan.source,math.deg(math.atan2(plan.observation.z,plan.observation.x))%360,
            lowProfile and "fighter" or "standard",plan.headwind,start.y,plan.gate.y))
    end
    -- A short, lower offshore visual segment is opt-in through the existing
    -- compact approach switch. Preserve the terrain-checked inland route.
    if not plan and compactEnabled and start==origin then
        local low={x=origin.x,y=450,z=origin.z}
        local water=land.getSurfaceType({x=low.x,y=low.z})
        local safeLow=(water==2 or water==3) and route[2]==gate
        -- The lower visual start is abandoned if sampled terrain is too high.
        -- Do not change the stock AI landing task or the fallback route.
        if safeLow then
            for i=1,64 do
                local t=i/64
                local x,z=low.x+(approach.x-low.x)*t,low.z+(approach.z-low.z)*t
                if low.y+(approach.y-low.y)*t < land.getHeight({x=x,y=z})+300 then safeLow=false;break end
            end
        end
        if safeLow then first.alt=low.y;start=low;log("cinematic low offshore start") end
    end
    -- DCS applies a locked waypoint speed on the incoming leg. Keep the
    -- slowdown waypoint at transit speed; only the gate requests approach
    -- speed, so braking is requested after the slowdown waypoint. DCS owns
    -- actual braking, touchdown and runway occupancy.
    for _,wp in ipairs(route) do
        if wp.type=="Turning Point" then
            wp.speed=(plan and wp==gate) and math.min(arrivalModule.approachSpeed,speed) or speed
            wp.speed_locked=true
            if wp~=first then wp.ETA_locked=false end
        end
    end
    if q.testCase then landingTests.option(first,q.testCase.mode) end
    local roundtrip=q.cargo and supplierOptions.roundtrip
    if roundtrip then
        stop.type="LandReFuAr";stop.action="LandingReFuAr";stop.timeReFuAr=2
        route[#route+1]=flightPoint(origin)
    end
    if plan then
        log(string.format("supplier final alignment and slowdown %s: gateSpeed=%.1f slowSpeed=%.1f points=%d gateNM=%.2f",name,gate.speed,slowdown.speed,#route,math.sqrt((plan.gate.x-plan.observation.cx)^2+(plan.gate.z-plan.observation.cz)^2)/1852-plan.observation.length/(2*1852)))
    end
    log("supplier approach "..(plan and "terrain planned" or compact and "compact" or "standard").." landing="..stop.type.." transit="..string.format("%.1f",speed).." m/s spawn="..string.format("%.1f",spawnSpeed).." callsign="..callsign.name)
    local groupData={
        name=name,task="Transport",route={routeRelativeTOT=true,points=route},units={{name=unitName,type=q.kind,livery_id=livery,
        x=start.x,y=start.z,alt=start.y,speed=spawnSpeed,heading=heading,psi=-heading,skill="High",
        callsign=callsign,onboard_num=string.format("%03d",(debugFlightSerial-1)%999+1),
        payload={pylons={},fuel=math.min(18000,tonumber(info.desc and info.desc.fuelMassMax) or 18000),flare=0,chaff=0,gun=0}}}}
    if q.testCase then return landingTests.spawn(b,q,now,groupData,plan) end
    local orders={q}
    if not delivery and plan and not candidate and q.batchOrders then
        -- Keep unplaceable members queued. Check both sides of the leader.
        local leader=groupData.units[1]
        local used={}
        for _,c in ipairs(q.batchOrders) do
            local ci=spec(c.kind)
            if ci then
                local separation=supplierOptions.isTransport(q) and math.max(200,info.rad+ci.rad+100) or 120
                for _,offset in ipairs({separation,-separation,2*separation,-2*separation,3*separation,-3*separation}) do
                    if not used[offset] then
                        local x,z=leader.x-math.sin(heading)*offset,leader.y+math.cos(heading)*offset
                        local surface=land.getSurfaceType({x=x,y=z})
                        if surface==2 or surface==3 then
                            used[offset]=true
                            local i=#orders+1
                            local u={}
                            for k,v in pairs(leader) do u[k]=v end
                            u.name=unitName.." Wing "..i;u.type=c.kind;u.x=x;u.y=z
                            u.callsign={call,flight,i,name=calls[call]..flight..i}
                            u.onboard_num=string.format("%03d",(debugFlightSerial*4+i)%1000)
                            local cd=ci.desc or {}
                            u.payload={pylons={},fuel=math.min(18000,tonumber(cd.fuelMassMax) or 18000),flare=0,chaff=0,gun=0}
                            local cs=supplierOptions.liveries[c.kind:lower()]
                            u.livery_id=cs and #cs>0 and cs[(debugFlightSerial+i-2)%#cs+1] or nil
                            speed=math.min(speed,supplierOptions.transitSpeed(ci))
                            groupData.units[i]=u;orders[i]=c
                            break
                        end
                    end
                end
            end
        end
        for _,u in ipairs(groupData.units) do u.speed=speed end
        for _,wp in ipairs(route) do
            if wp.type=="Turning Point" then wp.speed=math.min(wp.speed,speed) end
        end
    end
    local grouped=#orders>1
    -- Native DCS option 36: pair for formations, straight-in for singles.
    local landingMode=grouped and 1 or (landingTests.straightIn and 0 or nil)
    if landingMode~=nil then landingTests.option(first,landingMode) end
    local records={}
    q.dispatchedOrders=orders
    for i,order in ipairs(orders) do
        local u=groupData.units[i]
        local f={id=order.id,kind=order.kind,cargo=order.cargo,aircraft=delivery,airStart=delivery,name=name,unitName=u.name,
            started=now,deadline=now+math.ceil(length/110)+2700,state="spawning",grouped=grouped}
        f.resumePoint=start==candidate and candidate or nil
        f.slot=slot
        if roundtrip then f.origin=origin end
        f.maxSpeed=0;f.goArounds=0
        if plan then f.runwayPlan=plan.observation;f.plannedRunway=landingTests.runwayLabel(plan.observation.x,plan.observation.z) end
        f.speed=speed;f.lowProfile=lowProfile;f.mode=landingMode
        if supplierOptions.directSpeed and plan and not candidate and not grouped then
            f.directSpeed=speed;f.directStart=start;f.directEnd=plan.transit
        end
        debugFlights[i==1 and name or u.name]=f;records[i]=f
        if paid[order.id] then paid[order.id].flight=f end
        log("ferry group "..debugSession.." "..order.id.." "..debugFlightSerial.." "..#orders)
        flightReport(f,"spawning")
    end
    log(string.format("supplier %s x=%.0f z=%.0f altitude=%.0f route=%.1fkm members=%d",name,start.x,start.z,start.y,length/1000,#orders))
    log("BEFORE debug supplier addGroup "..name)
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,groupData)
    log("AFTER debug supplier addGroup "..name.." returned="..tostring(ok and g~=nil))
    if not ok or not g then
        for _,f in ipairs(records) do flightReport(f,"uncertain_spawn") end
        return false,"native spawn uncertain; restart before another supplier"
    end
    for _,f in ipairs(records) do flightReport(f,"inbound") end
    return true,delivery and ("aircraft dispatched; ferry size "..#orders.."; individual handoff") or q.cargo and "supplier dispatched; cargo guaranteed" or "supplier dispatched; no stock credit"
end
local function transition(f,state)
    if state~=f.state then flightReport(f,state) end
end
-- Fallback for DCS builds that omit the landing event. Require a native
-- ground observation on actual runway/parking geometry, never just proximity.
local function onArrivalField(b,p)
    local ok,runways=pcall(function() return b:getRunways() end)
    if ok and type(runways)=="table" then
        for _,r in pairs(runways) do
            if r.position and r.position.x and r.position.z and r.course and r.width and r.length and r.width>0 and r.length>0 then
                local dx,dz=p.x-r.position.x,p.z-r.position.z
                local c,s=math.cos(-r.course),math.sin(-r.course)
                if math.abs(dx*c+dz*s)<=r.length/2+25 and math.abs(dz*c-dx*s)<=r.width/2+15 then return true end
            end
        end
    end
    local ok2,spots=pcall(function() return b:getParking(false) end)
    if ok2 and type(spots)=="table" then
        for _,t in pairs(spots) do
            if (t.Term_Type==72 or t.Term_Type==104) and t.vTerminalPos and distance(p,t.vTerminalPos)<50^2 then return true end
        end
    end
    return false
end
-- Geometry-based estimates only: DCS does not expose AI landing clearance.
function landingTests.onRunway(b,p)
    return arrivalModule.onRunway(arrivalBaseView(b),p)
end
function landingTests.approaching(b,p,v)
    return arrivalModule.approaching(arrivalBaseView(b),p,v)
end
function landingTests.countInbound(b,now)
    local n=0
    for _,f in pairs(debugFlights) do
        f.nearApproach=false
        if not f.finished and f.state=="inbound" and not f.landed and f.unitId and now-f.started>=60 then
            local ok,near=pcall(function()
                local g=Group.getByName(f.name)
                local u=g and g:isExist() and g:getID()==f.groupId and supplierOptions.flightUnit(g,f)
                return u and u:isExist() and u:getID()==f.unitId and not u:getPlayerName() and u:inAir() and
                    landingTests.approaching(b,u:getPoint(),u:getVelocity())
            end)
            if ok and near then n=n+1;f.nearApproach=true end
        end
    end
    for _,t in pairs(landingTests.active or {}) do
        if t.phase=="inbound" and t.groupId and now-t.started>=60 then
            local ok,num=pcall(function()
                local g=Group.getByName(t.name)
                if not g or not g:isExist() or g:getID()~=t.groupId then return 0 end
                local count=0
                for _,u in ipairs(g:getUnits()) do
                    local row=t.expected[u:getName()]
                    if row and row.id==u:getID() and not u:getPlayerName() and u:inAir() and
                        landingTests.approaching(b,u:getPoint(),u:getVelocity()) then count=count+1 end
                end
                return count
            end)
            if ok then n=n+num end
        end
    end
    return n
end
function landingTests.readATC(b)
    local ok,v=pcall(function()return b:getRadioSilentMode()end)
    landingTests.atc=ok and type(v)=="boolean" and (v and "silent" or "normal") or "unknown"
    return landingTests.atc
end
function landingTests.setATC(b,silent)
    local ok,err=pcall(function()b:setRadioSilentMode(silent)end)
    local observed=landingTests.readATC(b)
    return ok and observed==(silent and "silent" or "normal"),tostring(err or observed)
end
function landingTests.airfieldReport()
    log("airfield "..debugSession.." "..landingTests.atc.." "..(landingTests.rapid and "on" or "off").." "..
        landingTests.blockerState.." "..(landingTests.inbound or 0).." "..landingTests.cleared.." "..landingTests.runway)
end
-- Disposable native AI blocker; never use a campaign airframe or a player slot.
function landingTests.spawnBlocker(b,now)
    local rs=b:getRunways()
    local r
    for _,v in pairs(rs or {}) do
        if v.position and finite(v.course) and finite(v.length) and finite(v.width) and v.length>0 and v.width>0 then r=v;break end
    end
    if not r or not spec("F-16C_50") then return false,"runway or aircraft unavailable" end
    local p=r.position
    if not clear(p,25) then return false,"runway center occupied before test" end
    landingTests.serial=landingTests.serial+1
    local name="Stasi Runway Blocker "..landingTests.serial
    local wp={x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=0,type="TakeOff",action="From Runway",
        airdromeId=b:getID(),task={id="ComboTask",params={tasks={}}}}
    landingTests.blocker={name=name,unit=name.." 1",started=now}
    landingTests.blockerState="spawning"
    landingTests.say("BEFORE runway blocker addGroup "..name)
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,{
        name=name,task="Nothing",uncontrolled=true,lateActivation=false,route={points={wp}},
        units={{name=name.." 1",type="F-16C_50",x=p.x,y=p.z,alt=p.y,speed=0,
        heading=-r.course,psi=r.course,skill="High",payload={pylons={},fuel=0,flare=0,chaff=0,gun=0}}}})
    landingTests.say("AFTER runway blocker addGroup "..name)
    if not ok or not g then landingTests.blockerState="review";return false,"uncertain native blocker spawn" end
    return true
end
function landingTests.observeBlocker(b,now)
    local t=landingTests.blocker
    if not t then return end
    if now-t.started<60 then return end
    local g=Group.getByName(t.name)
    if landingTests.blockerState=="retiring" then
        if not g or not g:isExist() then landingTests.blocker=nil;landingTests.blockerState="cleared"
        elseif now-t.retireAt>30 then landingTests.blockerState="review" end
        return
    end
    if not g or not g:isExist() then landingTests.blockerState="review";return end
    local u=g:getUnit(1)
    if not u or not u:isExist() or u:getName()~=t.unit or u:getPlayerName() or u:getTypeName()~="F-16C_50" or
        (t.groupId and g:getID()~=t.groupId) or (t.unitId and u:getID()~=t.unitId) then
        landingTests.blockerState="review";return
    end
    t.groupId=g:getID();t.unitId=u:getID()
    local v=u:getVelocity()
    if not u:inAir() and v.x^2+v.z^2<0.25 and landingTests.onRunway(b,u:getPoint()) then
        landingTests.blockerState="occupied"
    else landingTests.blockerState="not_on_runway" end
end
function landingTests.clearBlocker(now)
    local t=landingTests.blocker
    if not t or not t.groupId or not t.unitId then return false,"blocker identity not verified" end
    local g=Group.getByName(t.name)
    local u=g and g:isExist() and g:getID()==t.groupId and g:getUnit(1)
    if not u or not u:isExist() or u:getID()~=t.unitId or u:getName()~=t.unit or u:getPlayerName() or u:inAir() then
        return false,"blocker no longer verified on ground"
    end
    landingTests.blockerState="retiring";t.retireAt=now
    local ok=pcall(g.destroy,g)
    if not ok then landingTests.blockerState="review" end
    return ok,"blocker retirement requested"
end
function landingTests.ack(id,state,detail)
    log("debug ack session="..debugSession.." id="..id.." result="..state.." detail="..tostring(detail):gsub("[\r\n|]"," "):sub(1,180))
end
-- Cancellation is separate from successful landing retirement. Only exact
-- registered diagnostic names may be touched; no wildcard or world sweeps.
-- Unlike delivery handoff, cancelling a disposable test may remove airborne AI.
function landingTests.beginCancel()
    if not landingTests.active and not landingTests.blocker then return true,"No test aircraft to remove" end
    landingTests.active=landingTests.active or {}
    landingTests.requested=nil;landingTests.setup=nil;landingTests.waitBlocker=nil
    landingTests.cancelling=true
    for i=1,#landingTests.cases do
        local t=landingTests.active[i]
        if not t then landingTests.active[i]={phase="skipped"}
        elseif t.phase~="complete" and t.phase~="cancelled" and t.phase~="skipped" then
            t.phase="clearing";t.cancelError=nil;t.cancelSent=nil;t.cancelAbsent=nil
        end
    end
    local blocker=landingTests.blocker
    if blocker then
        blocker.expected={[blocker.unit]={kind="F-16C_50",id=blocker.unitId}}
        blocker.phase="clearing";blocker.cancelError=nil;blocker.cancelSent=nil;blocker.cancelAbsent=nil
    end
    landingTests.publish()
    return true,"Test launches cancelled; verifying diagnostic cleanup"
end
function landingTests.cancelGroup(t,now)
    -- Returns true only if a native mutation was attempted.
    if t.phase~="clearing" then return false end
    if not t.name then t.phase="cancelled";return false end
    if now-t.started<60 then return false end
    local g=Group.getByName(t.name)
    if not g or not g:isExist() then
        t.cancelAbsent=t.cancelAbsent or now
        if now-t.cancelAbsent>=2 then t.phase="cancelled";landingTests.say("Cancelled; absence confirmed "..t.name) end
        return false
    end
    t.cancelAbsent=nil
    if t.cancelSent then
        if now-t.cancelSent>30 then error("Diagnostic group still present after retirement") end
        return false
    end
    if t.groupId and g:getID()~=t.groupId then error("Diagnostic group ID changed") end
    local units=g:getUnits()
    if type(units)~="table" then error("Diagnostic units unavailable") end
    local verified=0
    for _,u in pairs(units) do
        if u:isExist() then
            local row=t.expected and t.expected[u:getName()]
            -- Native mixed groups may normalize models or lose units. The
            -- exact generated names and any previously observed IDs identify
            -- this disposable group even when its test has failed.
            if not row or u:getPlayerName() or (row.id and row.id~=u:getID()) then
                error("Unexpected unit or player in diagnostic group")
            end
            verified=verified+1
        end
    end
    if verified==0 then error("No live diagnostic unit identity to verify") end
    t.groupId=g:getID()
    t.cancelSent=now
    landingTests.say("BEFORE cancel diagnostic "..t.name)
    g:destroy()
    landingTests.say("AFTER cancel diagnostic "..t.name)
    return true
end
function landingTests.cancelPoll(now,safe,busy)
    if not safe or busy then return true end
    local targets={}
    for i=1,#landingTests.cases do targets[#targets+1]=landingTests.active[i] end
    if landingTests.blocker then targets[#targets+1]=landingTests.blocker end
    local waiting,failed=false,false
    for _,t in ipairs(targets) do
        if t.phase=="clearing" then
            local ok,mutated=pcall(landingTests.cancelGroup,t,now)
            if not ok then
                t.phase="review";t.cancelError=tostring(mutated)
                landingTests.say("Cancel cleanup review: "..t.cancelError)
                -- A failed native mutation has an uncertain outcome; stop
                -- this tick and resume the remaining targets on later ticks.
                return true
            end
            if mutated then return true end
        end
        if t.phase=="clearing" then waiting=true end
        if t.phase=="review" then failed=true end
    end
    if landingTests.blocker then
        local t=landingTests.blocker
        if t.phase=="cancelled" then landingTests.blocker=nil;landingTests.blockerState="cleared"
        elseif t.phase=="review" then landingTests.blockerState="review" end
    end
    if not waiting then
        landingTests.cancelling=nil
        if not failed then
            landingTests.results=landingTests.active
            landingTests.active=nil;landingTests.cancelled=true
            landingTests.say("All test aircraft removed; new suite and module reload available")
        else
            landingTests.say("Cleanup incomplete; review log or retry cancellation")
        end
        landingTests.publish();landingTests.airfieldReport()
    end
    return true
end
function landingTests.applyControl(b,now)
    local c=landingTests.command
    if not c then return false end
    landingTests.command=nil
    local ok,detail
    if c.kind=="Normal" or c.kind=="Silent" then ok,detail=landingTests.setATC(b,c.kind=="Silent")
    elseif c.kind=="RapidOn" or c.kind=="RapidOff" then
        landingTests.rapid=c.kind=="RapidOn";ok=true;detail="Early runway handoff "..(landingTests.rapid and "enabled" or "disabled")
    elseif c.kind=="Runway04" or c.kind=="Runway22" then
        landingTests.runway=c.kind:sub(7);supplierOptions.runway=landingTests.runway;ok=true;detail="Next arrival approach: runway "..landingTests.runway
    elseif c.kind=="RunwayAuto" then
        landingTests.runway="automatic";supplierOptions.runway="automatic";ok=true;detail="Arrivals follow observed runway in automatic mode"
    elseif c.kind=="AlignOn" or c.kind=="AlignOff" then
        landingTests.realign=c.kind=="AlignOn";ok=true;detail="Experimental airborne realignment "..(landingTests.realign and "enabled" or "disabled")
    elseif c.kind=="CancelTests" then ok,detail=landingTests.beginCancel()
    else ok,detail=landingTests.clearBlocker(now) end
    landingTests.airfieldReport()
    landingTests.ack(c.id,ok and "applied" or "rejected",detail)
    return true
end

function landingTests.poll(b,now,safe,busy,t)
    if not t or t.phase=="complete" or t.phase=="review" or t.phase=="skipped" then return false end
    if now-t.started<60 or not safe or busy then return true end
    local g=Group.getByName(t.name)
    if t.phase=="retiring" then
        if not g or not g:isExist() then
            t.phase="complete"
            landingTests.say(t.result.."; cleanup confirmed")
        elseif now-t.retireAt>30 then
            t.phase="review";landingTests.say("Cleanup uncertain; restart.")
        end
        return true
    end
    if now>t.deadline then t.phase="review";landingTests.say("Timed out; restart.");return true end
    if not g or not g:isExist() then
        t.phase="review";landingTests.say("Group missing; restart.");return true
    end
    if not t.groupId then t.groupId=g:getID() end
    if g:getID()~=t.groupId then t.phase="review";landingTests.say("Group identity changed; restart.");return true end
    local actual=g:getUnits()
    if #actual~=t.count then
        t.phase="review";landingTests.say("Native group count "..#actual.." expected "..t.count.."; restart.");return true
    end
    local allStopped,allTouched=true,true
    for _,u in ipairs(actual) do
        local name=u:getName()
        local row=t.expected[name]
        if not row or not u:isExist() or u:getPlayerName() or u:getTypeName()~=row.kind or
            (row.id and row.id~=u:getID()) then
            t.phase="review";landingTests.say("Native unit identity/type mismatch: "..name.."; restart.");return true
        end
        if not row.id then row.id=u:getID();landingTests.say("verified "..name.." "..row.kind) end
        local p,v=u:getPoint(),u:getVelocity()
        local onGround=not u:inAir() and distance(p,b:getPoint())<4000^2
        if onGround and not row.runwayObserved then
            landingTests.recordDirection(b,row,name,row.kind,t.plannedRunway,p,v,"rollout")
        end
        if onGround and not row.touch and onArrivalField(b,p) then
            -- Coarse ground observation is not a precise touchdown timestamp.
            row.touch=now;row.polled=true
            landingTests.say(name.." grounded; touchdown time approximate")
        end
        if not row.touch then allTouched=false end
        if not onGround or v.x^2+v.z^2>=0.25 or u:getLife()<=0 then allStopped=false end
    end
    if allTouched and not t.result then
        local times,approx={},false
        for _,row in pairs(t.expected) do
            times[#times+1]=row.touch;approx=approx or not row.runwayEvent
        end
        table.sort(times)
        local gaps={}
        for i=2,#times do gaps[#gaps+1]=string.format("%.1f",times[i]-times[i-1]) end
        t.result=t.case.label..": "..#times.."/"..t.count.." touchdown observations; gaps ["..table.concat(gaps,",").."] s"..(approx and " (approximate)" or " (runway events)")
        landingTests.say(t.result)
    end
    if allTouched and allStopped then
        t.stopped=t.stopped or now
        local dwell=arrivalModule.diagnosticDwell
        if landingTests.rapid and (landingTests.inbound or 0)>0 then dwell=arrivalModule.earlyDwell end
        if now-t.stopped>=dwell then
            t.phase="retiring";t.retireAt=now
            landingTests.say("BEFORE cleanup "..t.name);g:destroy();landingTests.say("AFTER cleanup "..t.name)
        end
    else t.stopped=nil end
    return true
end

-- Optional native route replacement. Never call a fresh controller or
-- modify final approaches, touched groups, round trips, players or manual
-- runway selections. One attempted replacement per verified group/session.
function landingTests.realignGroup(b,now,t,target,diagnostic)
    if not t or not t.name or not t.groupId or not t.plannedRunway or t.plannedRunway==target or
        t.realignAttempt or t.origin or now-t.started<60 or (diagnostic and t.phase~="inbound") or
        (not diagnostic and (t.grouped or t.finished or t.state~="inbound" or t.touched or t.landed)) then return false end
    local g=Group.getByName(t.name)
    if not g or not g:isExist() or g:getID()~=t.groupId then return false end
    local units=g:getUnits()
    if type(units)~="table" or #units~=(diagnostic and t.count or 1) then return false end
    local bp=b:getPoint()
    for _,u in ipairs(units) do
        local row=diagnostic and t.expected[u:getName()] or nil
        local id=diagnostic and row and row.id or (not diagnostic and t.unitId)
        if not id or not u:isExist() or u:getID()~=id or u:getPlayerName() or not u:inAir() or
            (diagnostic and (row.touch or row.runwayObserved)) or distance(u:getPoint(),bp)<25000^2 then return false end
    end
    local p=units[1]:getPoint()
    local plan=supplierOptions.plan(b,p,compactEnabled,t.lowProfile,target)
    if not plan or plan.start.y>p.y+50 or not finite(t.speed) or t.speed<=0 or distance(p,plan.transit)<1000^2 then return false end
    local first=flightPoint(p)
    local route={first}
    for _,p in ipairs(plan.cruise) do route[#route+1]=flightPoint(p) end
    route[#route+1]=flightPoint(plan.slow)
    route[#route+1]=flightPoint(plan.gate)
    route[#route+1]=flightPoint(bp)
    local last=#route
    for idx,wp in ipairs(route) do
        wp.speed=idx==last-1 and math.min(arrivalModule.approachSpeed,t.speed) or t.speed
        wp.speed_locked=true;wp.ETA_locked=false
    end
    route[last].type="Land";route[last].action="Landing";route[last].airdromeId=b:getID();route[last].speed=85;route[last].speed_locked=false
    if t.mode~=nil then landingTests.option(first,t.mode) end
    t.realignAttempt=true
    log("BEFORE experimental runway realignment "..t.name.." "..t.plannedRunway.." -> "..target)
    local ok,err=pcall(function()
        local controller=assert(g:getController(),"controller unavailable")
        controller:setTask({id="Mission",params={route={points=route}}})
    end)
    log("AFTER experimental runway realignment "..t.name.." ok="..tostring(ok))
    if ok then
        t.plannedRunway=target;t.runwayPlan=plan.observation
        landingTests.realigned=landingTests.realigned+1
    else warn("runway realignment failed: "..tostring(err)) end
    return true
end
function landingTests.realignPoll(b,now)
    if not landingTests.realign or landingTests.cancelling then return false end
    local target=landingTests.currentDirection(b,now)
    if not target then return false end
    if landingTests.active and landingTests.runway=="automatic" then
        for _,t in pairs(landingTests.active) do
            local ok,changed=pcall(landingTests.realignGroup,b,now,t,target,true)
            if not ok then warn("diagnostic realignment: "..tostring(changed));return true end
            if changed then return true end
        end
    elseif not landingTests.active and supplierOptions.runway=="automatic" then
        for _,f in pairs(debugFlights) do
            local ok,changed=pcall(landingTests.realignGroup,b,now,f,target,false)
            if not ok then warn("delivery realignment: "..tostring(changed));return true end
            if changed then return true end
        end
    end
    return false
end
-- A native formation shares a route. Never destroy individual members
-- during successful handoff: DCS may discard the surviving members' route.
function supplierOptions.retireFormation(g,name,now)
    if not g or not g:isExist() then return false end
    local members={}
    local gid=g:getID()
    for _,u in pairs(g:getUnits() or {}) do
        if u:isExist() and u:getLife()>0 then
            local f
            for _,other in pairs(debugFlights) do
                if other.grouped and other.name==name and other.unitName==u:getName() then
                    f=other;break
                end
            end
            if not f or f.finished or f.destroyed or f.state=="review" or f.state=="retiring" or
                f.groupId~=gid or f.unitId~=u:getID() or u:getPlayerName() or
                f.kind~=u:getTypeName() or f.readyToRetire~=now then return false end
            members[#members+1]=f
        end
    end
    if #members==0 then return false end
    for _,f in ipairs(members) do
        if f.aircraft then f.handoff=true end
        f.retireAt=now;flightReport(f,"retiring")
    end
    log("BEFORE formation retirement "..name.." members="..#members)
    g:destroy()
    log("AFTER formation retirement "..name)
    return true
end
-- Leave a mutation slot for landed orders even during heavy site streaming.
function supplierOptions.handoffWaiting(now)
    if now<(supplierOptions.nextHandoffTurn or 0) then return false end
    for _,f in pairs(debugFlights) do
        if f.aircraft and not f.finished and (f.state=="touchdown" or f.state=="retiring") then
            supplierOptions.nextHandoffTurn=now+4
            return true
        end
    end
    return false
end
local function trackFlight(b,now,safe,busy)
    local formations={}
    for _,f in pairs(debugFlights) do f.readyToRetire=nil end
    -- Observe only after settling; never interrogate a freshly created controller.
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="uncertain_spawn" and f.state~="review" and (f.destroyed or f.touchAtBase or now-f.started>=(f.aircraft and 4 or 60)) then
            local ok,err=pcall(function()
                if f.destroyed then
                    f.finished=true;flightReport(f,"lost");return
                end
                local g=Group.getByName(f.name)
                -- A destroyed group can linger as an empty handle. Do not
                -- query getUnit on it or lose the pending receipt on an error.
                local single=f.aircraft and not f.grouped
                local u
                if not single or f.state~="retiring" then u=supplierOptions.flightUnit(g,f) end
                if f.state=="retiring" then
                    if g and g:isExist() and g:getID()~=f.groupId then flightReport(f,"review");return end
                    local gone=single and Fleet.aircraft.gone(f.name,f.unitName)
                    if gone or (not single and (not u or not u:isExist())) then
                        -- Crediting verified removals only changes the ledger.
                        -- Native warehouse writes still follow the slot guard.
                        if not single and (busy or not safe) then return end
                        f.finished=true
                        local credited
                        if f.aircraft then
                            if f.handoff and #fleet.records<250 then
                                local serial=Fleet.credit(fleet,"arrival-"..f.id,f.kind)
                                credited=serial~=nil
                                if serial and f.standId then
                                    local taken=false
                                    for _,r in ipairs(fleet.records) do
                                        if r~=serial and (r.homeStand==f.standId or r.lastStand==f.standId) then taken=true end
                                    end
                                    if not taken then serial.homeStand=f.standId end
                                end
                                if serial then
                                    serial.noDisplay=true
                                    lastReport=-100
                                    log("aircraft handoff "..f.id.." "..serial.id.." "..f.kind)
                                end
                            end
                        else credited=paid[f.id] or depot.deliver(b,f,now) end
                        flightReport(f,credited and "complete" or "review")
                        busy=true
                    elseif single and now-f.retireAt>=6 and (f.retireAttempts or 1)<3 and g and g:isExist() then
                        -- A native destroy can be ignored. Recheck the same live
                        -- aircraft, crew and location before another attempt.
                        local live=supplierOptions.flightUnit(g,f)
                        if live and live:isExist() and live:getID()==f.unitId and live:getName()==f.unitName
                            and live:getTypeName()==f.kind and not live:getPlayerName() and live:getLife()>0
                            and not live:inAir() and g:getSize()==1 and distance(live:getPoint(),b:getPoint())<4000^2 then
                            if safe and not busy then
                                f.retireAttempts=(f.retireAttempts or 1)+1;f.retireAt=now
                                busy=true;g:destroy()
                            end
                        elseif now-f.retireAt>=30 then flightReport(f,"review") end
                    elseif now-f.retireAt>=30 then flightReport(f,"review") end
                    return
                end
                -- Missing handles during rollout are not evidence of destruction.
                if not u or not u:isExist() then
                    f.stopped=nil;f.zeroSince=nil
                    if not f.missing then log("arrival missing without Stasi retirement "..f.name.." last="..tostring(f.groundReason or f.state)) end
                    f.missing=f.missing or now
                    if (f.landed or f.origin) and now-f.missing>=60 then
                        log("transport missing 60s "..f.name)
                        f.finished=true;flightReport(f,"review");return
                    end
                    if now-f.missing>=60 then
                        transition(f,f.landed and "parking_unconfirmed" or f.touched and "touchdown_unconfirmed" or "tracking_unconfirmed")
                    else
                        transition(f,f.landed and "landed_rechecking" or f.touched and "touchdown_rechecking" or "rechecking")
                    end
                    if now>f.deadline then transition(f,"review") end
                    return
                end
                f.missing=nil
                if not f.unitId then f.unitId=u:getID();f.groupId=g:getID() end
                if u:getID()~=f.unitId or g:getID()~=f.groupId or u:getPlayerName() or
                    (f.grouped and (u:getName()~=f.unitName or u:getTypeName()~=f.kind)) then flightReport(f,"review");return end
                if u:getLife()<=0 then
                    f.stopped=nil
                    f.zeroSince=f.zeroSince or now
                    if now-f.zeroSince>=6 then f.finished=true;flightReport(f,(f.landed or f.touched) and "review" or "lost")
                    else transition(f,"checking_condition") end
                    return
                end
                f.zeroSince=nil
                if single and (u:getName()~=f.unitName or u:getTypeName()~=f.kind or g:getSize()~=1) then
                    flightReport(f,"review");return
                end
                local airborne=u:inAir()
                if now>f.deadline and (not single or f.helicopter or airborne) then flightReport(f,"review");return end
                if airborne then
                    f.wasAirborne=true;f.groundSince=nil;f.verifiedArrival=nil
                    local pos,velocity=u:getPoint(),u:getVelocity()
                    f.resumePoint={x=pos.x,y=pos.y,z=pos.z,speed=math.sqrt(velocity.x^2+velocity.z^2)}
                    f.positionAt=now
                    f.maxSpeed=math.max(f.maxSpeed or 0,f.resumePoint.speed)
                    if supplierOptions.directSpeed and supplierOptions.applyDirectSpeed(f,g,pos,safe,busy) then busy=true end
                    if f.touchAtBase and not f.landed and not f.airAfterTouch then
                        f.airAfterTouch=now
                        f.goArounds=(f.goArounds or 0)+1
                        log("supplier airborne after touchdown "..f.name.." count="..f.goArounds)
                    end
                    -- Signal flares are cosmetic simulator effects, not aircraft
                    -- countermeasures. Bound them to four per inbound cargo flight.
                    if not f.aircraft and not f.landed and visualArrivalFlares and (f.flareCount or 0)<4 and
                        distance(pos,b:getPoint())<12000^2 and now>=(f.nextFlare or 0) then
                        f.nextFlare=now+5;f.flareCount=(f.flareCount or 0)+1
                        if trigger.action.signalFlare and trigger.flareColor then
                            pcall(trigger.action.signalFlare,pos,trigger.flareColor.White,0)
                        end
                    end
                else
                    f.resumePoint=nil;f.airAfterTouch=nil
                    if not f.runwayObserved and (f.wasAirborne or f.touchAtBase) then
                        -- Native grounded state plus the runway geometry and
                        -- rolling-speed checks allow recovery if the event is late.
                        pcall(function() supplierOptions.observeRunway(f,u:getPoint(),u:getVelocity(),b,"rollout") end)
                    end
                    if single and not f.helicopter then
                        -- Ferries spawn airborne. The first successful observation
                        -- can already be at a stand even without a LAND event.
                        local p=u:getPoint()
                        local near=distance(p,b:getPoint())<4000^2 and math.abs(p.y-land.getHeight({x=p.x,y=p.z}))<=15
                        if near and (f.touchAtBase or f.verifiedArrival or
                            ((f.wasAirborne or f.airStart) and onArrivalField(b,p))) then
                            f.verifiedArrival=true;f.landed=true;f.touched=true
                            if safe and not busy then
                                f.handoff=true;f.retireAt=now;f.retireAttempts=1
                                flightReport(f,"retiring")
                                busy=true;g:destroy()
                            else transition(f,"touchdown") end
                            return
                        end
                        if now>f.deadline then flightReport(f,"review")
                        else transition(f,"on_ground") end
                        return
                    end
                    if not f.landed and (f.wasAirborne or f.touchAtBase or f.airStart) then
                        local p,v=u:getPoint(),u:getVelocity()
                        local terrain=land.getHeight({x=p.x,y=p.z})
                        if distance(p,b:getPoint())<4000^2 and math.abs(p.y-terrain)<=15 and math.abs(v.y or 0)<=5 and
                            (f.touchAtBase or onArrivalField(b,p)) then
                            f.groundSince=f.groundSince or now
                            if now-f.groundSince>=4 then
                                f.landed=true;f.touched=true
                                log("landing confirmed by ground observations "..f.name)
                                if not f.touchTime then f.touchTime=now;log(string.format("supplier touchdown %s elapsed=%.1f maxObserved=%.1f source=poll",f.name,now-f.started,f.maxSpeed or 0)) end
                            end
                        else f.groundSince=nil end
                    end
                end
                if f.origin and f.landed and airborne then
                    f.stopped=nil
                    transition(f,"outbound")
                    if distance(f.resumePoint,f.origin)<10000^2 then
                        if f.grouped then
                            f.readyToRetire=now;formations[f.name]=true
                        elseif safe and not busy then
                            f.retireAt=now;flightReport(f,"retiring")
                            busy=true
                            log("supplier offshore retirement "..f.id)
                            g:destroy()
                        end
                    end
                    return
                end
                local stand,point,why
                if f.landed and not airborne then
                    stand,point,why=arrivalStand(b,u,f)
                    if why~=f.groundReason then
                        f.groundReason=why
                        log(string.format("arrival %s %s x=%.1f z=%.1f",f.name,why,point.x,point.z))
                    end
                end
                -- Freight and helicopters still use stationary handoff.
                local reserveStop=(f.aircraft or not f.origin) and f.landed and not airborne and (why=="off stand" or why=="runway stop") and point and
                    distance(point,b:getPoint())<4000^2 and clear(point,spec(f.kind).rad,u:getName())
                if stand or reserveStop then
                    if not f.stopped or stand~=f.standId or distance(point,f.anchor)>2^2 then
                        f.stopped=now;f.standId=stand;f.anchor=point
                    end
                    if f.state~="parked" then flightReport(f,"parked") end
                    local dwell=f.origin and 600 or (why=="runway stop" and arrivalModule.normalRunwayDwell or (f.aircraft and arrivalModule.airframeDwell or arrivalModule.cargoDwell))
                    local early=not f.origin and why=="runway stop" and
                        ((landingTests.rapid and (landingTests.inbound or 0)>0) or
                         supplierOptions.followingArrival(f,b,now))
                    if early then dwell=arrivalModule.earlyDwell end
                    if now-f.stopped>=dwell then
                        if f.grouped then
                            f.readyToRetire=now;formations[f.name]=true
                        elseif safe and not busy then
                            if early then landingTests.cleared=landingTests.cleared+1;log("early runway handoff "..f.name) end
                            if f.aircraft then f.handoff=true end
                            f.retireAt=now;flightReport(f,"retiring")
                            log(string.format("supplier ground handoff %s elapsed=%.1f",f.name,now-f.started))
                            log("BEFORE debug supplier retire "..f.unitName)
                            g:destroy()
                            log("AFTER debug supplier retire "..f.unitName)
                            busy=true
                        end
                    end
                else
                    f.stopped=nil
                    if airborne then
                        f.landed=nil;f.touched=nil;transition(f,"inbound")
                    elseif f.landed then transition(f,"taxiing")
                    elseif f.touched then transition(f,"touchdown")
                    else transition(f,"on_ground") end
                end
            end)
            if not ok then
                f.readFailures=(f.readFailures or 0)+1
                if not f.aircraft or f.readFailures>=5 then flightReport(f,"review") end
                warn("debug supplier observation "..f.id.." attempt "..f.readFailures..": "..tostring(err))
            else f.readFailures=0 end
        end
    end
    if safe and not busy then
        for name in pairs(formations) do
            local ok,retired=pcall(function()
                return supplierOptions.retireFormation(Group.getByName(name),name,now)
            end)
            if not ok then
                warn("formation retirement: "..tostring(retired));busy=true;break
            elseif retired then busy=true;break end
        end
    end
    if now-debugLastReport>=5 then
        log("debug ready session="..debugSession)
        debugLastReport=now
    end
    if #debugQueue==0 or not safe or busy then return busy end
    local head=debugQueue[1]
    if head.action=="supplier" and head.batchAt and not head.resumePoint then
        head.batchOrders=supplierOptions.collectFerries(head)
        if now-head.batchAt<supplierOptions.batchWindow and #head.batchOrders<supplierOptions.groupLimit(head)-1 then return busy end
    end
    if debugQueue[1].action=="supplier" or debugQueue[1].action=="aircraft" then
        local ok,ready,why=pcall(prepareArrival,b,now,debugQueue[1])
        if not ok or ready==false then
            local rejected=table.remove(debugQueue,1)
            aircraftPending[rejected.id]=nil
            debugAck(rejected.id,"rejected",ok and why or "parking check failed")
            if rejected.action=="aircraft" then log("debug flight session="..debugSession.." id="..rejected.id.." type="..rejected.kind.." state=rejected") end
            if not ok then warn("arrival preflight "..tostring(ready)) end
            return true
        end
        if not ready then return true end
    end
    local q=table.remove(debugQueue,1)
    local ok,success,why=pcall(function()
        if q.action=="supplier" or q.action=="aircraft" then return startSupplier(b,q,now) end
        if q.action=="remove" then
            local eligible={}
            for _,r in ipairs(fleet.records) do
                if r.kind==q.kind and r.state=="available" and
                    (not r.display or (not rampDisabled and r.display.phase=="visible")) then eligible[#eligible+1]=r end
            end
            table.sort(eligible,function(a,b)
                if (a.display==nil)~=(b.display==nil) then return a.display==nil end
                return a.id<b.id
            end)
            if #eligible<q.quantity then return false,"insufficient removable unoccupied stock" end
            for i=1,q.quantity do eligible[i].state="removed" end
            return true,"removed "..q.quantity.." available aircraft; ramp retirement follows"
        end
        return false,"unsupported queued action"
    end)
    if q.action=="aircraft" then
        for _,order in ipairs(q.dispatchedOrders or {q}) do
            if order~=q then
                for i=#debugQueue,1,-1 do
                    if debugQueue[i]==order then table.remove(debugQueue,i);break end
                end
            end
            if not ok or not success then
                aircraftPending[order.id]=nil
                local state=(not ok or outcomes[order.id]=="review") and "review" or "rejected"
                debugAck(order.id,state,why or success)
                log("debug flight session="..debugSession.." id="..order.id.." type="..order.kind.." state="..state)
            else debugAck(order.id,"applied",why) end
        end
    elseif q.action=="supplier" and q.cargo then
        for _,order in ipairs(q.dispatchedOrders or {q}) do
            if order~=q then
                for i=#debugQueue,1,-1 do
                    if debugQueue[i]==order then table.remove(debugQueue,i);break end
                end
            end
            -- A failed cosmetic transport never cancels a promised cargo receipt.
            if not ok or not success then
                if paid[order.id] and not paid[order.id].done then paid[order.id].reason="transport unavailable" end
                debugAck(order.id,"applied","Cargo guaranteed; transport unavailable")
            else debugAck(order.id,"applied",why) end
        end
    elseif not ok then debugAck(q.id,"review",success)
    else debugAck(q.id,success and "applied" or "rejected",why) end
    return true
end
local function debugPoll(b,now,safe,busy)
    busy=trackFlight(b,now,safe,busy)
    for _,order in pairs(paid) do
        if not order.done then
            local f=order.flight
            local reason=order.reason
            if f and (f.landed or f.touchAtBase) then reason="landed"
            elseif f and f.missing and now-f.missing>=60 then reason="missing"
            elseif now>=order.due then reason="timeout" end
            if reason and ((safe and not busy) or now>=order.due) then
                for i=#debugQueue,1,-1 do
                    if debugQueue[i].id==order.id then
                        table.remove(debugQueue,i)
                        debugAck(order.id,"applied","cargo guaranteed without transport")
                    end
                end
                settle(b,order,now,reason,safe and not busy)
                return true
            end
        end
    end
    return busy
end
world.addEventHandler({onEvent=function(_,e)
    local touch=E.S_EVENT_RUNWAY_TOUCH and e.id==E.S_EVENT_RUNWAY_TOUCH
    local death=e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_DEAD
    if not e.initiator or not (touch or death or e.id==E.S_EVENT_LAND) then return end
    local ok,name=pcall(function() return e.initiator:getName() end)
    if not ok then return end
    if landingTests.event(e,name,touch,death) then return end
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="retiring" and name==(f.unitName or f.name.."_1") then
            if f.unitId then
                local valid,id=pcall(function() return e.initiator:getID() end)
                if not valid or id~=f.unitId then return end
            end
            if death then
                log("arrival event "..e.id.." "..f.name.." last="..tostring(f.groundReason or f.state))
                if e.id==E.S_EVENT_DEAD and (f.landed or f.touched) and not f.destroyed then
                    f.finished=true;flightReport(f,"review")
                else f.destroyed=true end
                return
            end
            local known,place=pcall(function() return e.place:getName() end)
            if known and place=="Rayak" then
                f.touchAtBase=true;f.touched=true
                if not f.runwayObserved then
                    pcall(function() supplierOptions.observeRunway(f,e.initiator:getPoint(),e.initiator:getVelocity(),base(),touch and "touch" or "land") end)
                end
                if not f.touchTime then
                    f.touchTime=timer.getTime()
                    log(string.format("supplier touchdown %s elapsed=%.1f maxObserved=%.1f source=event",f.name,f.touchTime-f.started,f.maxSpeed or 0))
                end
                if not touch then f.landed=true end
            elseif touch and not e.place then f.touched=true end
            return
        end
    end
end})

-- Data-only transport. Record position is the stable AS serial number.
local worldStamp="template"
local function captureWorld()
    local stands,flight,weather={}, {}, ""
    local used={}
    for i,r in ipairs(fleet.records) do
        local stand=r.display and r.display.phase=="visible" and r.display.stand.id or r.homeStand
        if r.state=="occupied" then stand=r.lastStand end
        if (r.state=="available" or r.state=="occupied") and stand and not used[stand] then
            used[stand]=true
            stands[#stands+1]=i..":"..stand
        end
    end
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state=="inbound" and f.resumePoint then
            local p=f.resumePoint
            flight[#flight+1]=string.format("%s:%.0f:%.0f:%.0f:%.0f",f.id,p.x,p.y,p.z,p.speed)
        end
    end
    local w=env.mission and env.mission.weather
    if w and w.wind and w.clouds and w.visibility and w.season then
        local a,b,c=w.wind.atGround or {},w.wind.at2000 or {},w.wind.at8000 or {}
        weather=table.concat({w.season.temperature or 29,w.qnh or 760,w.visibility.distance or 80000,w.groundTurbulence or 0,
            a.speed or 0,a.dir or 0,b.speed or 0,b.dir or 0,c.speed or 0,c.dir or 0,w.clouds.base or 2500,w.clouds.thickness or 200,w.clouds.density or 0},":")
    end
    return table.concat(stands,"|")..";"..table.concat(flight,"|")..";"..weather
end
local boot=debugSession
local nextSave,sequenceNo=60,0

local savedStates={a="available",o="occupied",h="held",l="lost",r="removed"}
local function checksum(s)
    local a,b=1,0
    for i=1,#s do a=(a+s:byte(i))%65521;b=(b+a)%65521 end
    return string.format("%08x",b*65536+a)
end
function StasiDebug.restore(packet)
    if ready then return "loaded" end
    local key,session,seconds,rows,flight,stands,position,inventory,manifest,lossWire,captureWire,carry,defeated,hash=packet:match("^(%x+);(%x+);(%d+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);(%d+):([01]);(%x+)$")
    if not key then
        key,session,seconds,rows,flight,stands,position,inventory,manifest,lossWire,carry,defeated,hash=packet:match("^(%x+);(%x+);(%d+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);(%d+):([01]);(%x+)$")
        captureWire="none"
    end
    if not key then
        key,session,seconds,rows,flight,stands,position,inventory,manifest,carry,defeated,hash=packet:match("^(%x+);(%x+);(%d+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);(%d+):([01]);(%x+)$")
        lossWire="none";captureWire="none"
    end
    if not key or tonumber(carry)>=600 then return "invalid" end
    local restoredLosses=garrison.parse(lossWire)
    if not restoredLosses then return "invalid" end
    local restoredCaptures=territoryCapture.parse(captureWire,restoredLosses)
    if not restoredCaptures then return "invalid" end
    if key~=boot or #session~=32 or checksum(packet:sub(1,-10))~=hash then return "invalid" end
    local supplies=depot.parse(inventory)
    if not supplies then return "invalid" end
    local restored=Fleet.new()
    if rows~="new" then
        restored={records={},types={},receipts={},next=0}
        for row in rows:gmatch("[^|]+") do
            local code,kind=row:match("^([aohlr]):([%w _/%-%.]+)$")
            if not code or #kind>80 or restored.next>=250 then return "invalid" end
            local r=add(restored,kind)
            -- DCS player slots cannot survive a server restart.
            r.state=code=="o" and "available" or savedStates[code]
        end
        if restored.next<1 then return "invalid" end
    end
    if stands~="none" then
        for item in stands:gmatch("[^|]+") do
            local index,stand=item:match("^(%d+):(%d+)$")
            local r=restored.records[tonumber(index)]
            if not r or r.state~="available" then return "invalid" end
            r.homeStand=tonumber(stand)
        end
    end
    if flight~="none" and defeated~="1" then
        local queue,byId,cargoes={},{},{}
        for raw in manifest:gmatch("[^|]+") do cargoes[#cargoes+1]=raw end
        for row in flight:gmatch("[^|]+") do
            local id,kind=row:match("^(%x+):([%w _/%-%.]+)$")
            if not id or #id~=32 or byId[id] or #kind>80 then return "invalid" end
            local raw=cargoes[#queue+1] or ""
            local q={id=id,kind=kind,quantity=1}
            if raw=="aircraft" then
                q.action="aircraft"
            else
                if kind~="C-130" and kind~="IL-76MD" then return "invalid" end
                q.action="supplier";q.cargo=depot.parse(raw,kind)
                if not q.cargo then return "invalid" end
            end
            queue[#queue+1]=q;byId[id]=q
        end
        if #queue==0 or #queue~=#cargoes then return "invalid" end
        if position~="none" then
            for item in position:gmatch("[^|]+") do
                local token,x,y,z,speed=item:match("^(%x+):(%-?%d+):(%d+):(%-?%d+):(%d+)$")
                local q=byId[token]
                if not q or q.resumePoint then return "invalid" end
                q.resumePoint={x=tonumber(x),y=tonumber(y),z=tonumber(z),speed=tonumber(speed)}
            end
        end
        local incoming=0
        for _,q in ipairs(queue) do if q.action=="aircraft" then incoming=incoming+1 end end
        if #restored.records+incoming>250 then return "invalid" end
        for _,q in ipairs(queue) do
            debugSeen[q.id]=true
            if q.action=="aircraft" then
                if not q.resumePoint then q.batchAt=timer.getTime() end
                debugQueue[#debugQueue+1]=q;aircraftPending[q.id]=true
            else
                -- Paid cargo is guaranteed. Restore the ledger and settle once;
                -- never manufacture another cosmetic transport on every reload.
                promise(q,timer.getTime())
                paid[q.id].reason="restored paid cargo"
            end
            outcomes[q.id]="restart"
        end
    end
    depot.desired=supplies
    garrison.lost=restoredLosses
    territoryCapture.restore(restoredCaptures)
    fleet=restored
    debugSession=session
    campaignOffset=tonumber(seconds)
    started=timer.getTime()
    nextIncome=600-tonumber(carry)
    terminal=defeated=="1"
    if terminal then
        terminalTime=campaignOffset
        log("campaign defeated: bankruptcy (restored)")
        if trigger and trigger.action and trigger.action.outText then
            pcall(trigger.action.outText,"Campaign defeated: bankruptcy. Start a new campaign or load an earlier save in Commander.",30)
        end
    end
    nextRamp=started+5
    ready=true
    landingTests.moduleStatus()
    landingTests.publish()
    territoryMap.start()
    log("restored "..session.." seconds="..seconds)
    return "loaded"
end
function StasiDebug.defeat(session,seconds)
    if not ready or session~=debugSession or type(seconds)~="number" or seconds~=math.floor(seconds) or seconds<campaignOffset or seconds>campaignOffset+math.floor(timer.getTime()-started) then return "invalid" end
    if not terminal then
        terminal=true;terminalTime=seconds
        log("campaign defeated: bankruptcy")
        if trigger and trigger.action and trigger.action.outText then
            pcall(trigger.action.outText,"Campaign defeated: bankruptcy. End this mission or load an earlier save in Commander.",30)
        end
    end
    return "defeated"
end
local requestId,lastRequest
function StasiDebug.saveNow(session,id)
    if ready and not terminal and session==debugSession and #id==32 and id:match("^%x+$") and id~=lastRequest then
        requestId=id;lastRequest=id;checkpointRequested=true
    end
    return "requested"
end
local function checkpoint(now)
    local elapsed=math.floor(now-started)
    if terminal or (elapsed<nextSave and elapsed<nextIncome and not checkpointRequested) then return end
    local rows,results={},{}
    for i,r in ipairs(fleet.records) do
        assert(r.id==string.format("AS-%03d",i),"serial mismatch")
        local code=r.state:sub(1,1)
        if r.state=="held" and r.fault then code="a" end
        rows[i]=code..":"..r.kind
    end
    for id,state in pairs(outcomes) do results[#results+1]=id..":"..state end
    local lossWire=garrison.wire()
    local data=table.concat(rows,"|")..";"..table.concat(results,"|")..";"..captureWorld()..";"..lossWire..";"..territoryCapture.wire()..";"..table.concat(depot.stock or depot.desired,":")
    sequenceNo=sequenceNo+1
    local prefix="save "..debugSession.." "..sequenceNo.." "
    local n=math.ceil(#data/700)
    for i=1,n do log(prefix..i.." "..data:sub((i-1)*700+1,i*700).."!") end
    log(prefix.."end "..n.." "..(campaignOffset+elapsed).." "..checksum(data)..(requestId and " "..requestId or ""))
    requestId=nil
    if elapsed>=nextSave then nextSave=(math.floor(elapsed/60)+1)*60 end
    if elapsed>=nextIncome then nextIncome=nextIncome+600*(math.floor((elapsed-nextIncome)/600)+1) end
    checkpointRequested=false
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Save campaign",nil,function()
    if ready and not terminal then checkpointRequested=true end
end)

local function tick(_,now)
    if not ready then
        log("resume "..boot.." "..worldStamp)
        return now+2
    end
    if terminal then
        if now-lastReport>=15 then
            log("debug ready session="..debugSession)
            status("heartbeat");lastReport=now
        end
        return now+2
    end
    local ok,err=pcall(function()
        local b=assert(base())
        depot.sync(b,now,false)
        local players=roster(b)
        local safe=reconcile(b,players)
        local busy=updateDisplays(now,players)
        landingTests.readATC(b)
        if landingTests.blocker and not landingTests.cancelling then
            local ok=pcall(landingTests.observeBlocker,b,now)
            if not ok then landingTests.blockerState="review" end
        end
        if safe and not busy and now>=pauseSyncUntil and landingTests.reloadPending then busy=landingTests.applyReload() end
        if safe and not busy and now>=pauseSyncUntil and landingTests.command then busy=landingTests.applyControl(b,now) end
        if now>=(landingTests.nextInbound or 0) then
            landingTests.nextInbound=now+2
            landingTests.inbound=landingTests.countInbound(b,now)
        end
        if safe and not busy and now>=pauseSyncUntil then busy=landingTests.realignPoll(b,now) end
        -- Start one test group per safe tick, without waiting for any
        -- previous test to land. All groups are observed concurrently.
        if landingTests.cancelling then
            busy=landingTests.cancelPoll(now,safe and now>=pauseSyncUntil,busy)
        elseif landingTests.active then
            local safeNow=safe and now>=pauseSyncUntil
            if landingTests.setup and safeNow and not busy then
                local mode=landingTests.setup;landingTests.setup=nil
                local ok,why=landingTests.setATC(b,mode=="AllSilent" or mode=="OccupiedSilent")
                if ok and (mode=="OccupiedNormal" or mode=="OccupiedSilent") then
                    local worked,result,reason=pcall(landingTests.spawnBlocker,b,now)
                    ok=worked and result;why=worked and reason or result
                    if ok then landingTests.waitBlocker=true end
                end
                if not ok then
                    landingTests.say("Suite setup failed: "..tostring(why))
                    landingTests.active[1]={phase="review"}
                    for j=2,#landingTests.cases do landingTests.active[j]={phase="skipped"} end
                    landingTests.requested=nil
                end
                busy=true
            end
            if landingTests.waitBlocker then
                if landingTests.blockerState=="occupied" then landingTests.waitBlocker=nil
                elseif landingTests.blockerState=="review" or landingTests.blockerState=="not_on_runway" or landingTests.blockerState=="cleared" then
                    landingTests.waitBlocker=nil;landingTests.requested=nil
                    landingTests.active[1]={phase="review"}
                    for j=2,#landingTests.cases do landingTests.active[j]={phase="skipped"} end
                    landingTests.say("Occupied runway not verified; test aborted.")
                end
            end
            if landingTests.requested and not landingTests.waitBlocker and not landingTests.setup and safeNow and not busy then
                local i=landingTests.requested
                local case=landingTests.cases[i]
                local ok,started,why=pcall(startSupplier,b,{action="aircraft",kind=case.types[1],quantity=1,testCase=case,testIndex=i,id="diagnostic"},now)
                if not ok or not started then
                    landingTests.active[i]=landingTests.active[i] or {phase="skipped"}
                    landingTests.say("Case "..i.." not dispatched: "..tostring(ok and why or started))
                end
                landingTests.requested=i<(landingTests.lastCase or landingTests.fighterCount) and i+1 or nil
                busy=true
                -- Unknown native spawn outcome: no further native spawns.
                if not ok or landingTests.active[i].phase=="review" then
                    landingTests.active[i].phase="review"
                    for j=i+1,#landingTests.cases do landingTests.active[j]={phase="skipped"} end
                    landingTests.requested=nil
                end
            end
            local finished=not landingTests.requested
            for i,t in pairs(landingTests.active) do
                local previous=t.phase
                local ok,err=pcall(landingTests.poll,b,now,safeNow,busy,t)
                if not ok then t.phase="review";landingTests.say("Case "..i.." observation error: "..tostring(err)) end
                if previous~="retiring" and t.phase=="retiring" then busy=true end
                if t.phase~="complete" and t.phase~="skipped" then finished=false end
            end
            if finished and landingTests.blocker then
                finished=false
                if safeNow and not busy and landingTests.blockerState=="occupied" then
                    landingTests.clearBlocker(now);busy=true
                end
            end
            if finished then
                landingTests.results=landingTests.active
                landingTests.active=nil
                landingTests.say("Parallel suite finished")
                landingTests.publish()
            end
        end
        -- Always track and settle real deliveries, even during a diagnostic
        -- run or cancellation. Native mutations remain serialized per poll.
        busy=debugPoll(b,now,safe and now>=pauseSyncUntil,busy)
        if now>=(landingTests.nextReport or 0) then
            landingTests.nextReport=now+5
            landingTests.publish()
            landingTests.airfieldReport()
            landingTests.moduleStatus()
            landingTests.runwayReport(b,now)
        end
        -- Observe defenders even when native mutations are deferred. One
        -- new/retired group per safe poll, never during isolated diagnostics.
        if garrison.poll(players,now,safe and not busy and now>=pauseSyncUntil and next(players)~=nil) then busy=true end
        if territoryCapture.poll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end
        if safe and not busy and now>=pauseSyncUntil and territoryCapture.syncNative(now) then busy=true end
        -- Enemy Red air manifest: observe existing flights and poll for new sorties.
        if enemyAir.poll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end
        -- Enemy counter-deliveries: poll for counter-group launches.
        if enemyAir.deliveryPoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end
        -- Preserve the normal bridge heartbeat while tests are active.
        if now-debugLastReport>=5 then log("debug ready session="..debugSession);debugLastReport=now end
        -- Always remove unowned native inventory, even when an unclaimed
        -- pilot blocks ordinary positive stock synchronisation.
        local stock=Fleet.counts(fleet)
        publish(b,stock,safe and now>=pauseSyncUntil)
        if safe and now>=pauseSyncUntil then
            if not busy and not rampDisabled and now>=nextRamp and not arrivalActive(b) then
                nextRamp=now+15
                local list,keep,reserved=reserve(b)
                local tried,waiting,reasons={},{},{}
                for _,r in ipairs(fleet.records) do
                    if r.state=="available" and not r.display and not r.noDisplay and (r.homeStand or not tried[r.kind]) then
                        tried[r.kind]=true
                        local info=spec(r.kind)
                        if info then waiting[#waiting+1]={r=r,rad=info.rad}
                        else r.noDisplay=true;warn("no model descriptor "..r.kind) end
                    end
                end
                -- Legacy refreshRamp allocated the largest airframes first.
                table.sort(waiting,function(a,b)
                    if (a.r.homeStand~=nil)~=(b.r.homeStand~=nil) then return a.r.homeStand~=nil end
                    if a.rad~=b.rad then return a.rad>b.rad end
                    return a.r.id<b.r.id
                end)
                local spawned=false
                for _,v in ipairs(waiting) do
                    local made,why=create(b,v.r,now,list,keep,reserved)
                    if made then nextRamp=now+2;spawned=true;lastRampReport="";break end
                    reasons[#reasons+1]=v.r.kind..": "..tostring(why or "unavailable")
                end
                if not spawned and #waiting>0 then
                    local report="ramp waiting: free compatible stands="..#list..
                        " large reserve="..tostring(reserved.large and reserved.large.id or "-")..
                        " plane reserve="..tostring(reserved.plane and reserved.plane.id or "-")..
                        " | "..table.concat(reasons,"; ")
                    if report~=lastRampReport then log(report);lastRampReport=report end
                end
            end
        end
        if checkpointRequested or math.floor(now-started)>=math.min(nextSave,nextIncome) then depot.sync(b,now,true) end
        checkpoint(now)
        if now-lastReport>=15 then status("heartbeat");lastReport=now end
    end)
    if not ok then warn("poll error: "..tostring(err)) end
    return now+2
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle straight-in landing",nil,function()
    landingTests.straightIn=not landingTests.straightIn
    trigger.action.outTextForCoalition(BLUE,"Normal arrival straight-in request: "..tostring(landingTests.straightIn),10)
end)
-- Only the installed local host hook can forward the bounded module source.
function StasiDebug.reloadArrival(session,id,kind,source)
    if session~=debugSession or type(id)~="string" or #id~=32 or not id:match("^[a-f0-9]+$") then return "wrong session" end
    if debugSeen[id] then return "duplicate" end
    if (kind~="Arrival" and kind~="Rollback") or type(source)~="string" or #source>16384 or
        (kind=="Rollback" and #source~=0) or (kind=="Arrival" and (#source==0 or source:byte(1)==27)) then return "invalid" end
    -- Keep comparisons and existing deliveries on the same policy generation.
    if not ready or terminal or landingTests.active or landingTests.blocker or landingTests.command or
        landingTests.reloadPending or #debugQueue>0 or aircraftCount()>0 then
        landingTests.ack(id,"rejected","Wait for idle campaign before reloading arrival policy");return "limit"
    end
    for _,flight in pairs(debugFlights) do
        if not flight.finished then landingTests.ack(id,"rejected","Wait for existing deliveries");return "limit" end
    end
    for _,order in pairs(paid) do
        if not order.done then landingTests.ack(id,"rejected","Wait for cargo settlement");return "limit" end
    end
    debugSeen[id]=true
    landingTests.reloadPending={id=id,kind=kind,source=source}
    landingTests.ack(id,"queued","Validating arrival policy at next safe tick")
    return "queued"
end
-- Only the existing authenticated host bridge can start diagnostics.
function landingTests.control(id,kind,quantity,manifest)
    if quantity~=1 or (manifest and manifest~="") or not ({Normal=true,Silent=true,RapidOn=true,RapidOff=true,Runway04=true,Runway22=true,RunwayAuto=true,AlignOn=true,AlignOff=true})[kind] then return "invalid" end
    if not ready or terminal or landingTests.command or landingTests.reloadPending then
        landingTests.ack(id,"rejected","Airfield control unavailable");return "limit"
    end
    debugSeen[id]=true;landingTests.command={id=id,kind=kind}
    landingTests.ack(id,"queued","Awaiting safe airfield control tick")
    return "queued"
end
function landingTests.submit(id,kind,quantity,manifest)
    local pair=landingTests.transportCases[kind]
    if not (pair or ({All=true,AllNormal=true,AllSilent=true,OccupiedNormal=true,OccupiedSilent=true})[kind]) or quantity~=1 or (manifest and manifest~="") then return "invalid" end
    local function reject(reason)
        log("debug ack session="..debugSession.." id="..id.." result=rejected detail="..reason)
        return "limit"
    end
    if not ready or terminal or landingTests.command or landingTests.reloadPending then
        return reject("Campaign or airfield control unavailable.")
    end
    if landingTests.active or landingTests.blocker then
        return reject("A diagnostic run is already active. Finish or cancel that run first.")
    end
    -- Ordinary ferry flights and cargo orders are independent of diagnostics.
    -- Do not require an empty runway, ramp, delivery queue or cargo ledger.
    if debugTotal>=500 then return reject("debug command limit") end
    debugSeen[id]=true;debugTotal=debugTotal+1
    landingTests.run=id;landingTests.active={};landingTests.results=nil;landingTests.requested=pair or 1;landingTests.cancelled=nil
    landingTests.lastCase=pair or landingTests.fighterCount
    for i=1,#landingTests.cases do
        if i<landingTests.requested or i>landingTests.lastCase then landingTests.active[i]={phase="skipped"} end
    end
    -- Single transport pairs use the existing ATC setting, so normal/silent
    -- comparisons don't need a second suite or a blocker.
    landingTests.setup=not pair and kind~="All" and kind or nil
    landingTests.blockerState="none";landingTests.waitBlocker=nil
    landingTests.publish()
    -- Diagnostic receipts are not persisted in campaign outcomes.
    log("debug ack session="..debugSession.." id="..id.." result=applied detail="..(pair and "One paired transport landing test queued" or "Five parallel landing tests queued"))
    return "queued"
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle supplier approach",nil,function()
    compactEnabled=not compactEnabled
    trigger.action.outTextForCoalition(BLUE,"Next supplier approach: "..(compactEnabled and "Compact" or "Terrain planned"),10)
end)
for _,choice in ipairs({"automatic","04","22"}) do
    local value=choice
    missionCommands.addCommandForCoalition(BLUE,"Stasi | Supplier runway "..value,nil,function()
        supplierOptions.runway=value
        trigger.action.outTextForCoalition(BLUE,"Next supplier runway preference: "..value..". DCS ATC retains control.",10)
    end)
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle experimental direct speed",nil,function()
    supplierOptions.directSpeed=not supplierOptions.directSpeed
    trigger.action.outTextForCoalition(BLUE,"Experimental direct speed for next arrivals: "..tostring(supplierOptions.directSpeed)..". Native controller call; untested in live DCS.",10)
end)
missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle supplier round trip",nil,function()
    supplierOptions.roundtrip=not supplierOptions.roundtrip
    trigger.action.outTextForCoalition(BLUE,"Next paid cargo route: "..(supplierOptions.roundtrip and "Round trip" or "Direct landing"),10)
end)
missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle visual arrival flares",nil,function()
    visualArrivalFlares=not visualArrivalFlares
    trigger.action.outTextForCoalition(BLUE,"Visual signal flares: "..tostring(visualArrivalFlares),10)
end)
missionCommands.addCommandForCoalition(BLUE,"Stasi | Shared fleet",nil,function()
    local ok,line=pcall(status,"status")
    if ok then trigger.action.outText(line,15) end
end)
timer.scheduleFunction(tick,{},started+2)
log("resume "..boot.." "..worldStamp)
