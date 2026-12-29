-- Run in Aseprite batch mode. Pass the absolute hud folder in --script-param out=...
local dir = assert(app.params.out or HUD_OUT, 'Missing out directory')
local base = app.fs.joinPath(dir, 'shift')
local swatch = {
  {'#','0B121A'}, {'i','171E28'}, {'b','415567'}, {'s','748E9E'}, {'c','B5C2C6'},
  {'p','D6BE92'}, {'w','EEE4DA'}, {'k','83542B'}, {'a','DC983E'}, {'y','FFCF75'},
  {'d','8B3529'}, {'r','D75239'}, {'h','FF9572'}, {'f','89D2EE'}, {'v','BB9DDF'}
}
local paint = {}
local palette = Palette(#swatch)
for j, pair in ipairs(swatch) do
  local hex = tonumber(pair[2], 16)
  local c = Color{r=hex >> 16, g=(hex >> 8) & 255, b=hex & 255, a=255}
  palette:setColor(j-1, c)
  paint[pair[1]] = app.pixelColor.rgba(c.red,c.green,c.blue,255)
end
-- 8 x 4 cells; each plate fits a 14 x 14 box inside its 16 x 16 cell.
-- Local rows (up to 12 x 12) start at (2,2); a one-pixel dark die is struck around them.
local sheet = Sprite(128,64,ColorMode.RGB)
sheet:setPalette(palette)
local planes, layers = {}, {}
for n, name in ipairs({'01 Iron die','02 Enamel','03 Ink and brass','04 Reflections'}) do
  local layer = n == 1 and sheet.layers[1] or sheet:newLayer()
  layer.name = name
  planes[n] = Image(sheet.spec)
  layers[n] = layer
end
local count = 0
local function stamp(name, rows)
  local x0,y0 = count%8*16, count//8*16
  local y = 0
  for row in rows:gmatch('%S+') do
    assert(#row <= 12 and y < 12, name .. ': ' .. row)
    for x = 1,#row do
      local ch = row:sub(x,x)
      if ch ~= '.' then
        local px,py = x0+1+x,y0+2+y
        local ink = assert(paint[ch],name .. ' bad pigment ' .. ch)
        for j = -1,1 do for i = -1,1 do
          if i*j == 0 then planes[1]:drawPixel(px+i,py+j,paint['#']) end
        end end
        -- Full silhouettes beneath transparent details so a highlight can be moved independently.
        local shine = ('wyhf'):find(ch,1,true)
        local detail = ('ikadrv'):find(ch,1,true)
        local under = ({w='c',y='a',h='r',f='s',r='d',a='k',v='b'})[ch] or 'b'
        planes[2]:drawPixel(px,py,(shine or detail) and paint[under] or ink)
        if detail then planes[3]:drawPixel(px,py,ink) end
        if shine then planes[4]:drawPixel(px,py,ink) end
      end
    end
    y = y+1
  end
  local slice = sheet:newSlice(Rectangle(x0,y0,16,16))
  slice.name = name
  count = count+1
end
-- Top row: shift clock, miner's lamp, hazard sign, cage, padlock, dispatch slip, stamp, map.
stamp('clock', [[
....wppp.... .....aa..ss. ...wyyyaa.b. ..wyiwiika.. .wyiiwiiika. .wyiiwiiika.
.ywiiwwyika. .yaaiiiyika. .yaiiiiiika. ..aakiikka.. ...aakkka... ....kkkk....
]])
stamp('player', [[
.....ww..... ...ccwwss... ..csbssbbs.. .csbbppabbb. .csbpywyabb. wcccpywyasss
..iibpakii.. ..pwiipppi.. ..ppwwpppi.. ...pwwppk... ....pppk.... ..sscwwsbb..
]])
stamp('danger', [[
.....hh..... .....hr..... ....hwwr.... ....hwwr.... ...hrwwrr... ...rrwwrd...
..hrrwwrrd.. ..rrrppprd.. .hrrrddrrrd. .rrrrwwrrrd. hrrrrwwrrrrd rddddddddddd
]])
stamp('extract', [[
.wwwwwwwwcs. .wsbbbbbbbs. .wsiiiiiibs. .wsiiyyiibs. .wsiiiyya... .ws..yyyyak.
.ws.yyyyyyak .ws..yyyyak. .wsiiiyya... .wsiiyyiibs. .csiiiiiibs. sssssssssbbb
]])
stamp('lock', [[
....wwwp.... ...wcbbbs... ..wc....bs.. ..cs....sb.. ..cs....sb.. .hrrrrrrrrd.
.hrhhhhrrrd. .hrrriirrrd. .rrriiiirrd. .rrrriirrrd. .rrrriirrrd. ..dddddddd..
]])
stamp('task', [[
..wwwwww.... .wppppppw... .wwwwwppbw.. .wppppppbbb. .wbbbbbbbbp. .wppppppppp.
.wbbbbbpppp. .wpppppprrr. .wbbbphrwwrd .wpppprwrrrd .wpppprrwwrd .pkkkkkrrrd.
]])
stamp('check', [[
...aaaaaa... ..ayyyyyya.. .aykikkikya. aykiiiiiiika aykiiiiiwwka aykiiiiwwika
aykwwiwwiika akkiwwwiiika akkiiwiikkka .akkikkikka. ..akkkkkka.. ...aaaaaa...
]])
stamp('map', [[
...ww...ww.. .wwppwwwppw. wwppbppibppw wpypbppibcpp wpaybppibcpp wppaaypibcpp
wppbbyyabcpp wppbbppiaayp wccbbcpibbyp wccbbcpibcpp wppppccibccs pp...pppss..
]])
-- Second row: controls and context.
stamp('bag', [[
....wwcs.... ...ws..sb... ..csssssss.. .csbbbbbbbb. .cwcccccscb. .ssbsypbssb.
csbbbyabbbbs cscccccsssbb cscbbbbbbbbb sswwwwwwsbbb sssbbbbsbbbb .bbbbbbbbbb.
]])
stamp('menu', [[
............ .wwwwwwwwwc. .sbbbbbbbbs. ............ ............ .wwwwwwwwwc.
.sbbbbbbbbs. ............ ............ .wwwwwwwwwc. .sbbbbbbbbs. ............
]])
stamp('search', [[
............ ..wwwwwwwp.. .wpayssyaak. wpkaassakkak wpkaassaakak bbbbbyabbbbb
wpkkpyapkkak wpaakkkkaaak wpaaiiiiaaak wpaakkkkaaak cpkkkkkkkkak .bbbbbbbbbb.
]])
stamp('talk', [[
............ ..wwwwwwww.. .wwpppppppc. wwpppppppppc wpiipiipiipp wpiipiipiipp
wppppppppppp cppppppppppb .pppppppppb. ..pppbbbb... ..ppb....... ..p.........
]])
stamp('visit', [[
.wccssssssb. .wsc.cc.sbb. .csc.cc.sbb. .cscccsssbb. .ssb.cc.bsb. .ssb.cc.bsb.
.ssbyyyyasb. .ssbbyyabsb. .ssbbkabbsb. .cwwcccccsb. .bsbssssbbb. bbbbbbbbbbbb
]])
stamp('collect', [[
....wwcc.... ...cs..sb... ...cs..sb... ..wwwwwwwc.. .wpppiipppc. .wpppiipppk.
.wppppppppk. .wpprrrrppk. .wppprrpppk. .wpprrrrppk. .wppppppppk. ..pkkkkkkk..
]])
stamp('aim', [[
.....ww..... ..cccwwccc.. .cs..ss..sb. .c........s. .c...rr...s. wwbirhhribww
wwbirhhribww .s...rr...s. .s........s. .ss..bb..sb. ..ssswwsss.. .....ww.....
]])
stamp('parry', [[
.....ww..... ...wwyypp... .wwyyssyaap. wyysswwbbaak wyssbwwibbak yssbbwwiibak
ysswwwwwwbak yasbbwwiibak .yabbwwibak. ..yabwwbak.. ...yaaaak... .....ak.....
]])
-- Third row: weather and timed effects.
stamp('clear', [[
.....yy..... .yy..aa..yy. .ya......ay. ....yyyy.... ...ywwyaa... ya.ywyyya.ay
ya.yyyyaa.ay ...yaaaak... ....aaak.... .ya......ay. .yy..aa..yy. .....yy.....
]])
stamp('rain', [[
....wwww.... ...wcccsb... ..cccssssb.. .wcssssssss. wcsssssssssb csssssssbbbb
.bbbbbbbbbb. ...ff..ff... ..ff..ff..ff ..cc..cc.ff. .ff..ff..cc. ff..ff......
]])
stamp('fog', [[
............ ....ccccc... ...ccbbbbc.. ..ccc..bbb.. .cc..cc..bb. ............
wwwwwwcc..ss ............ ..cccccccccc ............ sssss..sssss ............
]])
stamp('heat', [[
....wwc..... ...wbbbs.... ...wbrbs.yy. ...wbrbs.... ...wbrbs.aa. ...wbrbs....
...wbrbs.aa. ..wcbrbbs... .wcbhrrrbb.. .wcbhrrrbb.. ..ccrrrbb... ...ssbbb....
]])
stamp('cold', [[
.....ff..... ..f..ff..f.. .fff.ff.fff. ..fffwwfff.. ...cfwwfc... ffccwwwwccff
ffccwwwwccff ...cfwwfc... ..fffwwfff.. .fff.ff.fff. ..f..ff..f.. .....ff.....
]])
stamp('drag', [[
....wwcc.... ...ws..sb... ...cs..sb... ...wccssb... ..hrrrrrrd.. ..hriiiird..
.hhrriirrrd. .hrwriiwrdd. .rrwwwwrrdd. hrrrwwrrrddd rrrrrrrrdddd dddddddddddd
]])
stamp('dodge', [[
............ .ff....ff... .fff...fff.. ..fff...fff. ...fff...fff ....fff...ff
...fff...fff ..fff...fff. .fff...fff.. .ff....ff... ............ ............
]])
stamp('energy', [[
......wyyy.. .....wyyy... ....wyyya... ....yyya.... ...yyya..... ..wyyyyyyya.
..aaaaayya.. .....ayya... ....ayya.... ....aya..... ...aya...... ..ya........
]])
-- Fourth row: equipment and navigation.
stamp('blue', [[
.........www ........wwcf .......wwcff ......wwcff. .....wwcff.. .p..wwcff...
.wpwwcff.... ..pycff..... ...pay...... ..sbpay..... ysb..pa..... ak..........
]])
stamp('orange', [[
....ww...... ...wyya..... ..wyyyaa..y. ..wyyaayaayk ...yaakkyykk ....kksbakk.
.....sb..k.. ....sb...... ...sb....... ..pk........ .ypk........ .ak.........
]])
stamp('purple', [[
..wv.....vw. .wvv.....vvb wvv..ww...vb wv..wppw..vb vvvwppppwvvb .bvvpwwpvvb.
..bbvwwvbb.. ...vbssbv... ..v..ss..v.. .v...ss...v. v...awwa...v ....akka....
]])
stamp('empty', [[
............ ....wwwc.... ...ws..sb... ...ws..sb... ..cs....bb.. .csc....bsb.
.csccccccsb. .cbbssssbbb. .cbbssssbbb. ..bbbbbbbb.. ............ ............
]])
stamp('return', [[
............ ....ww...... ...wwc...... ..wwcc...... .wwwwwwwwc.. wwwwwwwwwwc.
.cwwcccssswc ..cwwc....wc ...cwc....wc ....cc...cwc .........cs. ............
]])
stamp('wait', [[
.wwwwwwwwwc. .bssssssssb. ..cpaaaaas.. ..csyyyysb.. ...csaasb... ....cssb....
....cyab.... ...cbyabb... ..csayyabb.. ..cayyyyab.. .cwwwwwwwsb. .bbbbbbbbbb.
]])
stamp('step', [[
.....wwc.... ....wccc.... ....cccs.... ....cccs.... ....ccss.... ...cccs.....
...cccsb.... ..cccsssbc.. .ccccssbscc. wccccssssscc ccssbbsssssb bbbs..bbbbbb
]])
stamp('pin', [[
....yyyy.... ...ywwyaa... ..ywyaaaka.. ..yyaiiaka.. ..yaaiiaka.. ..yaaaaaka..
...yaaakk... ....yaak.... .....ak..... ..ss.ak.ss.. .sb..kk..bs. ..ssssssss..
]])
assert(count == 32)
for i,layer in ipairs(layers) do
  local cel = layer:cel(1)
  if cel then cel.image = planes[i] else sheet:newCel(layer,1,planes[i]) end
end
sheet:saveAs(base .. '.aseprite')
sheet:close()
local source = assert(app.open(base .. '.aseprite'))
assert(#source.layers == 4 and #source.slices == count)
local flat = Image(source.spec)
flat:drawSprite(source,1)
flat:saveAs(base .. '.png')
local check = assert(Image{fromFile=base .. '.png'})
assert(check.width==128 and check.height==64)
for y=0,63 do for x=0,127 do
  assert(check:getPixel(x,y) == flat:getPixel(x,y),'PNG mismatch')
end end
print('Reopened: ' .. #source.layers .. ' layers / ' .. count .. ' slices; PNG equals source composite')
source:close()
