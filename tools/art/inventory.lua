-- From project root, with Aseprite -b. Default is read-only. Export NEVER runs the drawings.
local root = 'assets/art/yunling/inventory/'
local source = root .. 'inventory.aseprite'
local mode = app.params.mode or 'check'
assert(mode == 'build' or mode == 'check' or mode == 'export', 'Use mode=check, export or build')
local cells = {
  'gear','bolt','spring','drill_bit','fuse','copper_wire','tape','cloth',
  'old_battery','ration','medkit','cryo_vial','ignite_vial','smoke_pod','molotov','ap_mag',
  'scope_lens','tactical_grip','afterimage_chip','saw_disk','precision_disk','vault_ext','black_floppy','kings_crown',
  'kit_blue','kit_orange','kit_purple','kit_plate','kit_coil','kit_dash',false,false,
  'kit_resonance','kit_flow','kit_reverse','big_pack','kit_pack_light','kit_pack_std','kit_pack_heavy','cell'
}
local width,height = 256,160
local layers = {'01 Coal silhouette','02 Bodies','03 Folds and fittings','04 Shift marks','05 Wet edges'}
local function tile(n)
  return Rectangle((n-1)%8*32,(n-1)//8*32,32,32)
end
local function render(s)
  local image = Image(s.spec)
  image:drawSprite(s,1)
  return image
end
local function compare(a,b,key)
  assert(b and b.width == a.width and b.height == a.height and b.colorMode == ColorMode.RGB, key..': bad image')
  for y=0,a.height-1 do for x=0,a.width-1 do
    assert(a:getPixel(x,y)==b:getPixel(x,y),key..': RGBA differs at '..x..','..y)
  end end
end
local reference
if mode == 'build' then
  assert(not app.fs.isFile(source) or app.params.replace == 'ORIGINAL', 'Refusing to overwrite layered art. See inventory README.')
  local pen = dofile('tools/art/inventory_paint.lua')
  local plans = {}
  for _,part in ipairs({'parts','supplies','equipment'}) do
    local draw = assert(loadfile('tools/art/inventory_'..part..'.lua'))(pen)
    for key,fn in pairs(draw) do assert(not plans[key],key); plans[key]=fn end
  end
  local s=Sprite(width,height,ColorMode.RGB)
  s:setPalette(pen.palette)
  s.gridBounds=Rectangle(0,0,32,32)
  local planes={}
  for j=1,#layers do planes[j]=Image(s.spec) end
  for n,key in ipairs(cells) do
    if key then
      local box=tile(n)
      pen.start(key)
      assert(plans[key],key)()
      plans[key]=nil
      pen.finish(planes,box.x,box.y)
      local slice=s:newSlice(box)
      slice.name=key
    end
  end
  assert(not next(plans),'Unplaced artwork')
  for j,name in ipairs(layers) do
    local layer=j==1 and s.layers[1] or s:newLayer()
    layer.name=name
    if j==1 then layer:cel(1).image=planes[j] else s:newCel(layer,1,planes[j],Point(0,0)) end
  end
  reference=render(s)
  if not app.fs.isDirectory(root) then app.fs.makeAllDirectories(root) end
  s:saveAs(source)
  s:close()
end

-- Always read from disk. Verify every slice before touching a single runtime texture.
local s=assert(app.open(source),'Missing inventory.aseprite')
assert(s.width==width and s.height==height and #s.frames==1 and s.colorMode==ColorMode.RGB,'Wrong inventory sheet')
assert(#s.layers>=#layers and #s.slices==38,'Missing layers or slices')
local visible={}
for _,layer in ipairs(s.layers) do
  if layer.isVisible and layer.opacity==255 and not layer.isGroup and layer:cel(1) then visible[layer.name]=true end
end
for _,name in ipairs(layers) do assert(visible[name],'Missing or hidden: '..name) end
local slices={}
for _,v in ipairs(s.slices) do
  assert(not slices[v.name],'Duplicate slice '..v.name)
  slices[v.name]=v.bounds
end
local flat=render(s)
if reference then compare(reference,flat,'Reopened ASE') end
local jobs,total,least,most={},0,1024,0
local alpha=app.pixelColor.rgbaA
for n,key in ipairs(cells) do
  local r=tile(n)
  local img=Image(32,32,ColorMode.RGB)
  local count,colors=0,{}
  for y=0,31 do for x=0,31 do
    local px=flat:getPixel(r.x+x,r.y+y)
    if alpha(px)>0 then
      assert(key,'Ink in reserved cell '..n)
      assert(alpha(px)==255,key..': semi-transparent ink')
      assert(key=='cell' or (x>0 and y>0 and x<31 and y<31),key..': missing margin')
      img:drawPixel(x,y,px)
      count=count+1
      colors[px]=true
    end
  end end
  if key then
    local b=slices[key]
    assert(b and b.x==r.x and b.y==r.y and b.width==32 and b.height==32,key..': missing or moved slice')
    local k=0
    for _ in pairs(colors) do k=k+1 end
    assert(k>=4 and count>=90 and (key~='cell' or count==1024),key..': check layers and coverage')
    if key~='cell' then least=math.min(least,count); most=math.max(most,count) end
    total=total+count
    jobs[#jobs+1]={path=root..key..'.png',image=img}
  end
end
s:close()
for _,job in ipairs(jobs) do
  if mode~='check' then assert(job.image:saveAs(job.path),'Could not write '..job.path) end
  compare(job.image,Image{fromFile=job.path},job.path)
end
print(('INVENTORY %s OK: %d slices, %d visible pixels, item coverage %d..%d, all PNG RGBA verified'):format(mode,#jobs,total,least,most))
