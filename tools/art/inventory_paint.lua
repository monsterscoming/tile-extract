-- Local pixel tools. All coordinates are inclusive; (0,0) is the top left of ONE slice.
local P={}
local chips={
  {'K','090F19'},{'i','162130'},{'b','324354'},{'s','597486'},{'m','8CA7AF'},{'l','C2D1CE'},{'w','FFF1D5'},
  {'u','1D2840'},{'n','344866'},{'f','4E6C89'},{'j','7090A4'},
  {'k','64352B'},{'c','AE592E'},{'a','E2943C'},{'y','FFCD72'},{'p','E6C69B'},
  {'d','842D29'},{'r','D04832'},{'h','FF8761'},
  {'t','215565'},{'e','368EB0'},{'q','83D5F0'},{'z','CCF9FD'},
  {'v','563E74'},{'V','956BC2'},{'P','DAB1F3'},
  {'g','365250'},{'G','688375'},{'o','9EAE83'},
  {'1','0D151F'},{'2','101B26'},{'3','13202D'},{'4','1B2B39'},{'5','223443'},{'6','293D4B'}
}
local ink={}
P.palette=Palette(#chips)
for n,pair in ipairs(chips) do
  local hex=tonumber(pair[2],16)
  local r,g,b=hex>>16,(hex>>8)&255,hex&255
  P.palette:setColor(n-1,Color{r=r,g=g,b=b,a=255})
  ink[pair[1]]=app.pixelColor.rgba(r,g,b,255)
end
local page,layer,key
function P.start(name)
  page,layer,key={{},{},{},{},{}},2,name
end
function P.layer(n) layer=n end
local function dot(x,y,c)
  local edge=key=='cell' and 0 or 2
  assert(x>=edge and y>=edge and x<=31-edge and y<=31-edge,key..' outside at '..x..','..y)
  local idx=y*32+x
  if c=='-' then
    for n=2,5 do page[n][idx]=nil end
  else
    page[layer][idx]=assert(ink[c],key..': unknown colour '..c)
  end
end
P.dot=dot
function P.box(x,y,X,Y,c)
  assert(x<=X and y<=Y,key..' inverted box')
  for j=y,Y do for i=x,X do dot(i,j,c) end end
end
function P.line(x,y,X,Y,c)
  local d=math.max(math.abs(X-x),math.abs(Y-y),1)
  for n=0,d do dot(x+((X-x)*n+d//2)//d,y+((Y-y)*n+d//2)//d,c) end
end
function P.path(c,...)
  local xy={...}
  for n=1,#xy-2,2 do P.line(xy[n],xy[n+1],xy[n+2],xy[n+3],c) end
end
function P.cutbox(x,y,X,Y,c,bevel)
  for j=y,Y do
    local dx=math.max(0,(bevel or 1)-math.min(j-y,Y-j))
    P.box(x+dx,j,X-dx,j,c)
  end
end
function P.oval(x,y,X,Y,c)
  local w,h=X-x+1,Y-y+1
  for j=y,Y do for i=x,X do
    if ((i*2-X-x)/w)^2+((j*2-Y-y)/h)^2 <= 1 then dot(i,j,c) end
  end end
end
-- Polygon scan conversion through pixel centres, followed by an inclusive pixel rim.
function P.poly(c,...)
  local v={...}
  local lo,hi=32,0
  for n=2,#v,2 do lo=math.min(lo,v[n]); hi=math.max(hi,v[n]) end
  for y=lo,hi do
    local hits={}
    for n=1,#v,2 do
      local i=(n+1)%#v+1
      local x1,y1,x2,y2=v[n],v[n+1],v[i],v[i+1]
      if (y1<=y and y<y2) or (y2<=y and y<y1) then
        hits[#hits+1]=x1+(x2-x1)*(y-y1)/(y2-y1)
      end
    end
    table.sort(hits)
    for n=1,#hits,2 do for x=math.ceil(hits[n]),math.floor(hits[n+1]) do dot(x,y,c) end end
  end
  v[#v+1]=v[1]; v[#v+1]=v[2]
  P.path(c,table.unpack(v))
end
-- '.' leaves lower planes untouched; '-' punches through, e.g. the centre of a washer.
function P.rows(x,y,art,map)
  for row in art:gmatch('%S+') do
    for i=1,#row do
      local ch=row:sub(i,i)
      if ch~='.' then dot(x+i-1,y,map and map[ch] or ch) end
    end
    y=y+1
  end
end
-- Restrict individual objects to a small working ramp, including their underpainting.
local swaps={
  afterimage_chip={s='G',d='k',P='l',l='p',m='G'},
  big_pack={b='n',j='s',o='p',d='k',l='m'},
  kit_pack_heavy={b='n',j='s',o='p',d='k',l='m'},
  kit_pack_light={j='s',h='a',d='k'},
  kit_dash={j='s'},old_battery={m='s'},smoke_pod={p='o'}
}
function P.finish(planes,ox,oy)
  local mask=page[1]
  local aliases={}
  for from,to in pairs(swaps[key] or {}) do aliases[ink[from]]=ink[to] end
  for l=2,5 do
    for i,c in pairs(page[l]) do
      page[l][i]=aliases[c] or c
      mask[i]=ink.K
      if key~='cell' then
        for _,step in ipairs({-32,-1,1,32}) do mask[i+step]=ink.K end
      end
    end
  end
  for l,px in ipairs(page) do
    for i,c in pairs(px) do planes[l]:drawPixel(ox+i%32,oy+i//32,c) end
  end
end
return P
