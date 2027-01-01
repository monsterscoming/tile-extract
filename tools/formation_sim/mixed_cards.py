"""Reproduce five mixed 6x6 studies. Run with Python and Pillow, next to sim.py."""
from pathlib import Path
from functools import lru_cache
from PIL import Image, ImageDraw, ImageFont
import sim

OUT = Path(__file__).resolve().parents[2] / 'docs/design/formation_cards'
DIR = {'上':(0,-1), '下':(0,1), '左':(-1,0), '右':(1,0)}
CN = dict(b='蓝',o='橙',p='紫')
COMMON = ['ob##..','o.bo..','bboboo','b.boob','..bob.']
# Route expectations: one entry per move; multiple letters in an entry = automatic chain.
DATA = [
 ('M01','三色回摆','三色  /  引力', ['####..','bppobb','pppbop','bboboo','obbopp','vvvv..'],(2,4),{'A':(2,3),'B':(3,3),'C':(3,2)},
  [('上右左右','b3 p3 o3 -','橙','先踩 A，B 从消橙变成消紫。'),('右上左右','- o3 b3 p3','紫','先绕到 B，把紫留到最后。')],
  '同样走四步，同样回 9，终盘相同，武器不同。','第 3 行左端外侧补墙，防止从盘外先吃掉三个紫块。'),
 ('M02','三色转环','三色  /  静态',['.o..pb','..oo.p','.bobb.','oppopb','.poopp','.b.bo.'],(1,2),{'A':(2,2),'B':(3,2),'C':(3,3),'D':(2,3)},
  [('右右下左上','b3 o3 p3 - -','紫','顺时针：A、B、C 依次触发。'),('右下右上左','b3 - p3 - -','紫','逆时针：D 和 B 都缺一块。')],
  '四个点都能消，但走一圈不等于能消四次。','A 脚下是 D 要的橙；C 脚下是 B 要的橙。先后顺序决定能否用上。'),
 ('M03','双色互借','双色  /  静态',COMMON+['.b##bb'],(2,3),{'A':(2,2),'B':(3,2)},
  [('上右','b6 o3','橙','A 取蓝十字，B 只剩竖橙。'),('右上左','- o6 b3','蓝','B 取橙十字，A 只剩竖蓝。')],
  '两个十字互相借脚下的格子，先到的拿 6，后到的拿 3。','保留第 3 行的蓝蓝橙蓝橙橙。若只想拿第一种武器，就绕开第二个点。'),
 ('M04','双色回填','双色  /  引力',COMMON+['.bvvbb'],(2,3),{'A':(2,2),'B':(3,2)},
  [('上','b6o3','橙','A 清蓝，B 上方的橙块补进来。'),('右上','- o6b3','蓝','B 清橙，A 上方的蓝块补进来。')],
  '把 M03 底部两堵墙改成下吸，原来的第二步变成自动连击。','只改 B 列的墙，便只有先踩 A 能自动接上第二段。'),
 ('M05','三色叠层','三色  /  引力',['.####b','.pbppb','obobbo','.oboo.','.bopop','.vvvvo'],(1,3),{'A':(2,3),'B':(2,2),'C':(2,1)},
  [('右','o3b3p3','紫','从底层抽走，三层原地连消。'),('上右下','- b3p3 o3','橙','从中层抽走，再下移收橙。')],
  '同一批色块，快走一步拿紫，绕行三步拿橙。','四列一起下吸。每层中间的异色都要对齐，否则落下后接不起来。')]


def scan(board):
    return {(x,y) for x in range(board.W) for y in range(board.H) if sim.find_player_matches(board,(x,y))}


def play(rows,start,path):
    b=sim.Board(rows); pos=start; frames=[]; log=[]
    for move in path:
        dx,dy=DIR[move];pos=(pos[0]+dx,pos[1]+dy)
        assert b.inb(pos) and not b.blocked(pos)
        segs=[]
        for combo in range(sim.MAX_CHAIN):
            m=sim.find_player_matches(b,pos)
            if not m: break
            before=b.render(); res=sim.clear_and_settle(b,m,pos)
            assert len(m)==1
            c=res['main_color'][0]; n=res['reward_tiles'];segs.append(c+str(n))
            frames.append((before,pos,set(res['cleared_cells'])-{pos},CN[c]+' +'+str(n),b.render(),res['moves']))
        log.append(''.join(segs) or '-')
    return ' '.join(log),frames,b.render(),pos


def check():
    for code,title,kind,rows,start,marks,paths,_,_ in DATA:
        b=sim.Board(rows);assert b.W==b.H==6 and scan(b)==set(marks.values()),code
        assert sim.settle_gravity(b)['moved']==0
        ext=['........']+['.'+r+'.' for r in rows]+['........']
        if code=='M01':
            ext[3]='#'+ext[3][1:]
            ext[4]='#'+ext[4][1:-1]+'#'
        assert scan(sim.Board(ext))=={(x+1,y+1) for x,y in marks.values()}
        finals=[]
        for path,expect,end,_ in paths:
            log,frames,final,pos=play(rows,start,path); assert log==expect and frames[-1][3][0]==end,(code,log)
            assert play(ext,(start[0]+1,start[1]+1),path)[0]==expect
            finals.append((final,pos));print(code,path,log,end)
        if code in ('M01','M05'): assert finals[0]==finals[1]
    assert play(DATA[0][3],(2,4),'左左上上右右右左下')[0]=='- - - - - - p3 - b3o3'
    assert play(COMMON+['.b#vbb'],(2,3),'上')[0]=='b6o3'
    assert play(COMMON+['.b#vbb'],(2,3),'右上')[0]=='- o6'
    assert play(DATA[-1][3],(1,3),'上上右下下')[0]=='- - p3 b3 o3'


INK='#182c3a'; SUB='#48616f'; PAPER='#f4f4ee'; LINE='#cfd6d3'; ACTION='#016e63'
COL={'b':'#58a6fa','o':'#ff9c43','p':'#bb8af5','.':'#e4eae7','#':'#415060','v':'#115f5e'}
@lru_cache(None)
def font(size,bold):return ImageFont.truetype('C:/Windows/Fonts/msyh'+('bd' if bold else '')+'.ttc',size)

def draw(item):
    code,title,kind,rows,start,marks,paths,idea,note=item
    im=Image.new('RGB',(1440,1420),PAPER);d=ImageDraw.Draw(im)
    def txt(x,y,s,sz=30,c=INK,bold=False,anchor='lm'):
        ft=font(sz,bold);box=d.textbbox((x,y),s,font=ft,anchor=anchor);assert box[0]>=0 and box[2]<1440,(s,box)
        d.text((x,y),s,font=ft,fill=c,anchor=anchor)
    def board(x,y,rs,w,labels=None,hit=None,foot=None,moved=None):
        labels=labels or {}; moved=moved or set()
        for j,r in enumerate(rs):
            for i,ch in enumerate(r):
                p=(i,j);xx=x+i*w;yy=y+j*w;cx=xx+w//2;cy=yy+w//2
                rect=(xx+2,yy+2,xx+w-3,yy+w-3);fill=COL[ch]
                if hit is not None and ch in CN and p not in hit and p!=foot:
                    fill=dict(b='#c0d9f0',o='#f5d9bd',p='#dfcef1')[ch]
                d.rounded_rectangle(rect,w//8,fill)
                if p in moved:d.rounded_rectangle((xx+5,yy+5,xx+w-6,yy+w-6),w//10,outline=ACTION,width=3)
                if ch=='v':txt(cx,cy,'↓',int(w*.64),'white',True,'mm')
                if p in labels or p==foot:
                    radius=int(w*.31);d.ellipse((cx-radius,cy-radius,cx+radius,cy+radius),INK if p!=foot else '#fffdf4',outline=INK,width=2)
                    txt(cx,cy,labels.get(p,'我'),int(w*.39),'white' if p!=foot else INK,True,'mm')
                elif hit is not None and p in hit:
                    d.ellipse((cx-5,cy-5,cx+5,cy+5),INK)
    txt(48,63,code,36,ACTION,True);txt(175,60,title,48,INK,True);txt(1386,62,kind+'     6 × 6',31,SUB,True,'rm')
    d.line((48,113,1390,113),LINE,3)
    board(52,148,rows,68,{**{p:k for k,p in marks.items()},start:'起'})
    txt(507,180,'关卡意图',26,ACTION,True)
    import textwrap
    def lines(s,y,sz,limit):
        for ln in textwrap.wrap(s,limit):txt(507,y,ln,sz,INK,True);y+=sz+15
    lines(idea,237,34,24);lines(note,364,27,30)
    txt(507,487,'黑圈标位置，底色保留。浅灰为空，深灰为墙。',25,SUB)
    txt(507,531,'下图按消除分段：白圈是脚下，黑点是本段计分块。',25,SUB)
    for idx,(path,expect,end,explain) in enumerate(paths):
        y=601+idx*399;d.rounded_rectangle((40,y,1400,y+377),23,'#ffffff')
        log,frames,final,pos=play(rows,start,path);energy=sum(len(f[2]) for f in frames)
        txt(67,y+49,'走法 '+str(idx+1),28,ACTION,True);txt(67,y+107,'  '.join(path),36,INK,True)
        txt(67,y+171,f'{len(path)} 步   /   +{energy} 能量   /   最后{end}',26,INK,True)
        for k,ln in enumerate(textwrap.wrap(explain,14)):txt(67,y+244+41*k,ln,26,SUB)
        k=0
        for k,(rs,foot,hit,cap,after,moves) in enumerate(frames):
            bx=520+294*k;board(bx,y+42,rs,40,hit=hit,foot=foot)
            label=next((name for name,pt in marks.items() if pt==foot),'')
            txt(bx+120,y+322,label+'   '+cap,27,INK,True,'mm')
            if k<len(frames)-1:txt(bx+267,y+160,'→',32,SUB,True,'mm')
        if len(frames)<3:
            bx=1108;board(bx,y+42,final,40,foot=pos);txt(bx+120,y+322,'走完后',26,SUB,False,'mm')
    im.save(OUT/(code+'.png'))

if __name__=='__main__':
    check()
    for study in DATA:draw(study)
