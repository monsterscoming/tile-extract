"""TileExtract mixed formation library. python kit.py --test | python kit.py K02 Z03 K08 + Z02 K05 Z06
Each id occupies 6x6. Separators mirror the verified horizontal / vertical test fixtures.
"""
from collections import deque
from itertools import product
from pathlib import Path
import sys
import sim

ROOT = Path(__file__).resolve().parents[2]
D = {'上':(0,-1),'下':(0,1),'左':(-1,0),'右':(1,0)}
COLORS = {'b':'蓝','o':'橙','p':'紫'}
# Display coordinates are 1-based (column, row). A mark labels the terrain, never replaces it.
KIT = {}
def add(key,name,raw,goal,tip,start=None,marks='',paths=()):
    def point(s): return (int(s[0])-1, int(s[1])-1)
    rows = raw.split(); labels={q[0]:point(q[1:]) for q in marks.split()}
    KIT[key]=dict(id=key,name=name,rows=rows,goal=goal,tip=tip,start=point(start) if start else None,labels=labels,paths=paths)

add('K01','互斥阵','b#oobb oo#bbb bboboo obbo## bobobo oo#bbo','一次补给，蓝橙只能选一个。','两个落点互借脚下的颜色。先拿任意一边，另一边就断了。','34','A33 B43', [('上右','b3 -'),('右上左','- o3 -')])
add('K02','递减阵','bo##bb obboob bboboo #obob# bobobo ob##oo','先拿 6，再拿 3 要换武器。','两个十字共用横线。先手拆横线，后手还能用自己的竖线。','34','A33 B43',[('上右','b6 o3'),('右上左','- o6 b3')])
add('K03','保留阵','bpbopp poo#bo pbobbp #pbboo pbopob bppobo','先绕一步，留住脚下那块橙。','A 脚下的橙是 B 的支点。先触发 B，仍能回 A 收蓝。','23','A33 B34',[('右下','b3 -'),('下右上','- o3 b3')])
add('K04','顺序阵','poobpb pboobp obobbo oppopb ppoopp pbpboo','同样绕一圈，顺序值 3 能量。','A 会拆掉 D，C 会拆掉 B。先去 B 再去 C，能多拿一次橙。','23','A33 B43 C44 D34',[('右右下左上','b3 o3 p3 - -'),('右下右上左','b3 - p3 - -')])
add('K05','换色阵','####bp bppobb pppbop bboboo obbopp vvvvpo','同一步数、同一终盘，选橙或紫。','先到 A，紫块落到 B 左边；先到 B，橙色先结算。','35','A34 B44 C43',[('上右左右','b3 p3 o3 -'),('右上左右','- o3 b3 p3')])
add('K06','连锁阵','p####b bpbppb obobbo #oboo# pbopop ovvvvo','一步收三层，或绕路把橙留到最后。','底层 A 一抽，上面两层依次补位。中层 B 先抽则底层保留。','24','A34 B33 C32',[('右','o3b3p3'),('上右下','- b3p3 o3')])
add('K07','重构阵','b####p oopbbo pbobob pooppp obbopp bvvvvo','一个入口，掉落后才出现两个新选项。','A 清紫后，上方 B 得蓝 4，右侧 C 得橙 3。二者都需再走一步。','24','A34 B33 C44',[('右上','p3 b4'),('右右','p3 o3')])
add('K08','诱饵阵','obo#po pobbob obbobb pbobb# opbopo boppoo','立刻拿 6，还是分三次拿 9？','A 一次拆掉三条小线。绕行先踩 B，再走 C、D，沿途分次取用。','33','A34 B22 C43 D52',[('下','b6'),('左上右下右上右','- b3 - - b3 - b3')])
add('K09','循环穿插阵','#####p obpobb obppop pbobbo ppboop vvvvvo','A 去一次拿蓝，再回来能拿橙。','先 A 后 B 再回 A。若先踩左边的 C，A 就断了。不是无限刷新。','35','A34 B24 C25 D53',[('上左右','b3 p3 o3'),('左上右','b3 - -')])
add('Z01','双色编织','obboob boobbo obboob boobbo obboob boobbo','满铺双色，横竖都不产能。','每段连续四格都是两蓝两橙。适合让玩家一眼认出断供带。')
add('Z02','三色斜纹','bopbop opbopb pbopbo bopbop opbopb pbopbo','斜线成片，直线永远凑不齐。','用于区域分界。斜向同色不参与四消，横竖四格至多两块同色。')
add('Z03','三色散铺','bbpobp opobpb boppob pobpoo obpbpo bboopp','看着像普通混色地面，仍然零消。','适合短距离资源空窗。若必须提前规划，入口要给断供提示。')
add('Z04','双短墙','obobob bo##bo bboobb oobboo ob##ob bobobo','两道短墙分出上下绕行路线。','中间两排可横穿。用墙分隔视线，不给绕行者额外能量。')
add('Z05','单口闸','ob##ob ob##oo bo##bb bo##bo obboob ob##oo','左右只在第 5 行相通。','适合单线追击或撤离前的窄口。中途没有补能点。')
add('Z06','封底引力井','p####b ooppbb bpbopo obpbpo pbbpob ovvvvp','有吸力，也没有可消位。','四列已压实。别挖掉底块或改动上沿，避免外区消除后重新排列。')
H='boppbo'; V='bpobpo'

def join(layout):
    nr,nc=len(layout),len(layout[0]); assert nc and all(len(row)==nc for row in layout)
    w=12*nc-6;h=12*nr-6
    grid=[['#']*w for _ in range(h)]
    for j,row in enumerate(layout):
        for i,key in enumerate(row):
            x,y=i*12,j*12
            for k,line in enumerate(KIT[key]['rows']): grid[y+k][x:x+6]=line
            if i: grid[y+4][x-6:x]=H
            if j:
                for k,ch in enumerate(V):grid[y-6+k][x+5]=ch
    return [''.join(row) for row in grid]

def hits(b):return {(x,y) for y in range(b.H) for x in range(b.W) if sim.find_player_matches(b,(x,y))}

def windows(rows):
    # Independent oracle: in a wall-free length-4 window the other 3 must be identical.
    found=set()
    for dx,dy in ((1,0),(0,1)):
        for x in range(len(rows[0])-3*dx):
            for y in range(len(rows)-3*dy):
                pts=[(x+k*dx,y+k*dy) for k in range(4)];s=''.join(rows[j][i] for i,j in pts)
                if set(s)-set('bop.'):continue
                for c in COLORS:
                    if s.count(c)==4:found.update(pts)
                    if s.count(c)==3:found.update(pt for pt,l in zip(pts,s) if l!=c)
    return found

def plus(a,b):return a[0]+b[0],a[1]+b[1]
def bfs(b,src,avoid=()):
    seen={src:''};q=deque([src]);assert not b.blocked(src) and src not in avoid
    while q:
        u=q.popleft()
        for d,delta in D.items():
            v=plus(u,delta)
            if b.inb(v) and not b.blocked(v) and v not in seen and v not in avoid:
                seen[v]=seen[u]+d;q.append(v)
    return seen

def walk(rows,at,path):
    b=sim.Board(rows);log=[];frames=[]
    for d in path:
        at=plus(at,D[d]);assert b.inb(at) and not b.blocked(at),(path,at)
        segs,_,_=sim.resolve_at(b,at);log.append(''.join(i['main'][0]+str(i['gain']) for i in segs) or '-')
        frames.append((at,b.render(),segs))
    return ' '.join(log),frames

def closure(rows):
    # Over-approximation: every live trigger may be used regardless of access, until no new board.
    todo=[rows];seen=set();edges=0
    while todo:
        r=todo.pop();key=tuple(r)
        if key in seen:continue
        seen.add(key);b=sim.Board(r);assert not sim.settle_gravity(b)['moved']
        pts=hits(b);assert pts==windows(r)
        for p in pts:
            z=b.copy();sim.resolve_at(z,p);todo.append(z.render());edges+=1
    return seen,edges

def short_bridge(left,right):
    # Single-row packing only. All gravity in this set is vertical, so no new gravity column.
    g,h=closure(KIT[left]['rows'])[0],closure(KIT[right]['rows'])[0]
    if all(not windows([x[-3:]+y[:3]]) for a,b in product(g,h) for x,y in zip(a,b)):
        return ''
    for n in range(1,6):
        for chars in product('bop',repeat=n):
            s=''.join(chars)
            if all(not windows([a[4][-3:]+s+b[4][:3]]) for a,b in product(g,h)):return s
    raise ValueError('No safe bridge')

def compact(keys):
    r=KIT[keys[0]]['rows'][:]
    for a,b in zip(keys,keys[1:]):
        link=short_bridge(a,b)
        r=[x+(link if y==4 else '#'*len(link))+KIT[b]['rows'][y] for y,x in enumerate(r)]
    return r

def verify():
    groups={};total=edges=0
    for key,item in KIT.items():
        r=item['rows'];s=item['start'];b=sim.Board(r);assert b.W==b.H==6 and not set(''.join(r))-set('bop#v')
        pts=hits(b);assert pts==windows(r);assert not sim.settle_gravity(b)['moved']
        assert len(bfs(b,(0,4)))==len(b.charge),(key,'split')
        assert all(p in b.charge for p in [(0,4),(5,4),(5,0),(5,5)])
        assert set(pts)=={v for k,v in item['labels'].items() if not (key=='K07' and k!='A' or key=='K09' and k=='B')},(key,pts)
        if s:
            gates=[(p,bfs(b,p,pts)[s]) for p in [(0,4),(5,4),(5,0),(5,5)] if p not in pts and s in bfs(b,p,pts)]
            assert gates,(key,'no safe entrance');item['approach']=gates[0];ends=[]
            for route,expected in item['paths']:
                log,frames=walk(r,s,route);assert log==expected,(key,route,log);ends.append(frames[-1][:2])
                assert sum(i['gain'] for _,_,f in frames for i in f)<=10
            if key in ('K05','K06'):assert ends[0]==ends[1]
            if key in ('K01','K08'):assert not hits(sim.Board(ends[0][1]))
            if key=='K07':assert hits(sim.Board(walk(r,s,'右')[1][0][1]))=={(2,2),(3,3)}
        else:assert not pts;total+=len(b.charge)
        states,n=closure(r);groups[key]=states;edges+=n
        print(key,len(b.charge),len(pts),len(states),item.get('approach','-'),flush=True)
    # Check every crossing straight four-cell window over ALL settled combinations.
    widths={}
    for axis in ('H','V','compact'):
        for a,b in product(KIT,repeat=2):
            if axis=='compact':
                r=compact([a,b]);w=len(r[0])-12;widths[w]=widths.get(w,0)+1
                off=(6+w,0)
            else:
                for u,v in product(groups[a],groups[b]):
                    strip=(u[4][-3:]+H+v[4][:3]) if axis=='H' else (''.join(x[5] for x in u[-3:])+V+''.join(x[5] for x in v[:3]))
                    assert not windows([strip]),('seam',axis,a,b,strip)
                r=join([[a,b]] if axis=='H' else [[a],[b]])
                off=(12,0) if axis=='H' else (0,12)
            z=sim.Board(r);assert not sim.settle_gravity(z)['moved']
            assert len(bfs(z,(0,4)))==len(z.charge)
            assert hits(z)==windows(KIT[a]['rows'])|{plus(p,off) for p in windows(KIT[b]['rows'])}
            for key,shift in ((a,(0,0)),(b,off)):
                it=KIT[key]
                for path,expect in it['paths']:
                    log,frames=walk(r,plus(it['start'],shift),path);assert log==expect,(axis,a,b,path,log)
                    for _,after,_ in frames:
                        for j,row in enumerate(after):
                            for i,c in enumerate(row):
                                if not(shift[0]<=i<shift[0]+6 and shift[1]<=j<shift[1]+6):assert c==r[j][i]
    print('No-clear cells',total,'states',sum(map(len,groups.values())),'edges',edges,'ordered seams',2*len(KIT)**2,'compact',widths)

if __name__=='__main__':
    if len(sys.argv)==1 or sys.argv[1]=='--test':verify()
    else:
        tight=sys.argv[1]=='--compact'
        layout=[s.split() for s in ' '.join(sys.argv[2 if tight else 1:]).upper().split('+')]
        if not layout[0] or not all(len(row)==len(layout[0]) and all(k in KIT for k in row) for row in layout):raise SystemExit('Use K01..K09, Z01..Z06, + between equal rows')
        if tight and len(layout)>1:raise SystemExit('--compact takes a single row')
        rows=compact(layout[0]) if tight else join(layout)
        if len(rows)>96 or len(rows[0])>128:raise SystemExit('Exceeds RaidRoom limits')
        print('\n'.join(rows))
