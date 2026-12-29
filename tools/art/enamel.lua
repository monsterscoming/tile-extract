-- 5 columns of 24px plates; only invariant flat strips cross nine-slice seams.
-- Run from project root. No machine-specific absolute paths in the asset recipe.
local dir = 'assets/art/yunling/enamel'
local path=dir..'/porcelain.aseprite'
local slots={'panel_window','btn_normal','btn_hover','btn_pressed','btn_disabled',
 'btn_focus','btn_action_normal','btn_action_hover','btn_action_pressed','btn_action_disabled',
 'tab_hover','tab_selected','arrow_down','progress_bg','progress_fill'}
local sw={ink='080f17',deep='111b21',iron='202f3a',steel='324151',edge='465366',tin='889ca9',
 amber='f0bb70',paper='ffe0a3',copper='c37a34',rust='8f462a',seal='a34834',dawn='e0b7a7',
 glint='fff0c6',rain='b8dbe1',ash='647786',black='0b121b'}
local function color(name,a)
 local hex=assert(sw[name],name)
 return app.pixelColor.rgba(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16),a or 255)
end
local function pos(i) return (i-1)%5*24,math.floor((i-1)/5)*24 end
local function build()
 local sprite=Sprite(120,72,ColorMode.RGB)
 local layers={}
 local names={'01  Iron case','02  Enamel','03  Rolled seam','04  Postmark and glints'}
 for i,label in ipairs(names) do
  local layer=i==1 and sprite.layers[1] or sprite:newLayer()
  layer.name=label
  local cel=layer:cel(1) or sprite:newCel(layer,1,Image(sprite.spec))
  layers[i]=cel.image:clone()
 end
 local ox,oy=0,0
 local function fill(k,x,y,w,h,paint,alpha)
  local col=color(paint,alpha)
  for row=y,y+h-1 do for j=x,x+w-1 do layers[k]:drawPixel(ox+j,oy+row,col) end end
 end
 for i,name in ipairs(slots) do
  ox,oy=pos(i)
  local w,h=24,24
  if i==13 then w,h=12,10 elseif i>=14 then w,h=10,8 end
  local slice=sprite:newSlice(Rectangle(ox,oy,w,h))
  slice.name=name
  if i==13 then
   for j=0,3 do fill(4,2+j,3+j,8-2*j,1,'paper') end
  elseif i>=14 then
   fill(1,0,0,w,h,'ink'); fill(2,1,1,w-2,h-2,i==14 and 'steel' or 'amber')
   fill(3,1,1,w-2,1,i==14 and 'iron' or 'paper')
  elseif i==6 then
   for _,y in ipairs({1,22}) do
    for _,x in ipairs({1,19}) do fill(4,x,y,4,1,'paper') end
   end
   for _,x in ipairs({1,22}) do
    for _,y in ipairs({1,19}) do fill(4,x,y,1,4,'paper') end
   end
  elseif i==11 or i==12 then
   fill(2,0,0,w,h,i==12 and 'rust' or 'steel',i==12 and 135 or 150)
   fill(3,0,h-2,w,2,i==12 and 'amber' or 'tin')
   if i==12 then fill(4,0,0,2,h-2,'seal') end
  else
   local tones={
    [1]={'deep','edge','tin'},[2]={'iron','edge','ash'},[3]={'steel','tin','rain'},
    [4]={'deep','rust','amber'},[5]={'deep','iron','steel'},[7]={'amber','copper','paper'},
    [8]={'paper','amber','glint'},[9]={'rust','seal','copper'},[10]={'iron','steel','edge'}}
   local p=tones[i]
   local alpha=i==1 and 231 or 255
   fill(1,1,0,22,1,'ink'); fill(1,1,23,22,1,'ink')
   fill(1,0,1,1,22,'ink'); fill(1,23,1,1,22,'ink')
   fill(2,1,1,22,22,p[1],alpha)
   fill(3,1,1,22,1,p[3]); fill(3,1,2,1,20,p[2]); fill(3,22,2,1,20,p[2]); fill(3,1,22,22,1,p[2])
   if i==1 then
    fill(3,2,2,20,1,'steel'); fill(3,2,21,20,1,'black')
    for _,x in ipairs({3,19}) do for _,y in ipairs({3,19}) do
     fill(4,x,y,2,2,'ink');fill(4,x,y,2,1,'ash');fill(4,x,y,1,1,'tin')
    end end
   elseif i==7 or i==8 then
    fill(4,2,2,2,20,'seal'); fill(4,4,2,1,20,'copper'); fill(4,19,20,3,2,'rust')
   elseif i==3 or i==4 then fill(4,2,2,2,20,'amber') end
  end
 end
 for i,layer in ipairs(sprite.layers) do layer:cel(1).image=layers[i] end
 sprite:saveAs(path); sprite:close()
end
if not app.fs.isFile(path) then build() end
local spr=assert(app.open(path))
assert(#spr.layers==4 and #spr.slices==15,'invalid enamel master')
local flat=Image(spr.spec)
flat:drawSprite(spr,1)
for _,slice in ipairs(spr.slices) do
 local dest=app.fs.joinPath(dir,slice.name..'.png')
 local part=Image(flat,slice.bounds)
 part:saveAs(dest)
 local verify=Image{fromFile=dest}
 assert(verify.width==part.width and verify.height==part.height)
 for px in part:pixels() do assert(px()==verify:getPixel(px.x,px.y),slice.name) end
end
print('Enamel 4 layers; 15 verified slices from '..path)
spr:close()
