-- Batch art master builder. Invoked by stage_plates.py; normal re-export uses stage_export.lua.
local src,out=assert(app.params.input),assert(app.params.dest)
local pc=app.pixelColor
local function rgba(hex,a)
  return pc.rgba(hex>>16,(hex>>8)&255,hex&255,a or 255)
end
local function read(key) return assert(Image{fromFile=src..'/'..key..'.png'},key) end
local function pt(im,x,y,c)
  if x>=0 and x<im.width and y>=0 and y<im.height then im:drawPixel(x,y,c) end
end
local function box(im,x,y,w,h,c)
  for j=y,y+h-1 do for i=x,x+w-1 do pt(im,i,j,c) end end
end
local function wire(im,x0,y0,x1,y1,sag,c,wet)
  for x=x0,x1 do
    local t=(x-x0)/(x1-x0)
    local y=math.floor(.5+y0+(y1-y0)*t+sag*4*t*(1-t))
    pt(im,x,y,c)
    if wet and math.random(18)==1 then pt(im,x,y+1,wet) end
  end
end
local function pool(im,cx,cy,rx,ry,col,a)
  for y=cy-ry,cy+ry do for x=cx-rx,cx+rx do
    local d=((x-cx)/rx)^2+((y-cy)/ry)^2
    if d<1 then
      local alpha=math.floor((1-math.sqrt(d))^2*a/3)*3
      if alpha>0 then pt(im,x,y,rgba(col,alpha)) end
    end
  end end
end
local function blank() return Image(640,360,ColorMode.RGB) end
local s,used
local function start(w,h,n,ms,tag)
  s=Sprite(w,h,ColorMode.RGB)
  used=false
  for i=2,n do s:newEmptyFrame() end
  for _,f in ipairs(s.frames) do f.duration=ms/1000 end
  if tag then s:newTag(1,n).name=tag end
end
local function layer(name)
  local l
  if not used then
    l=s.layers[1]
    if l:cel(1) then s:deleteCel(l:cel(1)) end
    used=true
  else l=s:newLayer() end
  l.name=name
  return l
end
local function put(name,im,x,y)
  s:newCel(layer(name),1,im,Point(x or 0,y or 0))
end
local function finish(name)
  -- Save useful paint swatches instead of Aseprite's default unrelated palette.
  local hist,swatches={},{}
  local composite=Image(s.spec)
  composite:drawSprite(s,1)
  for p in composite:pixels() do
    local v=p()
    if pc.rgbaA(v)>0 then
      if not hist[v] then swatches[#swatches+1]=v end
      hist[v]=(hist[v] or 0)+1
    end
  end
  table.sort(swatches,function(a,b) return hist[a]>hist[b] or (hist[a]==hist[b] and a<b) end)
  local pal=Palette(math.min(256,#swatches))
  for i=1,math.min(256,#swatches) do
    local p=swatches[i]
    pal:setColor(i-1,Color{r=pc.rgbaR(p),g=pc.rgbaG(p),b=pc.rgbaB(p),a=pc.rgbaA(p)})
  end
  s:setPalette(pal)
  print(name,#s.layers,'layers',#swatches,'colors')
  s:saveAs(out..'/'..name..'.aseprite')
  s:close()
end
local function flatshift(im,dx,dy)
  -- Extend the sky right through the eaves, even when the foreground is hidden.
  local full=blank()
  full:drawImage(im,Point(dx-640,dy))
  full:drawImage(im,Point(dx,dy))
  if dy<0 then full:drawImage(im,Point(dx,dy+360)) end
  return full
end
local function town(dx,dy)
  local function part(name,key)
    local a=read(key)
    if dx==0 then put(name,a) else put(name,flatshift(a,dx,dy)) end
  end
  part('01 / 夜蓝 · 云岭','hills')
  part('02 / 机修厂家属楼','flats')
  local fog=blank()
  pool(fog,272,123,136,85,0x81b9d1,51)
  pool(fog,412,169,82,32,0x5985ab,38)
  put('03 / 山腰水汽',fog,dx,dy)
  part('04 / 提升井架','winder')
  local glints=blank()
  for _,p in ipairs{{274,77},{158,147},{432,120}} do
    pool(glints,p[1],p[2],9,8,0xe95647,112)
    pt(glints,p[1],p[2],rgba(0xff7860))
  end
  for _,p in ipairs{{298,154},{305,153},{317,151},{329,147},{363,148},{364,173},
                     {225,183},{228,183},{233,184},{348,204},{350,204},{221,227},{241,249}} do
    box(glints,p[1],p[2],2,1,rgba(0xffc277,165))
  end
  put('05 / 夜班灯火',glints,dx,dy)
end
local function title()
  start(640,360,1,100)
  town(0,0)
  put('06 / 下坡巷子',read('street'))
  put('07 / 湿沥青 · 碎影',read('road'))
  local puddle=blank()
  for _,a in ipairs{{250,287,358,0xffce87,5},{270,295,346,0xcc4432,3},
                     {403,318,359,0xf69b47,12},{506,326,359,0xffcb73,16}} do
    for y=a[2],a[3] do
      if math.random(3)==1 then
        local x=a[1]+math.random(-a[5],a[5])
        box(puddle,x,y,math.random(1,6),1,rgba(a[4],math.random(45,144)))
      end
    end
  end
  put('08 / 浅水金光',puddle)
  local line=blank()
  wire(line,155,11,493,66,40,rgba(0x091222),rgba(0x7296ab,165))
  wire(line,155,14,493,69,39,rgba(0x0a1525))
  wire(line,150,22,513,67,28,rgba(0x0d1928,226),rgba(0x6386a6,180))
  wire(line,155,114,248,196,7,rgba(0x0b1828))
  wire(line,155,145,397,114,21,rgba(0x071426))
  wire(line,155,148,398,124,19,rgba(0x0b1526))
  put('09 / 街坊飞线',line)
  put('10 / 背光楼房与树',read('tenement'))
  put('11 / 服务站 · 窗口与二八车',read('depot'))
  put('12 / 墨绿搪瓷底板',read('enamel'))
  local red=blank()
  for x=419,442 do
    local y=112-math.floor((x-419)*.2)
    box(red,x,y,1,23,rgba(0x8a3322))
  end
  box(red,397,199,18,61,rgba(0x301916))
  box(red,397,198,17,61,rgba(0xe4a761))
  box(red,398,199,15,59,rgba(0x982c1e))
  for _,y in ipairs{200,257} do pt(red,405,y,rgba(0xffce8f)) end
  put('13 / 矿印与公话红牌',red)
  put('14 / 云岭煤矿 · 综合服务站',read('gold'))
  put('15 / 公用电话',read('call'))
  local lamps=blank()
  pool(lamps,401,171,47,60,0xff9b36,90)
  pool(lamps,498,170,65,95,0xffb546,47)
  pool(lamps,251,216,25,35,0xffab5e,73)
  box(lamps,399,170,4,2,rgba(0xffedaf))
  put('16 / 潮气里的灯晕',lamps)
  finish('title')
end
local function hall()
  start(640,360,1,100)
  town(101,0)
  local loom=blank()
  wire(loom,150,56,452,122,38,rgba(0x0a1b2b),rgba(0x8bb6cd,145))
  wire(loom,146,63,452,121,42,rgba(0x0b1825))
  wire(loom,231,190,453,139,8,rgba(0x101d2a))
  pool(loom,348,219,104,71,0x688bb0,44)
  put('06 / 门外 · 电线与潮气',loom)
  put('IN_07 / 门槛 · 水迹',read('floor'))
  put('08 / 保险闸与立柱',read('frame'))
  put('09 / 折门 · 单车与工具箱',read('door'))
  put('10 / 瓦檐与横梁',read('beam'))
  put('11 / 木柜 · 交接簿与茶缸',read('desk'))
  put('12 / 转盘电话 · 3127',read('phone'))
  put('13 / 搪瓷灯罩',read('lamp'))
  local glow=blank()
  pool(glow,194,70,78,90,0xffab40,92)
  pool(glow,213,202,85,80,0xffa24a,33)
  box(glow,191,64,6,6,rgba(0xfff4c0))
  box(glow,192,63,4,9,rgba(0xfffbda))
  for i=1,9 do
    box(glow,199+math.floor((i-1)*.8),223+(i%2),1,1,rgba(0xe9ae66))
  end
  put('14 / 钨丝光池',glow)
  local edge=blank()
  for _,a in ipairs{{0,60},{569,639}} do
    for x=a[1],a[2] do
      local tone=({0x0c161c,0x101a20,0x10191e,0x0d151d,0x0e171f})[math.random(5)]
      box(edge,x,0,1,360,rgba(tone))
      for j=1,35 do box(edge,x,math.random(0,350),1,math.random(2,19),rgba(0x0a121b,248)) end
    end
  end
  for _,x in ipairs{9,39,56,571,577,598,628} do
    box(edge,x,0,3,360,rgba(0x050e17))
    box(edge,x+3,0,1,360,rgba(0x213039))
    for _,y in ipairs{33,136,295} do box(edge,x-1,y,5,4,rgba(0x151e22));pt(edge,x,y,rgba(0x3b4544)) end
  end
  for _,y in ipairs{65,201,262} do
    box(edge,580,y,56,8,rgba(0x09121c));box(edge,580,y,55,1,rgba(0x2c3132))
  end
  for i=0,4 do
    wire(edge,0,42+i*4,95,7,10+i,rgba(0x080e13))
    wire(edge,546,8+i,639,65+i*3,27+i*6,rgba(0x070d13))
  end
  put('15 / 近景门梃',edge)
  local shade=blank()
  for y=282,359 do
    for x=0,639 do
      local t=math.max(0,1-math.abs(x-307)/150)
      local q=math.min(1,(y-282)/38)
      pt(shade,x,y,rgba(0x050d18,math.floor((.32+.45*t)*q*255)))
    end
  end
  put('16 / 低处阴影 · 名签留白',shade)
  finish('hub')
end
local function wordmark()
  start(184,52,1,100)
  local ink=read('type')
  local shadow=Image(ink.spec)
  for p in ink:pixels() do if pc.rgbaA(p())>0 then
    pt(shadow,p.x+1,p.y+2,rgba(0x050d15,237))
    pt(shadow,p.x,p.y+1,rgba(0xa66332,215))
  end end
  put('压印',shadow)
  put('雾线撤离 · 旧铅字',ink)
  finish('wordmark')
end
local function actor()
  start(96,232,6,300,'idle')
  -- Toe line y=228. Only the coat opens at the hem; neither boot is resampled.
  -- Head 24,4..56,40 / jacket 13,35..84,121 / wrench 6,119..34,156.
  local lifts={0,1,2,2,1,0}
  local wrists={0,0,1,2,1,1}
  local timings={.36,.32,.34,.40,.32,.12}
  for i,t in ipairs(timings) do s.frames[i].duration=t end
  local parts={{'legs','01 / 工裤 · 胶底鞋'},{'jacket','02 / 蓝棉布工装与背带'},
               {'pouch','03 / 帆布工具包'},{'tool','04 / 右臂与扳手'},
               {'grip','05 / 左手握带'},{'face','06 / 陈默 · 头发与脸'}}
  for _,part in ipairs(parts) do
    local l=layer(part[2])
    local image=read(part[1])
    for f=1,6 do
      local im=Image(image.spec)
      local lift=lifts[f]
      for y=0,231 do for x=0,95 do
        local t=math.min(1,math.max(0,(y-77)/49))
        local dy=math.floor(.5+lift*(1-t))
        if part[1]=='tool' and y>92 then
          dy=math.floor(.5+lift*(1-t)+wrists[f]*t)
        end
        local val=image:getPixel(x,math.min(231,y+dy))
        if pc.rgbaA(val)>0 then pt(im,x,y,val) end
      end end
      s:newCel(l,f,im,Point(0,0))
    end
  end
  local eyes=layer('07 / 眉眼 · 眨眼与领口反光')
  local key={d=0x24151b,k=0x080e19,w=0xffcd8b,b=0x743628,s=0xe3985d,
             l=0xf4b477,t=0x924832,h=0xffedc0,c=0x83b6cc,r=0xd64427}
  for i=1,6 do
    local im=Image(96,232,ColorMode.RGB)
    local function stitch(x,y,str)
      for n=1,#str do local v=key[str:sub(n,n)]; if v then pt(im,x+n-1,y-lifts[i],rgba(v)) end end
    end
    stitch(35,21,'..ddd')
    stitch(29,22,'bdt..ddb')
    stitch(30,23,'bt...tbdddb')
    if i==6 then
      stitch(30,24,'tbb..sbbttt')
      stitch(31,25,'ts...slls')
    else
      stitch(30,24,'bkw..tbkwhs')
      stitch(31,25,'t....stbs')
    end
    stitch(31,29,'hw')
    stitch(34,33,'bbdt')
    stitch(43,13,'..c')
    stitch(64,59,'wr')
    stitch(63,60,'rrr')
    s:newCel(eyes,i,im,Point(0,0))
  end
  finish('chen_mo')
end
-- The large transparent shower cels are written by stage_rain.py and read by stage_export.lua.
math.randomseed(199309)
title()
hall()
wordmark()
actor()
print('STAGE_MASTERS_OK')
