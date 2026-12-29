-- Run at project root: aseprite -b --script tools/art/stage_export.lua
-- Reads saved masters only. Never flattens or writes back to a source sprite.
local path = app.params.dest or 'assets/art/yunling/stage'
local pc = app.pixelColor
local function open(name, w, h, frames)
  local s = assert(app.open(path..'/'..name..'.aseprite'), name)
  assert(s.width==w and s.height==h and #s.frames==frames and #s.layers>1, name..' geometry')
  print(name, w, h, #s.layers..' layers', frames..' frames')
  return s
end
local function render(s, n)
  local im = Image(s.spec)
  im:drawSprite(s,n or 1)
  return im
end
local function write(name, im)
  local file = path..'/'..name..'.png'
  if app.params.check ~= '1' then im:saveAs(file) end
  local re = assert(Image{fromFile=file}, file)
  assert(im.width==re.width and im.height==re.height, name..' dimensions')
  assert(re:isEqual(im), name..' differs from master')
end
local function background(name)
  local s=open(name,640,360,1)
  local im=render(s)
  for p in im:pixels() do assert(pc.rgbaA(p())==255, name..' transparency') end
  write(name,im)
  return s
end
background('title'):close()
local hub=background('hub')
-- Everything from the threshold up is sheltered; moving a physical cel changes the matte.
local indoor=false
for _,layer in ipairs(hub.layers) do
  if layer.name:match('^IN_') then indoor=true end
  if not indoor then layer.isVisible=false end
end
assert(indoor, 'Missing IN_ threshold layer')
local cover=render(hub)
assert(pc.rgbaA(cover:getPixel(244,207))==255 and pc.rgbaA(cover:getPixel(360,160))==0,
       'Check phone or open bay matte')
hub:close()
local title=open('wordmark',184,52,1)
write('wordmark',render(title))
title:close()
local chen=open('chen_mo',96,232,6)
local sheet=Image(576,232,ColorMode.RGB)
local fixed
for i=1,6 do
  local f=render(chen,i)
  local boots=Image(f,Rectangle(0,201,96,31))
  if fixed then assert(boots:isEqual(fixed),'foot sliding') else fixed=boots end
  assert(pc.rgbaA(f:getPixel(36,228))==255 and pc.rgbaA(f:getPixel(36,229))==0)
  sheet:drawImage(f,Point((i-1)*96,0))
  if i==1 then write('chen_mo_full',f) end
end
write('chen_mo_idle',sheet)
chen:close()
local rain=open('rain',640,360,16)
local streets=Image(2560,1440,ColorMode.RGB)
local interior=Image(streets.spec)
for i=1,16 do
  local f=render(rain,i)
  local origin=Point(((i-1)%4)*640,((i-1)//4)*360)
  streets:drawImage(f,origin)
  for p in f:pixels() do
    -- The furniture occludes completely. The soft pool of light is not a solid wall.
    if p()~=0 and pc.rgbaA(cover:getPixel(p.x,p.y))>=128 then p(0) end
  end
  interior:drawImage(f,origin)
end
write('rain_street',streets)
write('rain_window',interior)
rain:close()
print('STAGE_EXPORT_OK')
