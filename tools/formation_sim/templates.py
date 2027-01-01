#!/usr/bin/env python3
"""四消阵法定式表 —— 每条都经 sim.py 复算（check.py 跑断言并打印结果表）。
字段：
  id / name   编号与名称
  kind        static 静态 | dynamic 动态 | anti 反例
  rows        盘面（图例见 sim.py：b/o/p 色块，B/O/P 污染，1/2/3 门，@ 主角落点，. 空，v^<> 引力墙，# 墙/边框，L 岩浆）
  expect      [{"main":..., "counts": {...}}, ...] 连击各段期望；或 {"energy":..,"drag":..} 等整体期望
  two_step    (可选) [(B, [expects...])]：先走 A 结算，再把主角挪到 B 结算
  settle      (可选) 只做一次引力结算、不消块（gadget 类）
"""
from sim import CN

T = []


def add(**kw):
    T.append(kw)


# ───────────────────────── 静态：单步单轴 ─────────────────────────
add(id="S01", name="端点直三", kind="static", rows=["@bbb"],
    expect=[{"main": "blue", "counts": {"blue": 3}}], note="最便宜的四消：主角站在三连一端。+3 能量，换蓝武器。")
add(id="S02", name="夹心直三", kind="static", rows=["bb@b"],
    expect=[{"main": "blue", "counts": {"blue": 3}}], note="同 S01 收益，主角落在三连中间；一侧顶墙时用。")
add(id="S03", name="长龙直段", kind="static", rows=["bbb@bbbb"],
    expect=[{"main": "blue", "counts": {"blue": 7}}], note="整段连续同色全清（不是只消 3 个）：站中间清 7 格 +7。能量=段内色块数（≤10）。")
add(id="S04", name="同轴双色柱", kind="static", rows=["bbb@ooo"],
    expect=[{"main": "blue", "counts": {"blue": 3, "orange": 3}}],
    note="同行（或同列）两侧异色各满 3：6 格双色同清，主色并列按 蓝>橙>紫 → 蓝。")
add(id="S05", name="倾斜双色柱", kind="static", rows=["bbbb@ooo"],
    expect=[{"main": "blue", "counts": {"blue": 4, "orange": 3}}],
    note="4:3 不并列，主色取多的一侧（蓝 4）。把多的一侧换成想要的色即可定向换武器。")

# ───────────────────────── 静态：十字 ─────────────────────────
add(id="S06", name="同色十字", kind="static", rows=[".b..", ".b..", "b@bb", ".b.."],
    expect=[{"main": "blue", "counts": {"blue": 6}}],
    note="横 3 + 竖 3 同色：一步 6 格单色，+6 能量、纯色换装；单次回能性价比最高的静态形。")
add(id="S07", name="异色十字·换蓝", kind="static", rows=[".o..", ".o..", "b@bb", ".o.."],
    expect=[{"main": "blue", "counts": {"blue": 3, "orange": 3}}],
    note="横 3 蓝 + 竖 3 橙，6 格双色清，并列 → 主色蓝。清杂顺手把武器切到蓝。")
add(id="S08", name="异色十字·换橙", kind="static", rows=[".p..", ".p..", "o@oo", ".p.."],
    expect=[{"main": "orange", "counts": {"orange": 3, "purple": 3}}],
    note="横橙 3 + 竖紫 3 → 并列比到橙>紫 → 主色橙。想并列拿紫做不到（紫在并列最低）。")
add(id="S09", name="倾斜异色十字·换紫", kind="static", rows=[".o...", ".o...", "p@ppp", ".o..."],
    expect=[{"main": "purple", "counts": {"purple": 4, "orange": 3}}],
    note="紫 4 : 橙 3，不并列才拿得到紫主色；+7 能量。")
add(id="S10", name="三色十字", kind="static", rows=[".o..", ".o..", ".o..", "b@bb", ".p..", ".p..", ".p.."],
    expect=[{"main": "blue", "counts": {"blue": 3, "orange": 3, "purple": 3}}],
    note="横蓝 3 + 竖橙 3 + 竖紫 3：一步 9 格三色全清，+9（上限 10）；并列 → 蓝。占地 4×7，精英房/大厅用。")

# ───────────────────────── 静态：特殊色块 ─────────────────────────
add(id="S11", name="污染直三", kind="static", rows=["bB@b"],
    expect=[{"main": "blue", "counts": {"blue": 3}}], energy=2, drag=2,
    note="3 格里 1 格污染：只产 2 能量，挂滞重 2。污染块被清是躲不掉的——整段连续同色都会消。")
add(id="S12", name="污染十字", kind="static", rows=[".b..", ".B..", "b@bb", ".b.."],
    expect=[{"main": "blue", "counts": {"blue": 6}}], energy=5, drag=2,
    note="6 格十字里嵌 1 格污染：5 能量 + 滞重 2。清得多反而更亏，制造“要不要贪”的取舍。")
add(id="S13", name="污染双嵌十字", kind="static", rows=[".b..", ".B..", "b@Bb", ".b.."],
    expect=[{"main": "blue", "counts": {"blue": 6}}], energy=4, drag=4,
    note="2 格污染：4 能量 + 滞重 4。3 格污染会顶到滞重上限 6。")
add(id="S14", name="单门直三", kind="static", rows=["1b@b"],
    expect=[{"main": "blue", "counts": {"blue": 3}}], portals=1,
    note="门块当三连的一员：3 能量 + 开这一扇门。门块必须是某条 ≥3 同色线里的一员，否则永远开不了。")
add(id="S15", name="双门同拍（开门十字）", kind="static", rows=["..b.", "..1.", "1b@b", "..b."],
    expect=[{"main": "blue", "counts": {"blue": 6}}], portals=2,
    note="一对同色门各占横轴/竖轴一格，一步同时清掉 → 当场连通。按行序配对：(2,1) 与 (0,2) 是一对。")

# ───────────────────────── 反例 ─────────────────────────
add(id="A01", name="拐角不算", kind="anti", rows=["@bb", "..b"], expect=[],
    note="横竖各自不足 3 不能相加；L 形不是四消。")
add(id="A02", name="断档不算", kind="anti", rows=["b.b@b"], expect=[],
    note="空格/水域/异色都会截断连线；隔一格就接不上。")
add(id="A03", name="异色不相加", kind="anti", rows=["bb@oo"], expect=[],
    note="左 2 蓝 + 右 2 橙 各算各的，谁都不满 3。")
add(id="A04", name="墙/岩浆截断", kind="anti", rows=["b#b@b"], expect=[],
    note="墙、岩浆、死亡宝箱都截断连线；把 # 换成 L 同样不成。")
add(id="A05", name="斜线不算", kind="anti", rows=["b..", ".@b", "..b"], expect=[],
    note="只认经过主角的横、竖两条直线。")
add(id="A06", name="等距对拉抵消（钉）", kind="anti", rows=["<..b..>"], settle={"moves": 0},
    note="左右两面墙对同格等距 → 吸力抵消不动。拿来当“抗引力钉”，保护静态定式不被吸走；不是消除形。")
add(id="A07", name="岩浆托架", kind="anti", rows=["#b#", "#.#", "#L#", "#.#", "#v#"], settle={"moves": 1},
    note="岩浆截断滑落：上格块只落到岩浆上方，不会被吸到底。用来定住色块高度、卡出想要的落点。")
add(id="A08", name="超程不吸（10 格）", kind="anti", rows=["#.#", "#b#", "#b#", "#.#", "#.#", "#.#", "#.#", "#.#", "#.#", "#.#", "#.#", "#.#", "#v#"],
    settle={"moves": 1},
    note="v 墙在 (1,12)：row2 的块距离 10 被吸到墙边（row11），row1 距离 11 超出射程原地不动。超程块=天然的静态摆件。")

# ───────────────────────── 动态 ─────────────────────────
add(id="D01", name="竖消横连（压紧补位）", kind="dynamic", rows=[
    "#######", "##o####", "#b@b.b>", "##o####", "##o####", "#######"],
    expect=[{"main": "orange", "counts": {"orange": 3}}, {"main": "blue", "counts": {"blue": 3}}],
    energy=6, note="原测试用例同款：竖 3 橙清掉 → 同行 > 墙把 3 个蓝压到主角右侧 → 自然连击 2 段。")
add(id="D02", name="横消竖连（悬段落位）", kind="dynamic", rows=[
    "##b###", "##b###", "##b###", "##.###", "#o@oo#", "##.###", "##.###", "##.###", "##v###"],
    expect=[{"main": "orange", "counts": {"orange": 3}}, {"main": "blue", "counts": {"blue": 3}}],
    energy=6, note="三蓝挂在主角同列上方（隔一格空，开局不连）→ 横 3 橙清掉主角格后落到底墙上方，正好贴在主角下方成竖 3。")
add(id="D03", name="翻转入列（三段连）", kind="dynamic", rows=[
    "############", "#....p.....#", "#....b.....#", "#po.o@bbbbp>", "#....p.....#", "#....p.....#", "#....o.....#", "#####v######"],
    expect=[{"main": "blue", "counts": {"blue": 4}}, {"main": "purple", "counts": {"purple": 3}}, {"main": "orange", "counts": {"orange": 3}}],
    energy=10, drag=0,
    note="横墙把同色块推进主角列、列底 v 墙再往下压 → 行与列互为料斗。实测三段，能量到 10 上限。")
add(id="D04", name="余波重排（两拍）", kind="dynamic", rows=[
    "#########", "#.o.....>", "#bobbbo.>", "#.@.....>", "#.o.....>", "#########"],
    expect=[{"main": "orange", "counts": {"orange": 3}}], energy=3,
    two_step=[((2, 2), [{"main": "blue", "counts": {"blue": 4}}])],
    note="A 点竖清 3 橙 → 三行被 > 墙同时右pack一格 → 上一步落 B(2,2) 立刻横 3 蓝。第二拍是“走位定式”不是自动连击。")

# 传送打击：落点格的静态形（把 @ 放在传送落点格；G1 踩入后落到 G2 执行同款结算）
add(id="D05", name="传送落点四消", kind="combo", rows=["bb@b"],
    expect=[{"main": "blue", "counts": {"blue": 3}}], energy=3,
    note="组合技：S15 一步开双门连通 → 踩进 G1 同一次移动落到 G2 → 在 G2 落点照常结算四消。落点格本身必须是能站的门格（已开门=空格）。")


def by_id():
    return {t["id"]: t for t in T}
