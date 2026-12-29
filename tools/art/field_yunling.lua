-- Aseprite -b --script-param build=1 --script tools/art/field_yunling.lua
-- Authoring sheet, 8 x 6 at 32 px. Coordinates are local to each tile.
-- People: head x8..23 y3..14, coat x6..24 y14..23, boots y23..28,
-- silhouette/gear x2..29. Keep crown, face and hands out of UI corners.
local dir='assets/art/yunling/field'
local src=dir..'/night.aseprite'
local png=dir..'/night.png'
local function export()
  local s=assert(app.open(src))
  assert(s.width==256 and s.height==192 and #s.layers>=5 and #s.frames==1)
  local flat=Image(s.spec)
  flat:drawSprite(s,1)
  flat:saveAs(png)
  local copy=Image{fromFile=png}
  local count=0
  for i=0,47 do
    local n=0
    for y=i//8*32,i//8*32+31 do for x=i%8*32,i%8*32+31 do
      local c=flat:getPixel(x,y)
      if app.pixelColor.rgbaA(c)>0 then
        assert(copy:getPixel(x,y)==c,'PNG mismatch')
        n=n+1
      else assert(app.pixelColor.rgbaA(copy:getPixel(x,y))==0) end
    end end
    assert(n>12,'empty tile '..i)
    count=count+n
  end
  print('YUNLING: reopened and compared 48 tiles, '..#s.layers..' layers, '..count..' visible pixels')
  s:close()
end
if app.params.build~='1' then export() return end
if not app.fs.isDirectory(dir) then app.fs.makeAllDirectories(dir) end
local s=Sprite(256,192,ColorMode.RGB)
s.gridBounds=Rectangle(0,0,32,32)
local names={'01 Contact','02 Silhouette','03 Local colour','04 Joinery and wear','05 Window and tungsten','06 Rain glints'}
local images={}
for i=1,#names do images[i]=Image(s.spec) end
local ox,oy,layer=0,0,1
local function tile(i) ox,oy,layer=(i%8)*32,(i//8)*32,1 end
local colors={}
local function ink(c)
  if not colors[c] then
    colors[c]=app.pixelColor.rgba(tonumber(c:sub(1,2),16),tonumber(c:sub(3,4),16),tonumber(c:sub(5,6),16),tonumber(c:sub(7,8),16) or 255)
  end
  return colors[c]
end
local function box(x,y,w,h,c)
  assert(x>=0 and y>=0 and x+w<=32 and y+h<=32 and w>0 and h>0,'out of tile '..ox..','..oy..' at '..x..' '..y..' '..w..' '..h)
  local v=ink(c)
  for j=y,y+h-1 do for i=x,x+w-1 do images[layer]:drawPixel(ox+i,oy+j,v) end end
end
local function line(x,y,w,c) box(x,y,w,1,c) end
local function dot(x,y,c) line(x,y,1,c) end
local function stroke(x,y,X,Y,c,w)
  local n=math.max(math.abs(X-x),math.abs(Y-y),1)
  for t=0,n do box(math.floor(x+(X-x)*t/n+0.5),math.floor(y+(Y-y)*t/n+0.5),w or 1,w or 1,c) end
end
local K='080f1c'
local function rows(x,y,str,pal,outline)
  local scan={}
  for r in str:gmatch('%S+') do scan[#scan+1]=r end
  for pass=outline and 1 or 2,2 do
    for j,r in ipairs(scan) do for i=1,#r do
      local k=r:sub(i,i)
      if k~='.' then
        local a,b=x+i-1,y+j-1
        if pass==1 then layer=2 box(a-1,b-1,3,3,K)
        else
          local col=assert(pal[k],k)
          layer=type(col)=='table' and col[1] or 3
          dot(a,b,type(col)=='table' and col[2] or col)
        end
      end
    end end
  end
end
local function shade(x,y,w)
  layer=1 line(x+2,y-1,w-4,'030a1590') box(x,y,w,2,'030913c0') line(x+3,y+2,w-6,'09122278')
end
-- Matt enamel set into wet concrete. Edge is a single cut, not a frame.
local floors={
 {'19324a','203d56','284860','305570','406d88','101e32'},
 {'402e2d','4d3730','573e32','644a3a','886048','251e25'},
 {'312946','3b3153','46395e','53436a','6f5786','1d1a31'},
 {'131f2c','172534','1b2b39','223546','2f4556','0c1722'}}
for i,p in ipairs(floors) do
  tile(i-1) box(0,0,32,32,p[6]) layer=2 box(0,0,31,31,p[2])
  box(0,0,31,3,p[3]) box(0,3,2,24,p[3]) line(0,30,31,p[1])
  layer=3 box(0,23,30,7,p[1]) box(0,20,13,3,p[1]) box(20,22,8,1,p[1])
  line(0,21,8,p[2]) line(3,23,12,p[2]) line(16,25,14,p[2]) line(25,24,6,p[2])
  box(22,3,8,2,p[3]) box(26,5,4,3,p[3]) line(2,3,8,p[3])
  layer=4 line(2,0,25,p[4]) line(0,1,3,p[4]) line(0,29,4,p[6]) line(0,28,2,p[6])
  line(28,1,3,p[1]) line(29,0,2,p[6]) line(5,25,6,p[3]) line(0,26,4,p[3])
  line(20,26,4,p[3]) line(23,27,7,p[3]) line(10,28,7,p[2])
  layer=6 line(3,0,8,p[5]) line(3,25,3,p[4]) line(27,7,3,p[4])
end
local weapons={[[
 ..........aaa
 .........aahh
 ........aahh.
 .......aahh..
 ......aahh...
 ..a..aahh....
 ..aa aahh.....
 ...aaah......
 ....aa.......
 ...ahaa......
 ..ah..aa.....
 .ah..........
 .h...........]],[[
 ...aaaaaa....
 ..haaaaaah...
 .hhhaaaahhh..
 .hh.haah.hh..
 ....haah.....
 .....ah......
 .....ah......
 .....ah......
 .....ah......
 .....ah......
 ....haah.....
 ....hhhh.....]],[[
 ......a......
 .....aaa.....
 ....aaha a....
 ......h......
 ....aahaa....
 ..aahahahaa..
 .ahh.aha.hha.
 ah...aha...ha
 a....aha....a
 .hh..aha..hh.
 ...hhahahh...
 .....aha.....
 .....hhh.....]]}
for i,r in ipairs(weapons) do
  tile(i+3)
  local c=({'64b4e2','eea261','bb90e0'})[i]
  rows(9,9,r:gsub(' ',''),{a={5,c},h={4,({'488cbe','cc7745','9465c9'})[i]}})
end
tile(7) layer=3 line(4,18,21,'07162655') line(7,19,14,'07162666')
layer=6 line(9,15,10,'95b9cb45') line(6,16,3,'9dd3df4a') line(19,16,4,'96c5dd55') line(7,18,5,'96c5dd44') line(15,18,6,'accde254') line(11,17,3,'b8dade58') line(22,5,4,'a2cadc3e')
-- Old brick course: continuous parapet, cold steel casement, gooseneck bulb, drainpipe and creeper.
for i=8,12 do
  tile(i) box(0,0,32,32,'0a121e')
  layer=2 box(0,1,32,6,'2d4150') line(0,1,32,'506579') line(0,6,32,'1b2c3d')
  box(0,9,32,19,'101b29')
  for j=0,3 do for k=0,3 do
    local a=k*11-j%2*5
    local x=math.max(0,a) local w=math.min(32,a+10)-x
    if w>0 then
      local y=9+j*5
      layer=3 box(x,y,w,4,({'1b2b39','233242','202d3a','202c3c','1a2636'})[(j*3+k*2+i)%5+1])
      layer=4 line(x,y,w,'43556a65')
      if w>6 then line(x+2,y+2,(k+j)%3+2,'10192b60') end
    end
  end end
  layer=4 line(0,29,32,'223041') line(0,27,32,'0c16238c') box(7,1,1,6,'172635') line(8,2,8,'3c5060')
  line(24,4,6,'233545') line(20,5,6,'233545') box(26,7,2,12,'060d1650') box(2,8,1,8,'0c172455')
  layer=6 line(0,1,6,'657886') line(9,1,12,'72889a') line(18,3,4,'455e70') line(11,29,7,'375064')
  if i==9 then
    layer=4 box(3,7,26,20,K) box(4,8,24,17,'354552') box(5,9,22,16,'111b27')
    layer=5
    for x=6,21,5 do
      box(x,10,4,5,'427088') box(x,11,3,4,'6592a4') box(x,16,4,8,'34556b') box(x,16,3,4,'54849e')
      line(x,16,3,'83b3c3') line(x,14,3,'72a3bb')
    end
    box(17,10,1,14,'adced841') box(11,18,2,6,'92afc240') box(20,20,6,4,'182f43') box(18,22,2,2,'182f43')
    line(3,25,26,'476279') line(5,26,21,'283d4b') layer=6 line(5,25,9,'7292a1') line(16,25,4,'a6c1c7')
  elseif i==10 then
    layer=4 box(13,6,6,5,K) box(15,4,2,5,'455568') line(15,4,12,'0b1726') line(27,3,5,'0b1726')
    layer=5
    for j=0,18 do local w=math.min(14,5+j//2) line(16-w,11+j,2*w,'ffa95a'..string.format('%02x',62-j*3)) end
    box(12,9,8,2,'182331') box(10,11,12,2,'111b25') line(11,11,8,'70513e') line(11,13,10,'f4a157')
    box(13,14,6,2,'ffbc67') box(14,14,4,3,'ffe6ac') line(15,17,2,'ffb760')
    line(10,19,7,'86614a') line(18,19,3,'68493b') line(13,24,5,'694637')
    layer=6 line(14,14,4,'fff7d9') line(12,29,6,'855943') line(20,29,3,'765442')
  elseif i==11 then
    layer=4 box(9,0,7,29,K) box(10,0,4,29,'2e4351') box(10,0,1,29,'647784') box(13,0,1,29,'17283c')
    for j=5,25,10 do box(8,j,9,4,K) box(9,j,7,2,'515762') line(10,j,3,'86796d') end
    layer=6 line(9,1,5,'8594a0') line(10,8,2,'596f79') line(10,29,4,'536579')
  elseif i==12 then
    layer=5 stroke(22,0,18,17,'0e1b22') stroke(19,11,12,17,'0e1b22') stroke(21,5,27,10,'0e1b22')
    for _,v in ipairs{{15,2},{21,1},{24,4},{17,6},{21,9},{14,11},{17,16},{10,16},{26,9},{8,28},{20,27}} do
      local x,y=v[1],v[2] box(x,y,4,2,'183137') line(x+1,y+2,2,'15282d') line(x,y,2,'39534e') dot(x+1,y+1,'2c4643')
    end
  end
end
for i=13,14 do
  tile(i) local c=i==13 and '80bddf' or 'ffad58'
  layer=5
  for y=0,27 do
    local w=(i==13 and 10 or 6)+y//6
    line(16-w,y,w*2,c..string.format('%02x',48-y))
    if y%4==1 then line(16-w+y%3,y,w,c..'3a') end
    if i==13 and y<18 then for x=10,21,5 do line(x,y,3,'a1cde31c') end end
  end
  layer=6
  for _,v in ipairs{{9,1,5},{16,1,6},{13,3,5},{17,4,3},{9,6,7},{12,10,3},{18,11,3},{14,17,5},{8,18,4},{17,23,5},{13,26,4}} do
    line(v[1],v[2],v[3],c..(v[2]<7 and '88' or '50'))
  end
end
tile(15) layer=3 box(4,23,23,5,'060e1a60') layer=4
for x=6,24,3 do box(x,24,1,3,'070e1c88') box(x+1,24,1,3,'7197a342') end
layer=6 line(5,28,20,'adc6cf33')
-- Chen Mo: cap ribs, brass rim, circular lamp, work jacket, canvas belt and open-ended spanner.
local man={k=K,d='112135',b='164472',B='276bad',u={4,'4f97ca'},s={5,'95d4e6'},a='87512f',y='cf8126',Y={4,'f6ba39'},h={5,'ffe581'},p='ae6543',P={4,'e89a65'},f={5,'ffcf90'},w={6,'fff5ca'},g='405469',G={4,'7894a7'}}
tile(16) shade(5,27,22)
rows(4,3,[[
 .........aYYYa
 .......yYhhYhYYy
 ......yhhYYyYYYYy
 .....yhhYYYyYYYggy
 .....YhYYYYyYYgwwsy
 ....yYYyyyyyyygwwGy
 ....aayYYYYYYYyGGyYY
 .....kkaayyyyyyyyyya
 .....kpkddpppppppd
 .....kPPkPfPkPfPkd
 ......kpPffPPPPPPp
 .....dBkkpPPPPppk
 ...suBBBdkkkkkkbBbd
 ..uBBBubBBgPygBBBbbd
 ..uBBbkbBbGbbbbuBbbd
 .dBBbbkbBBgbbbbkbBBd
 .bbbdkbBBBgBuuBkdBBbk
 .gGGdkaaaahyaaaakgGgd
 ..PpakaaPgGGaaaaakpPp
 ..ppkdgbbbkbbbdkk.kp
 .....dbBBbkdbbd
 .....dBBbdkdbbbd
 .....dgGgdkdgGgd
 ....dggggdkdggggd
 ....dkkkkk.kkkkkk]],man,true)
rows(23,15,[[.G..s
 Gg..sG
 GggGsG
 .GGGg
 ..Gg
 ..Gg
 .Gg
 .g]],man,true)
-- Three distinct threats: cleaver, bow and broad signalman's shield.
local foe={k=K,d='131c2c',g='293749',G={4,'465769'},h={5,'8398a4'},s={6,'b0c4cb'},r='622838',R={4,'a83f37'},a={5,'f36940'},w={6,'ffbb78'},o='885638',y={5,'db914c'}}
tile(17) shade(5,27,22)
rows(3,4,[[
 .........GGGGG
 .......hGGggggG
 ......hGgggggggd
 ......GGgggdddddd
 .....hGgddddddddd
 .....Gggkkkdddkkk
 .....dgkkRakkkaRk
 ......dkdkkggkkdk
 ......dgdgGgggdd
 .....rRdgdgdgddr
 ...GaRRrrkkkkrRRrG....h
 ..hgggRRRRRRRRrrggG..hG
 .GgggdgrrrRrrrkdggg.hhG
 .GdgdkGgddrRrdkdGGg.hGg
 gggddkgGgddrrdk.ggg.hGd
 dggdk.Ggdddkrdk.ddd.hGd
 .gGdkooooGGoook.kgg.hGd
 .dgdkdggggggddk..ddoGGg
 ..kkdggggkkgdddk.gggo
 ....dgggdkkggdd...do
 ....dGggdk.dGgd....d
 ....ddggd..ddgd
 ...dgggdd..dgggd
 ...dkkkkk..kkkkk]],foe,true)
tile(18) shade(4,27,23)
rows(3,4,[[
 .........hGGG
 ........hGgggG
 .......GGgggggg
 ......hGggddgggd
 .....hGgddddddggd
 .....Ggdddkkkddgd
 ....GGgdkkRRakddd
 ....Gggkkkwwakddd
 ....gggdkdkkdkddg
 ...gGGggddggdddggg
 ..hGgghggdddddggggg
 ..GggddggGhrGGggdggd
 ..ggdddgggrrrggddddd
 .ggddddggrRRrdgdddggd
 .dggdkgGgrgrrddkkgggd
 ..dgggggggrddddggggd
 ...ddggdggGggddggdd
 ....dggddddddggddd
 ...gGgddgdddddggddd
 ..GGgddggdkggddggddd
 .gggddgggkkgggddggddd
 ....dgggd..dgggd
 ....ddddd..ddddd
 ...dgggdd..dggggd]],foe,true)
rows(3,16,[[
 ...........s
 ..........hhh
 ...........G
 h.........oGo.........h
 .hG.....oooGooo.....Gh
 ..GhhhhGgddGddgGhhhhG
 ....Gggd..oGo..dggG
 .......Gg.oGo.gG
 .........GGGGG
 ..........ddd]],foe,true)
tile(19) shade(3,27,26)
rows(2,3,[[
 ..........hoooooh
 ........hyyoGgoooyy
 .......hGgggGgggggGo
 ......hGggggGgggggggd
 ......GggdddGddddgggd
 .....hGGoooyyyyyyooGGg
 .....gddkkkkkkkkkkkddg
 ......dkrRaaaRaaaRrkd
 ......dggdkGgggGkdggd
 .....ogggdGgdgdgGdggoo
 ...hyoygggGgdgdgGggyooyy
 .hGGggyooggdddddggoyogggGG
 hGGggggyyookkkkkooyygggggGG
 Ggdddddggooyyyyyooggddddddg
 drrrRRrdgggGgggGgggdrRRrrrd
 .gGGggdggggGdddGggggdgGGgg
 .gggggkggggGgggGggggkggggg
 .drrrdkddddGdddGddddkdrrrd
 .gGGggkkooooyyyyooookgGGgg
 .gggggkdgggggggggggdkggggg
 .dddddkdgGGgdkdgGGgdkddddd
 .......dggggdkdggggd
 .......dGGggdkdGGggd
 ......dgGGggdkdggGGgd
 ......dkkkkkk.kkkkkkd]],foe,true)
local npc={k=K,d='1e2b32',g='3e514b',G={4,'6f805c'},h={5,'a2af7e'},o='845637',y={4,'bc8043'},Y={5,'e2b565'},s={6,'ffdb9c'},p='bf7956',P={4,'f0b982'},r='803b2b',R={4,'c45034'}}
tile(20) shade(4,27,24)
rows(3,4,[[
 .........hGGGGG
 .......hGGGGgggg
 ......hGGGGgggggd
 .....hGGggggggggd
 .....ggddGGGGGGGGGG
 .....ddkdddddggggggg
 .hYYodkkppppppppk
 YooyodkpPPPkPPPkP
 Yyyyo.kpPPPPPPPPp
 Yoyyo..dkpkkppkkk
 yYyyoggrRRRrrppp
 yoYyoGggrrRRRRrrg....Y
 yoYoGhgggyrRRrgGgd...y
 yoYoGGGggyggRrgGggd..y
 ooygGGgggygGRrgdgGg..y
 .oogggdggyggRggdgggppYp
 .ooggggGgygggggdggdppy
 ...gpppoyYYYyyoyyd...y
 ...gpppoyyyoyyoyyd...y
 ....gggggGGggggggd...y
 ....ggdddddddddggd...o
 .....dgggd..dgggd....o
 .....dgggd..dgggd....o
 ....dggggd..dggggd...o]],npc,true)
-- Shipping crate, porcelain switch cabinet, enamel first-aid box.
tile(21) shade(3,26,26) layer=2 box(3,8,26,19,K) box(5,6,22,2,K)
layer=3 box(4,10,24,16,'674431') box(5,8,22,3,'ad7240') line(6,7,20,'d19550')
for y=12,24,4 do box(4,y,24,3,'895335') line(6,y,18,'ac7349') line(12,y+2,6,'714326') end
layer=4 line(4,10,24,'dc9b57') line(4,11,24,'3f2727') line(4,25,24,'4b2a24')
stroke(9,23,21,13,'583426',3) stroke(9,22,21,12,'ba7942',2)
for _,x in ipairs{6,23} do box(x,8,3,18,'33333a') box(x,9,1,15,'6a6253') line(x,10,3,'999181') dot(x+1,13,'b99567') dot(x+1,23,'c69057') end
box(12,9,7,6,'392826') box(13,10,5,4,'a68a57') layer=5 line(13,10,5,'ffcf7d') box(15,12,1,2,K) box(18,19,4,4,'cfb27a') line(19,20,2,'a94637') line(5,7,8,'e9b373')
for i=22,23 do
  tile(i) shade(4,26,24) layer=2 box(5,6,22,21,K) box(6,5,20,1,K)
  layer=3 box(6,7,20,18,i==22 and '385359' or '6d7771') box(7,6,18,2,'8aa4a5') box(7,9,16,15,'20303a')
  box(8,10,14,13,i==22 and '4c6768' or 'abb7a6') line(6,8,19,'29404e')
  layer=4 box(24,14,1,5,'cba364') line(9,21,5,'3e4d4d') line(10,22,5,'354348') line(7,6,7,'c2cccc')
  if i==22 then
    box(9,11,5,4,'192633') box(10,11,3,2,'a9d2cc') box(16,11,5,3,'213547') line(17,12,3,'62e2f9')
    rows(14,15,'...aa ..aa .aa aaaaa ..aa .aa a',{a={5,'ffcf62'}})
    layer=5 box(3,11,2,11,'26343f') box(4,10,1,4,'907953') line(3,22,3,'6e6250')
  else layer=5 box(13,11,4,9,'b32f33') box(10,14,10,3,'b32f33') line(13,11,3,'fa6d51') end
end
-- Insulators, trap teeth, pressure valve and copper winding.
for i=24,27 do
  tile(i) shade(3,25,26) layer=2 box(3,17,26,9,K) box(5,15,22,2,K) layer=3 box(4,18,24,6,'394657') line(4,18,24,'788187')
  for x=5,25,5 do box(x,20,3,3,'101a27') line(x,20,2,'b85532') end
  if i==24 then
    for x=5,25,10 do box(x,10,3,10,'262b34') for j=9,15,3 do line(x-1,j,5,'bec3b5') line(x-1,j+1,5,'586877') end end
    layer=5 stroke(8,13,11,11,'ff9158') stroke(11,11,10,16,'ff9158') stroke(10,16,14,13,'ff9158') stroke(19,12,22,15,'ffcc8b') stroke(22,15,24,11,'ff8252')
  elseif i==25 then
    for x=6,24,6 do local y=x%4==0 and 7 or 10 rows(x-1,y,'..h ..h .sh .sh .shg .shg sshgg sshgg sshgg .r.r',{s='627281',g='323b4c',h={5,'c6d1c7'},r={5,'df5334'}},true) end
  elseif i==26 then
    box(8,12,16,7,'695042') box(11,8,10,10,'314153') line(8,14,16,'cb8754')
    rows(8,5,'....aaaaaaa ..aa...r...aa .a.....r.....a a......r......a arrrrrrhrrrrrra a......r......a .a.....r.....a ..aa...r...aa ....aaaaaaa',{a={5,'dc5135'},r={4,'a63128'},h={6,'ffd996'}},true)
  else
    box(11,5,10,14,'232431') for y=6,16,3 do box(9,y,14,2,'b15c35') line(10,y,9,'f19547') line(12,y,3,'ffcf75') end
    layer=5 line(12,4,8,'b7e7eb') stroke(8,6,4,12,'95d4fb') stroke(4,12,7,11,'c0eeff') stroke(7,11,5,16,'a6c8e6') stroke(23,9,27,12,'95d4fb')
  end
end
-- Three portals: lit exit canopy, deep violet stairwell and paired cyan induction arch.
for i=28,30 do
  tile(i) shade(2,27,28) local lamp=({'63e9b4','c09aff','72e5f4'})[i-27]
  layer=2 box(4,6,24,22,K) box(6,4,20,2,K) box(2,25,28,3,K)
  layer=3 box(5,7,22,19,'344556') box(8,9,16,17,'101927') line(5,7,22,'879093') box(6,10,1,13,'516878')
  layer=4 box(9,11,14,14,({'173c39','302846','133843'})[i-27])
  for y=15,25,3 do local w=(y-15)//3 line(11-w,y,10+2*w,'566074') line(11-w,y+1,10+2*w,'162231') end
  layer=5 line(6,8,20,lamp) box(10,5,12,2,lamp) line(12,5,8,'fffee1') box(8,11,1,13,lamp) box(23,11,1,13,lamp)
  if i==28 then rows(11,11,'.....aa ......aa aaaaaaaaa aaaaaaaaa ......aa .....aa',{a={5,lamp}},true)
  elseif i==29 then rows(11,11,'aa.....aa .aa...aa ..aa.aa ...aaa ....a',{a={5,lamp}},true)
  else rows(11,11,'..aaaaa .a.....a a.......a a..aaa..a a..aaa..a a.......a .a.....a ..aaaaa',{a={5,lamp}},true) end
  layer=6 line(9,26,14,lamp) line(11,29,5,lamp..'77') line(18,29,3,lamp..'77')
end
tile(31) shade(7,25,18)
rows(8,6,[[.....gggggg
 ....hyYYYYyg
 ....gggggggg
 ...gGGGGGGGGg
 ..gYyyyyyyyyYg
 ..hggggggggggg
 ..gGgkkkkkkgGg
 ..gGkYYhhYYkgG
 ..gkYYkkkYYYkg
 ..gkYYkkkYYYkg
 ..gkYYhhhkYYkg
 ..gkYYYYYkYYkg
 ..gGkYYYYYYkgG
 ..gGgkkkkkkgGg
 ..gGGGGGGGGGgg
 ..hyyyyyyyyyyg
 ..gYyyyyyyyyYg
 ...gggggggggg]],{g='554236',G='89633b',Y='ecc05b',h={5,'ffed9b'},y='cb832c',k=K},true)
-- Water / peat / slag / ice / vapour / flame. No text in the world.
for i=32,37 do
  tile(i) box(0,0,32,32,({'10273c','192d2d','2b1d28','28475c','243141','2d222c'})[i-31])
  layer=2
  if i==32 or i==33 or i==35 then
    for y=2,29,5 do local x=(y*7)%14 line(x,y,12,'5985984a') line(x+4,y+1,10,'08132877') line(x+12,y-1,6,'54799477') end
  end
  if i==32 then
    layer=5 for y=10,21,5 do for x=5,21,8 do line(x,y,4,'619aba') line(x+4,y+1,4,'3e718c') end end
  elseif i==33 then
    layer=4 for _,v in ipairs{{6,12},{11,25},{23,7},{20,22}} do local x,y=v[1],v[2] line(x-3,y,8,'465738') line(x-1,y+1,6,'758044') stroke(x,y,x-3,y-5,'768951') stroke(x+1,y,x+3,y-4,'546b49') box(x,y-6,1,5,'a0a360') end
  elseif i==34 or i==35 then
    for _,p in ipairs{{0,8,9,12},{9,12,16,10},{16,10,26,19},{26,19,30,18},{13,0,16,10},{26,19,17,30},{9,12,4,21},{4,21,6,29}} do
      layer=3 stroke(p[1],p[2],p[3],p[4],i==34 and 'a13d2c' or '407593',2)
      layer=5 stroke(p[1],p[2],p[3],p[4],i==34 and 'ff8a39' or '98d2e0')
    end
    layer=6 if i==35 then stroke(14,21,25,5,'6b99ab',2) stroke(18,21,28,6,'91bdce') else line(14,10,4,'ffc365') line(24,19,3,'ffed90') end
  elseif i==36 then
    for x=7,23,8 do for j=0,15 do local a=x+math.floor(math.sin(j*0.48)*2) line(a,7+j,3,'7194a5') line(a,7+j,1,'b6c9cc') end end
    layer=5 line(5,25,17,'759099') line(10,27,17,'5b6d7b')
  else
    for _,v in ipairs{{6,13},{17,10},{11,5}} do rows(v[1],v[2],'....r ...rr ...ro ..roo r.rooo. rrooyo. rroyyoo. royyyorr royyhyor .oyhhyo ..oyyo',{r='a83a30',o={4,'ef612a'},y={5,'ffab3e'},h={6,'fff5a0'}}) end
    layer=5 line(9,24,13,'c64628') line(13,26,8,'f58035') line(4,26,6,'8c3729')
  end
end
tile(38) shade(4,23,24) layer=2 box(4,9,24,15,K) layer=3 box(5,10,22,13,'be9158') box(6,11,20,11,'efd087')
layer=4 stroke(6,21,13,15,'a9784a') stroke(18,15,25,21,'a9784a') stroke(5,11,15,18,'865038') stroke(16,18,26,11,'865038')
layer=5 for y=0,6 do local w=math.floor(y*1.5) line(6+w,10+y,20-w*2,'ffecac') end
box(14,16,4,4,'b63227') line(15,16,2,'fc7954') layer=6 line(6,10,13,'fffbd6')
-- Fold at upper right; badges at 32px origin are cropped to 10x10 by the view.
tile(39) layer=2 for y=0,9 do line(22+y,y,10-y,K) end layer=5 for y=1,7 do line(22+y,y,9-y,'ffbc43') end layer=6 line(23,1,8,'fff6bc') line(27,4,3,'ffda6c')
local signs={
 {'..aaaa .aa..aa .aa..aa aaaaaaaa aaakkaaa aaakkaaa aaaaaaaa','ffab5b'},
 {'aa...aa aa...aa ..a.a.. ...a... ..a.a.. aa...aa aa...aa','ff6d48'},
 {'........ aa....aa .aaaaaa. ..a..a.. .a....a. ........','a1b5c2'},
 {'...a... ...a... aa.a.aa ..aaa.. ..aaa.. .a...a. a.....a','ffe88c'},
 {'....... aaaaaaa a.....a aaaaaaa a.....a aaaaaaa .......','8a9eaa'},
 {'...aa... ..akka.. ..akka.. .aakkaa. .aaaaaa. aaakkaaa aaaaaaaa','ff6b47'},
 {'..aaaaa .....aa ....aa. ...aa.. ..aaaaa aa..... .aa.... aa.....','abd9eb'},
 {'aaaaaaa akkkkkka akaakaak akkkkkka aaaaaaaa .aa..... .a......','ffd97e'}}
for j,v in ipairs(signs) do tile(39+j) rows(1,1,v[1],{a={5,v[2]},k=K},true) end
app.transaction('Yunling / night watch',function()
  for i,name in ipairs(names) do
    local l=i==1 and s.layers[1] or s:newLayer()
    l.name=name
    if i==1 then l:cel(1).image=images[i] else s:newCel(l,1,images[i],Point(0,0)) end
  end
end)
s:saveAs(src)
s:close()
export()
