local p=...
local L,D,B,H,R,E,A,F,T=p.layer,p.dot,p.box,p.line,p.cutbox,p.oval,p.path,p.poly,p.rows
local art={}

-- Two spent dry cells. The positive nipples, rolled ends and flaked sleeves are separate.
function art.old_battery()
  local function cell(x,y,back)
    L(2); R(x,y+3,x+11,y+22,'i',2); R(x,y+3,x+10,y+21,'b'); B(x+1,y+4,x+8,y+19,'n')
    B(x+2,y+4,x+3,y+19,'f'); B(x+8,y+5,x+9,y+19,'u')
    L(3); T(x,y,[[
      ....lmm.... ....msb.... ..lllllll.. .lmmmmmmsb. mmmmmsssssb lllmmmmmsbb
    ]]); T(x,y+19,'bmmmmmmmssb .llmmmmssb. ..ssssbbb..')
    B(x,y+6,x+10,y+10,'d'); B(x+1,y+6,x+7,y+10,back and 'a' or 'r'); B(x+2,y+6,x+3,y+10,back and 'y' or 'h')
    L(4); T(x+4,y+6,'..w.. ..w.. wwwww ..w.. ..w..'); T(x+3,y+11,'...yy ..ya. .ya.. yyyyy ..ya. .ya.. y....')
    T(x,y+14,'k.. kc. ac. .k.'); H(x+8,y+16,x+8,y+17,'m')
    L(5); H(x+1,y+4,x+4,y+3,'w'); H(x+1,y+19,x+4,y+19,'l'); H(x+4,y,x+5,y,'w')
  end
  cell(15,2,true); cell(4,7,false)
  L(4); H(15,11,15,26,'K'); H(14,13,14,24,'i')
end

-- Cobalt lip across a cream enamel top; the wire bail lies flat under the shift seal.
function art.ration()
  R(4,10,27,26,'b',3); R(4,10,26,25,'m',3); R(5,11,25,24,'l',2)
  B(6,16,22,21,'p'); B(6,17,19,22,'w'); H(8,24,23,24,'s'); H(24,18,24,22,'m')
  L(3); R(3,7,28,16,'i',3); R(3,6,28,15,'n',3); R(4,6,27,14,'f',3); R(5,6,26,13,'w',2)
  H(7,13,24,13,'p'); A('l',6,10,8,8,21,8); A('p',9,10,11,9,21,9,23,11)
  T(3,15,'mm. msb msb .bb'); T(26,14,'sms bms bms bb.'); T(12,14,'ibbbbi slllls smbbms smbbms slllls .bbbb.')
  L(4); T(9,8,'..sssss.. .sb...bs. sm.....ms bb.....bb'); T(18,9,'.rrrr. rrprrd rrrprd .rddd.'); T(7,19,'..cc. ck... k....')
  T(18,17,'nnn.nnn n.n...n nnn.nnn ..n...n nnn.nnn'); T(8,23,'b.. .b.'); H(11,22,15,22,'p')
  L(5); H(7,6,15,6,'w'); H(11,7,15,7,'w'); H(13,15,16,15,'w'); H(7,15,10,15,'q'); H(5,10,5,12,'l')
end

function art.medkit()
  T(9,4,[[
    ..mmmmmmmmmm.. .mssssssssssb. msbiiiiiiiibsb sb..........bb sb..........bb
  ]]); R(4,8,27,26,'k',3); R(3,8,27,24,'d',3); R(4,8,25,22,'r',2)
  F('h',4,10,7,8,23,8,25,10,10,10,5,14); H(4,13,4,19,'h'); B(6,20,23,23,'d'); H(7,24,21,24,'r')
  L(3); R(3,13,6,21,'i'); B(3,15,5,19,'n'); R(25,13,28,21,'i'); B(26,14,28,18,'n')
  for _,x in ipairs({7,21}) do
    B(x,9,x+2,24,'k'); B(x,9,x+1,21,'n'); H(x,10,x,18,'f'); T(x-1,17,'lllll miibm msssm .bbb.')
  end
  R(10,11,20,22,'d'); R(10,11,20,21,'p'); B(11,11,19,20,'w')
  L(4); B(14,12,16,20,'r'); B(11,15,19,17,'r'); H(16,18,16,20,'d'); T(10,9,'p.pp.pp.pp.'); T(11,23,'h.h.h.h.h')
  L(5); H(11,4,15,4,'l'); H(5,9,8,8,'p'); H(10,12,10,15,'w'); H(6,17,8,17,'w'); D(3,15,'m')
end

-- Frost ampoule and flammable reagent differ in silhouette as well as hue.
function art.cryo_vial()
  R(11,3,20,10,'b'); R(7,8,24,28,'t',4); R(8,8,22,26,'e',4); R(9,9,21,25,'t',3)
  F('q',9,16,13,14,18,16,22,14,21,23,19,25,11,25,9,22); B(10,18,21,23,'e')
  L(3); R(10,3,21,7,'s'); H(11,3,19,3,'l'); B(10,7,21,8,'i'); H(11,9,20,9,'m')
  for x=12,20,3 do H(x,4,x,6,'b') end
  H(8,13,8,21,'m'); H(22,12,22,22,'s'); R(8,24,23,27,'b'); H(9,24,21,24,'l'); H(9,26,18,26,'m')
  L(4); T(11,12,[[
     ....q.... .z..z..z. ..z.z.z.. ...zzz... qzzzzzzzq ...zzz... ..z.z.z.. .z..z..z. ....z....
  ]]); T(17,6,'aaa. cca.'); T(10,21,'qq.. ..qq'); D(19,21,'q')
  L(5); H(9,12,11,10,'z'); H(10,13,10,17,'z'); H(11,3,14,3,'w'); H(10,24,13,24,'z')
end
function art.ignite_vial()
  R(10,4,19,10,'k'); R(6,9,25,28,'i',3); R(7,9,24,26,'d',3); R(8,10,22,25,'r',2)
  B(9,11,10,23,'h'); B(20,13,23,24,'d'); H(8,24,21,24,'c')
  L(3); T(9,3,'..llllll... .mssssssb.. .sbsbsbsb.. .bbbbbbbb.. .cccccccc.. kkkaaaaaakk')
  T(19,5,'..mmss. .sbbbm. is...s. b....s. bb..ss. .bbbs..'); R(6,10,25,12,'b'); H(7,10,22,10,'m'); H(7,11,17,11,'s')
  R(6,24,25,27,'b'); H(7,24,23,24,'m'); H(7,26,16,26,'s'); B(11,13,20,23,'k'); B(12,13,19,23,'d')
  L(4); T(12,13,[[
    ....y... ...yy... ...yy... .y.ayy.. .yaayy.y .aayyyya yaayyyaa yaawyyaa .yawway. ..yyy...
  ]]); T(20,9,'yay. cac. kck.')
  L(5); H(7,10,12,10,'l'); H(11,3,14,3,'w'); H(9,13,9,17,'p'); H(7,24,10,24,'l')
end

function art.smoke_pod()
  E(17,3,26,12,'s'); E(18,4,25,11,'l'); E(19,5,24,10,'-'); R(10,5,18,13,'i'); R(11,6,17,10,'b')
  R(6,10,23,28,'i',3); R(7,10,22,26,'g',2); B(8,12,18,24,'G'); B(9,12,10,24,'o')
  L(3); R(7,10,22,13,'b'); H(8,10,20,10,'m'); H(8,12,19,12,'s'); R(7,24,22,27,'b'); H(8,24,19,24,'m')
  A('i',12,5,18,5,23,10,25,15,25,24); A('m',12,4,18,4,23,9,26,15,26,23); H(24,13,24,23,'s')
  B(7,15,22,22,'u'); B(8,15,18,22,'n'); B(9,15,10,22,'s')
  L(4); T(11,15,'...l.. ..ll.. .ll.l. .l.ll. ..ll.. .ll..l ll..ll ...ll.'); T(11,6,'raaac rrrrd'); H(19,15,19,22,'p')
  L(5); H(12,4,16,4,'w'); H(21,3,23,3,'w'); H(9,10,12,10,'l'); H(9,24,11,24,'l')
end
function art.molotov()
  T(12,5,'mmlmms sgGggb sGGggb sGoggb sGoggb sGGggb sGGggb'); R(7,11,22,28,'g',4); R(8,11,21,26,'G',4)
  R(9,13,20,26,'g',2); B(9,16,20,24,'k'); H(11,25,19,25,'c')
  L(3); F('c',9,18,18,15,20,16,19,23,10,24); H(10,22,18,19,'a'); B(8,16,9,23,'o'); H(21,16,21,24,'b')
  T(12,2,[[
    ....ppppp....... ..ppwwpccpp..... .pwpckk..cppp... .pc.......cpwp.. pppp.......cpwp. cckc........cp..
  ]]); H(12,8,17,8,'a'); H(12,9,17,9,'c')
  L(4); T(10,16,'..ppppppp pppprrrpp ppprrpppp pprppprrp pprrrrrpp pppprrppp ppppppp..'); H(12,6,17,6,'r'); H(12,7,17,7,'d')
  L(5); H(9,14,12,11,'l'); H(8,17,8,20,'w'); H(13,3,17,2,'w'); H(13,9,13,10,'p'); H(11,25,14,25,'y')
end
function art.ap_mag()
  for i=0,2 do
    local x,y=5+i*7,3+(i%2)*2
    T(x,y,[[
      ..m... .mlb.. .msb.. .mib.. lmsbb. lmsbb. aaycc. cyaac. ayyac. ayyak. ayyak. ayyak. ayyak. ayyak. ayyak.
    ]])
  end
  L(3); R(4,15,27,27,'i',2); R(4,15,26,25,'b'); B(5,15,23,16,'s'); H(5,18,25,18,'i'); H(6,25,23,25,'s')
  for x=7,23,4 do B(x,19,x+1,23,'i'); H(x,19,x,22,'n') end
  L(4); B(15,16,19,26,'k'); B(15,16,18,24,'r'); T(15,18,'..yh .hy. yy.. y...'); H(19,14,23,14,'d')
  L(5); for i=0,2 do H(6+7*i,5+(i%2)*2,6+7*i,7+(i%2)*2,'l') end; H(5,15,10,15,'l'); D(15,16,'h')
end

-- 3.5 inch disks: stepped stack, bent steel shutter and two-colour ledger label.
function art.black_floppy()
  for i=2,0,-1 do
    local x,y=3+i*2,7-i*2
    R(x,y,x+21,y+21,'K'); R(x+1,y,x+21,y+20,'b'); R(x+1,y+1,x+20,y+19,'u')
    H(x+2,y,x+17,y,'s'); H(x+20,y+3,x+20,y+15,'n'); H(x+1,y+3,x+1,y+14,'n')
  end
  L(3); R(6,7,20,15,'i'); B(8,7,20,14,'m'); B(9,7,15,13,'l'); B(16,8,18,13,'K'); H(19,8,19,13,'s')
  R(6,16,21,28,'i'); B(7,17,20,27,'p'); B(7,17,20,18,'r'); H(7,26,18,26,'c'); T(4,24,'ii ms'); T(22,24,'ii sb')
  L(4); T(8,20,'bbb.bbb. b.b...b. bbb.bbb. ..b...b. bbb.bbb.'); T(17,20,'rrr rpr rrr'); T(18,24,'ppc pck ckk'); T(21,9,'ra rd')
  L(5); H(10,7,15,7,'w'); H(9,11,12,8,'w'); H(7,5,13,5,'m'); H(4,9,4,14,'s'); H(7,19,11,19,'w')
end

-- An old brass crest, enamel stones set in a dark red velvet lining.
function art.kings_crown()
  E(6,9,25,24,'d'); E(7,9,22,22,'r'); A('h',8,13,11,10,15,10); H(19,11,22,15,'d')
  F('k',3,10,10,16,15,5,21,16,28,9,25,25,21,27,9,27,6,25)
  F('a',3,10,10,17,15,5,21,17,28,9,24,23,7,23)
  F('c',4,13,10,19,15,7,21,19,27,12,23,23,7,23)
  L(3); R(6,21,25,26,'k'); R(6,20,25,24,'a'); H(8,21,23,21,'y'); H(8,23,23,23,'c'); H(9,25,22,25,'a')
  for _,pos in ipairs({{3,9},{15,4},{27,8}}) do T(pos[1]-1,pos[2]-1,'yyc yac .c.') end
  T(11,11,'....y.... ...yyy... ..yayya.. .yacccya. yacccckya ayccckyac .aykkyac. ..ayaac.. ...aac... ....k....')
  A('y',5,14,9,18,11,18); A('a',20,19,24,16,26,13)
  L(4); T(13,14,'..h.. .hhr. hrrrd .rdd. ..d..'); T(8,21,'drr. .dd.'); T(20,21,'hrr. .dd.'); T(13,21,'pwwwp cyyac')
  L(5); H(11,14,14,8,'y'); H(7,20,11,20,'w'); D(14,15,'w'); D(14,3,'w'); H(4,11,7,14,'y'); D(27,7,'w')
end
return art
