"""Print kit cards / Markdown / zip. Python 3 + Pillow, Microsoft YaHei."""
import json,re,zipfile
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from functools import lru_cache
from kit import ROOT,KIT,D,COLORS,walk,hits,sim,compact,join,verify,windows,bfs,short_bridge

OUT=ROOT/'docs/design/formation_cards/kit'
W,H=1560,672
INK='#152c3b'; MUTE='#405e6b'; TEAL='#00675d'; BG='#f3f5f2'; LIN='#cedbd6'; WHITE='#ffffff'
FILL={'b':'#75baff','o':'#ffab5d','p':'#c4a2fb','#':'#344859','v':'#106b61','.':'#e1e7e6'}
ARROW={'上':'↑','下':'↓','左':'←','右':'→'}
@lru_cache(None)
def f(sz,b):return ImageFont.truetype('C:/Windows/Fonts/msyh'+('bd' if b else '')+'.ttc',sz)

def scores(s):
    return ' / '.join('空走' if t=='-' else '→'.join(COLORS[c]+n for c,n in re.findall('([bop])([0-9]+)',t)) for t in s.split())
def pts(s):return sum(map(int,re.findall('[0-9]+',s)))
def end(s):return COLORS[re.findall('[bop]',s)[-1]]
def glyphs(path):return ' '.join(ARROW[a] for a in path)

def draw(t):
    key=t['id'];rows=t['rows'];src=t['start'];active=windows(rows);m={v:k for k,v in t['labels'].items()};dynamic='v' in ''.join(rows)
    im=Image.new('RGB',(W,H),BG);d=ImageDraw.Draw(im)
    def text(x,y,s,sz=30,col=INK,b=False,anchor='lm',width=None):
        while width and d.textlength(s,font=f(sz,b))>width:sz-=1
        assert sz>=21,(key,s,sz)
        box=d.textbbox((x,y),s,font=f(sz,b),anchor=anchor);assert box[2]<=W and box[0]>=0 and box[3]<H and box[1]>=0,(key,s,box)
        d.text((x,y),s,fill=col,font=f(sz,b),anchor=anchor)
    def grid(x,y,rs,u,labels=None,player=None):
        labels=labels or {};live=windows(rs)
        for j,row in enumerate(rs):
            for i,c in enumerate(row):
                a=x+i*u;b=y+j*u;p=(i,j);cx=a+u//2;cy=b+u//2
                d.rounded_rectangle((a+2,b+2,a+u-3,b+u-3),u//8,FILL[c])
                if c=='v':text(cx,cy,'↓',int(u*.65),WHITE,True,'mm')
                if p in labels or p==player:
                    rad=int(.325*u);is_dark=p in live and p!=player
                    d.ellipse((cx-rad,cy-rad,cx+rad,cy+rad),INK if is_dark else WHITE,outline=INK,width=2)
                    text(cx,cy,'起' if p==player else labels[p],int(u*.39),WHITE if is_dark else INK,True,'mm')
                elif p in live:d.ellipse((cx-7,cy-7,cx+7,cy+7),INK)
    d.rounded_rectangle((17,12,W-17,H-12),24,WHITE)
    text(52,69,key,39,TEAL,True);text(184,67,t['name'],43,INK,True)
    kinds='三色' if 'p' in ''.join(rows) else '双色';count=len(sim.Board(rows).charge)
    text(1504,66,f'{kinds}   /   '+('引力' if dynamic else '静态')+f'     {count} 色块     {len(active)} 个初始消点',28,MUTE,True,'rm')
    d.line((52,119,1508,119),LIN,2)
    grid(52,150,rows,72,m,src)
    text(267,613,'6 × 6   /   照左图保留底色',25,MUTE,False,'mm')
    text(530,180,t['goal'],38,TEAL,True,width=967)
    text(530,241,t['tip'],29,INK,False,width=967)
    if src:
        for j,(path,expect) in enumerate(t['paths']):
            y=291+136*j
            d.rounded_rectangle((524,y,1508,y+120),16,'#edf5f3' if not j else '#f2f4f7')
            text(548,y+33,'路线 '+str(j+1),25,MUTE,True);text(683,y+33,glyphs(path),34,INK,True)
            text(1480,y+33,f'{len(path)} 步   +{pts(expect)}   最后{end(expect)}',28,TEAL,True,'rm')
            text(548,y+84,scores(expect),27,INK,False,width=920)
        text(530,583,'从左边第 5 行首格到「起」：'+glyphs(t['approach'][1]),24,MUTE,width=960)
        text(530,624,'黑圈：开局可消　白圈：起点或后续点　 / 分步　→ 同步内连消',23,MUTE,width=960)
    else:
        d.rounded_rectangle((524,297,1508,543),18,'#edf5f3')
        text(569,353,'逐格扫描',28,MUTE,True);text(569,421,f'0 / {count}',63,TEAL,True);text(569,495,'可消点 / 可站格',25,MUTE)
        for j,label in enumerate(['墙和引力墙不可站','普通移动不会改写盘面','标准接缝下仍无跨界四消']):text(990,352+68*j,label,27,INK,True)
        text(530,600,'只限制走位四消，不封锁攻击、道具或已有能量。',27,MUTE)
    return im

def report(samples):
    out=['# 四消拼接库｜9 类混色决策阵 + 6 套禁消阵','先选想让玩家做的决定，再选编号。每块均为 6×6 地形片段，不是完整关卡。`b o p` = 蓝橙紫，`#` 墙，`v` 下吸墙。字母和“起”只是图注，切勿抹掉底色。黑圈是开局消点，白圈字母是后续消点。','## 直接拼接','解压后在含 `kit.py` 的目录运行（Python 3，无需额外依赖）。只输出地形，不写回地图。横排优先紧凑模式；多行用 `+` 分行，行长一致。','```bash\npython kit.py --compact K06 Z02 K03 K08\npython kit.py K02 Z05 K06 + K08 Z03 K05\npython kit.py --test\n```','**紧凑横排**：根据每对邻居自动加 0～2 列。225 种有向组合中 7 种直接贴边，194 种加一列，24 种加两列。不要擅自换色、旋转或调换顺序。','**标准拼接**：核心左上角间隔 12 格，中间留一个 6×6 连接块。横接仅第 5 行从左到右 `boppbo`，竖接仅第 6 列从上到下 `bpobpo`，其余填墙；四块之间的交点仍填墙。只需砌外边界或沿用已验证接口，不必把整张地图做成房间。','**禁消条件**：普通移动、原始色块不被改写、只接库内验证过的模块。任一可通行的横竖连续四格中，都不能有同色占三格或四格（主角可替代第四格）。即使不是连续三同色，`bbob` 也能在橙位清蓝。外接自定义区时复扫边界两侧各三格，检查同列同行 10 格内的外部引力；墙能挡移动，但不保证阻断引力选取。','### 可直接贴的 24×6 地形：连锁 → 禁消 → 保留 → 诱饵','```text\n'+'\n'.join(samples['strip'])+'\n```','## 选型','|编号|定式|设计目标|开局可消 / 可站|\n|---|---|---|---|\n'+'\n'.join(f"|{k}|{v['name']}|{v['goal']}|{len(windows(v['rows']))} / {len(sim.Board(v['rows']).charge)}|" for k,v in KIT.items()),'## 图卡与原始地形','能量从 0 开始，不带加成；上限 10。两条走法是对照，不代表唯一解。步数以“起”为基准，不包括进场。图中“空走”是不产生消除，并非空白地形。']
    for k,t in KIT.items():
        out.extend([f"### {k}　{t['name']}",f"![{t['name']}](cards/{k}.png)",t['tip']])
        if t['start']:
            out.append('从左上角按（列，行）数，起点及标记：'+'，'.join(f'{key}（{x+1}，{y+1}）' for key,(x,y) in [('起',t['start']),*t['labels'].items()])+'。')
            for path,exp in t['paths']:out.append(f'- {path}：{scores(exp)}；共 +{pts(exp)}，最后{end(exp)}。')
        out.append('```text\n'+'\n'.join(t['rows'])+'\n```')
    out.extend(['## 边界与复验','按 `core/systems/battle_system.gd` 的横竖判定和引力规则、`core/commands/move_player_command.gd` 的落地循环、`core/data/raid_room.gd` 的可用地形字符制作。模拟器逐格判定与独立四格窗口交叉核对；枚举每个已结算盘面的全部触发点，不限制玩家寻路。73 个盘面状态、72 条消除转移（按模块相加），18 条示范走法；禁消区 194 个可站格。标准 450 组、紧凑 225 组有向邻接均复验。','不替代 Godot 运行与战斗试玩。代码块仅用于替换地形片段；正式整图还需满足尺寸、出生、撤离、点位等校验。新增引力墙、道具、可变地形或改动周边配色后须重新验收。'])
    return '\n\n'.join(out)+'\n'

if __name__=='__main__':
    verify();OUT.mkdir(parents=True,exist_ok=True);(OUT/'cards').mkdir(exist_ok=True)
    items=list(KIT.values());files=[]
    for j in range(5):
        plate=Image.new('RGB',(W,3*H),BG)
        for i,t in enumerate(items[3*j:3*j+3]):
            sheet=draw(t);plate.paste(sheet,(0,i*H));p=OUT/'cards'/(t['id']+'.png');sheet.save(p);files.append(p)
        p=OUT/f'group{j+1}.png';plate.save(p);files.append(p)
    samples={'strip':compact(['K06','Z02','K03','K08']),'grid':join([['K02','Z05','K06'],['K08','Z03','K05']])}
    for name,r in samples.items():
        b=sim.Board(r);assert hits(b)==windows(r) and not sim.settle_gravity(b)['moved'];assert len(bfs(b,(0,4)))==len(b.charge)
        p=OUT/(name+'.txt');p.write_text('\n'.join(r)+'\n',encoding='utf-8');files.append(p)
    p=OUT/'拼接手册.md';p.write_text(report(samples),encoding='utf-8');files.append(p)
    p=OUT/'tiles.json';p.write_text(json.dumps({k:v['rows'] for k,v in KIT.items()},ensure_ascii=False,indent=2),encoding='utf-8');files.append(p)
    with zipfile.ZipFile(OUT/'TileExtract-kit.zip','w',compression=zipfile.ZIP_DEFLATED) as z:
        for p in files:z.write(p,p.relative_to(OUT).as_posix())
        for s in ['sim.py','kit.py']:z.write(Path(__file__).with_name(s),s)
    print(OUT)
