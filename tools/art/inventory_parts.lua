local p=...
local L,D,B,H,R,E,A,F,T=p.layer,p.dot,p.box,p.line,p.cutbox,p.oval,p.path,p.poly,p.rows
local art={}

-- A shallow steel extrusion, lit from the pithead window at upper left.
-- 2..29 square: eight solid cogs, thirteen hooked teeth or a turned brass rim.
local function wheel(kind)
  local function inside(x,y)
    local a,b=x-15.5,y-15.5
    local d=math.sqrt(a*a+b*b)
    local angle=math.atan(b,a)/(math.pi*2)
    if kind=='gear' then return d<=10.55 or (d<=13.55 and math.abs((angle*8+.5)%1-.5)<.245) end
    if kind=='saw' then return d<=13.65-(angle*13%1)*3.35 end
    return d<=13.1
  end
  for y=2,28 do for x=2,29 do
    if inside(x,y) then D(x,y+1,'i') end
  end end
  for y=2,28 do for x=2,29 do
    if inside(x,y) then
      local color=x+y<30 and 'm' or 's'
      if x+y<18 then color='l' elseif x+y>=41 then color='b' end
      if not inside(x+1,y+1) then color='b' end
      if not inside(x-1,y-1) then color=x+y<28 and 'w' or 'l' end
      D(x,y,color)
    end
  end end
end
function art.gear()
  wheel('gear')
  L(3); E(7,7,24,24,'l'); E(7,7,23,23,'b'); E(8,9,23,23,'s')
  for _,xy in ipairs({{10,10},{18,10},{10,18},{18,18}}) do
    local x,y=xy[1],xy[2]; E(x,y,x+3,y+3,'m'); E(x,y,x+3,y+2,'i')
  end
  E(10,11,21,22,'i'); E(10,10,21,21,'k'); E(10,10,20,20,'a')
  L(4); E(11,11,20,20,'c'); E(12,12,19,19,'y'); E(12,12,18,18,'k'); E(13,13,18,18,'-')
  T(5,14,'cc.. ..c.'); T(21,21,'cc. .ka .c.')
  L(5); T(10,10,'...yyy .yy... .y.... y.....'); H(15,3,17,3,'w')
end

-- Hex head 3..18 / 3..17, thread runs down to (27,26).
function art.bolt()
  F('b',8,14,14,8,28,22,28,24,24,28,22,28)
  F('m',10,14,15,9,28,22,24,26)
  H(12,13,25,26,'s'); H(14,11,26,23,'l')
  L(3)
  for i=0,10,3 do
    H(12+i,18+i,19+i,14+i,'i'); H(13+i,19+i,20+i,15+i,'s')
    H(14+i,18+i,18+i,16+i,'l'); H(16+i,17+i,17+i,16+i,'w')
  end
  F('i',3,8,9,3,15,4,20,9,20,14,14,20,8,19,3,14)
  F('b',4,8,9,5,15,5,19,9,19,13,13,19,8,18,4,14)
  F('s',12,15,17,9,19,10,19,13,13,18)
  L(4); F('m',3,8,8,3,14,4,16,9,10,15,5,14)
  F('l',3,8,8,3,14,4,12,7,5,12)
  T(6,6,'...sss ..sbbbi .sbiibi .siiibm ..bbsm. ...ml..'); T(5,12,'c. kcc')
  L(5); A('w',3,8,8,3,11,3); H(14,14,17,11,'l'); H(10,16,12,16,'a')
end

-- Four sprung turns; the rear half of each coil is visible through the gaps.
function art.spring()
  for j=0,4 do
    local x,y=11-j,3+j*5
    T(x,y,'...sssssssssb. .ssbbbbbbbbbbb sbbiiiiiiiiisb bbi.........bb')
  end
  L(3)
  for j=0,3 do
    local x,y=10-j,5+j*5
    T(x,y,'.............ml ..........mlmlb ......mllllssb. ...mllllssbb... .llllssbbi..... mmsbbii........ sbi............')
  end
  T(6,25,'lm..........mm lsbb......msb. .mlllllllmsb.. ..bbbbbbbb....')
  L(4); T(9,13,'..caa. .cakk. .k....'); T(17,22,'ak. cc.')
  L(5); for j=0,3 do T(12-j,7+j*5,'..wwl ww...') end; H(15,3,20,3,'l')
end

function art.drill_bit()
  F('b',3,26,4,21,21,4,29,2,27,10,10,27,6,29)
  F('s',3,26,4,21,21,4,29,2,10,21)
  F('l',4,21,22,3,29,2,24,4,6,22)
  L(3); F('i',9,16,16,23,24,15,27,9,19,7)
  for j=0,2 do
    local x,y=9+j*5,14-j*5
    T(x,y,'..llm.... .lwwwl... lllssml.. msb..sml. sbb..bml. .b....sm. ......bms ......bsl .....bsl.')
  end
  F('m',21,4,29,2,27,9,26,6); F('l',22,4,29,2,26,5)
  L(4); A('k',7,18,13,24,12,25,6,19); H(7,18,13,24,'a'); H(6,19,10,23,'c')
  L(5); H(24,3,28,2,'w'); H(7,18,9,20,'y'); H(4,22,4,25,'w')
end

function art.fuse()
  F('t',5,21,21,5,26,10,10,26)
  F('b',7,21,20,8,23,11,10,24); H(7,20,20,7,'m'); H(10,25,25,10,'e')
  L(3); A('a',9,22,13,18,14,18,14,15,17,15,17,12,19,12,22,9)
  for _,xy in ipairs({{3,16},{16,3}}) do
    local x,y=xy[1],xy[2]
    T(x,y,[[
      .....mb..... ....llmb.... ...llmlmb... ..llmmlsmb.. .llmmmssbmb. mmmmmssbbimb
      bmmmsbbbiiis .bmsbbbbbis. ..bsbbbiis.. ...bsbbis... ....bsis.... .....bs.....
    ]])
  end
  L(4); H(19,10,22,13,'r'); H(8,17,11,20,'d'); H(7,17,11,21,'h')
  L(5); H(11,16,16,11,'z'); H(4,20,7,17,'w'); H(17,7,20,4,'w'); T(14,15,'yy y.')
end

function art.copper_wire()
  -- Bobbin with a loose end still attached at the lower right flange.
  A('k',18,22,27,22,29,20,29,15); A('a',18,21,26,21,28,19,28,14); H(28,13,28,11,'l')
  E(4,19,25,27,'i'); E(4,18,25,25,'s'); E(6,18,23,24,'b'); B(7,8,22,21,'k')
  L(3)
  for y=19,9,-2 do
    T(7,y,'a..............c caaa.........cck kccayyyyyyaaacck .kkcccccccccckk.')
  end
  E(4,6,25,12,'i'); E(4,4,25,10,'m'); E(6,5,23,9,'s'); E(10,5,19,9,'l'); E(11,5,18,8,'b'); E(12,6,17,8,'K')
  L(4); A('c',9,10,14,15,16,19,21,23,25,23); A('a',8,10,13,15,15,19,20,23,24,23)
  T(19,11,'krd krd krd krd krd krd krd krd krd krd krd')
  L(5); H(9,4,15,4,'w'); H(5,6,8,5,'l'); H(7,23,10,24,'l'); H(8,11,11,14,'y'); D(28,11,'w')
end

function art.tape()
  E(3,10,25,26,'u'); B(3,12,25,19,'u'); E(3,10,25,24,'n'); B(3,11,25,17,'n')
  F('u',14,16,25,12,29,17,29,23,25,20,21,24,17,25)
  L(3); F('f',4,11,9,14,9,23,5,21,4,19); B(6,14,7,21,'j'); B(16,13,21,22,'b')
  E(3,5,25,19,'i'); E(3,5,25,18,'f'); E(5,6,23,17,'s'); E(7,7,21,16,'n'); E(8,8,20,15,'p')
  E(9,9,19,14,'c'); E(10,11,18,15,'K'); E(11,12,17,14,'-')
  L(4); F('n',18,18,23,15,24,13,29,17,29,22,25,19,20,23,18,23)
  A('s',18,18,22,16,24,13,29,17); T(25,16,'ay.. caay .cca ...c')
  L(5); H(8,6,13,5,'l'); H(4,10,6,8,'m'); H(9,10,12,9,'w'); H(5,16,5,19,'m')
end

function art.cloth()
  F('u',3,15,12,8,26,9,29,20,25,25,20,24,16,27,5,25)
  F('n',3,14,9,8,25,11,27,19,23,23,16,23,13,25,4,22)
  A('f',5,22,15,24,18,22,23,22,27,18); A('s',17,25,20,23,24,24,27,21)
  L(3); F('b',3,11,14,5,22,6,27,10,24,17,16,22,4,19)
  F('s',3,11,13,5,22,6,26,10,23,16,16,20,4,18)
  F('m',3,11,13,5,22,6,19,9,13,10,9,15,5,15)
  F('n',8,16,16,12,24,10,19,13,14,14); A('n',4,17,14,19,18,16)
  L(4); F('p',7,12,14,7,19,7,12,14,11,18,8,18); A('c',9,12,12,10,16,10,12,14,11,17)
  T(18,11,'..rrr .rddr rrrr. rdd..'); T(5,19,'p.p.pp.p.pp.'); T(21,23,'m..m...m ..m....m ...m....')
  L(5); H(4,11,12,6,'l'); H(13,5,17,5,'w'); H(7,12,10,10,'w'); H(18,18,22,16,'m')
end

function art.scope_lens()
  E(6,6,28,28,'i'); E(6,5,28,26,'b'); E(4,4,27,26,'s'); E(3,3,26,25,'b'); E(3,3,25,24,'m')
  E(4,4,25,24,'i'); E(6,6,23,22,'k'); E(7,7,22,21,'c')
  L(3); F('a',8,13,13,8,18,8,21,11,10,19,8,17); F('y',8,13,13,8,16,8,8,16)
  A('a',12,20,17,20,21,16); A('p',23,17,20,21,18,22); A('l',24,21,22,23,19,24)
  for i=0,3 do H(25-i*2,23+i,26-i*2,24+i,'i') end
  L(4); H(14,6,14,12,'k'); H(14,16,14,22,'k'); H(6,14,12,14,'k'); H(16,14,23,14,'k'); D(14,14,'w')
  T(25,10,'rr. drh .dr'); H(18,17,20,15,'y')
  L(5); H(9,12,12,9,'w'); H(9,11,11,9,'w'); H(6,7,8,5,'w'); H(10,4,13,3,'w'); D(18,16,'w')
end

function art.tactical_grip()
  F('i',5,6,26,6,27,12,23,14,19,24,20,27,8,28,5,25,11,12)
  F('n',12,11,22,12,17,25,8,25); F('f',12,11,15,13,10,24,8,24)
  R(5,4,27,11,'b'); R(5,4,26,9,'s'); B(7,6,25,8,'i')
  L(3); for i=0,3 do H(11-i,13+i*3,19-i,15+i*3,'i'); H(12-i,13+i*3,17-i,14+i*3,'s') end
  B(8,5,11,10,'m'); B(20,5,23,10,'m'); R(6,24,19,27,'b'); H(8,24,16,24,'m'); H(8,26,18,26,'i')
  L(4); T(9,7,'bb ib'); T(21,7,'bb ib'); T(13,6,'yy.aa. aa.cc.'); T(8,19,'.kac kac. ac..')
  L(5); H(6,4,13,4,'l'); H(8,5,8,7,'w'); H(11,12,9,16,'l'); H(6,25,8,25,'l')
end

function art.afterimage_chip()
  R(6,5,24,26,'i',2); R(6,4,24,24,'g',2); H(8,4,22,4,'G'); H(6,7,6,21,'G')
  for y=7,22,3 do T(4,y,'ypcc.................pa acik.................ck') end
  B(9,7,21,22,'i'); B(10,8,20,20,'u'); B(10,8,19,8,'s')
  L(3); for x=8,21,3 do B(x,24,x+1,27,'a'); H(x,24,x,26,'p') end
  A('G',21,6,22,6,22,12,24,14); A('G',8,14,8,21,10,23,14,23)
  L(4); T(10,10,[[
    .V...q.... .VV..qq... ..VV..qq.. ...VV..qq. ....V...qq ...VV..qq. ..VV..qq.. .VV..qq... .V...q....
  ]]); T(10,20,'p.pppp..rd'); T(20,4,'rr. .rd')
  L(5); H(8,4,12,4,'l'); H(6,6,6,8,'m'); H(15,10,17,12,'z'); D(11,10,'P')
end

function art.saw_disk()
  wheel('saw')
  L(3); E(6,6,25,25,'b'); E(7,7,24,24,'l'); E(8,8,23,23,'m')
  for _,xy in ipairs({{14,8},{20,13},{16,20},{9,16}}) do
    local x,y=xy[1],xy[2]; T(x,y,'ii. bii .sm')
  end
  L(4); E(10,10,21,21,'d'); E(10,10,20,20,'r'); E(12,12,19,19,'i'); E(13,13,18,18,'l'); E(14,14,17,17,'-')
  A('d',21,19,19,22,17,23); H(9,13,12,9,'r')
  L(5); H(8,10,10,8,'w'); H(12,11,15,10,'h'); H(20,21,22,19,'w')
end
function art.precision_disk()
  wheel('dial'); E(4,4,27,27,'k'); E(4,4,26,26,'a'); E(5,5,26,26,'i'); E(7,7,24,24,'b')
  L(3); E(8,8,23,23,'m'); E(9,9,22,22,'i')
  for i=0,7 do
    local a=math.pi*i/4
    local function at(r) return math.floor(16+r*math.cos(a)),math.floor(16+r*math.sin(a)) end
    local x,y=at(10); B(x-1,y-1,x,y,'p'); D(x,y,'c')
    local X,Y=at(5); H(X,Y,x,y,'a')
  end
  E(10,10,21,21,'k'); E(10,10,20,20,'a'); E(11,11,20,20,'i'); E(13,13,18,18,'c')
  L(4); T(13,13,'.yyy.. ywwya. yyyaa. yaaac. .aac.. ..c...'); T(21,4,'rr. drr .dr'); T(5,21,'hr. .rr ..d')
  L(5); H(8,6,13,4,'y'); H(9,10,11,8,'w'); H(13,11,16,10,'w')
end

function art.vault_ext()
  F('n',3,10,9,5,27,5,29,8,29,21,24,26,4,26); F('s',3,10,9,5,27,5,24,10)
  R(3,10,25,26,'i'); R(4,10,24,24,'m'); R(5,11,23,23,'b'); B(6,12,22,22,'i'); B(7,13,21,21,'n')
  L(3); B(4,12,6,15,'s'); B(4,19,6,22,'s'); B(7,14,8,20,'f'); H(26,10,28,8,'m'); H(26,13,28,11,'b')
  E(8,13,17,22,'i'); E(8,12,16,20,'l'); E(9,13,16,20,'s'); E(10,14,15,19,'i')
  L(4); T(11,15,'yaa. ykac aakc .cc.'); T(17,14,'.aaa. .aka. .aka. aaaaa apcaa aakaa .ccc.'); H(9,7,18,7,'a'); H(20,7,22,7,'r')
  L(5); H(4,10,11,10,'w'); H(5,8,8,6,'l'); H(9,14,11,12,'w'); H(4,12,4,14,'l')
end
return art
