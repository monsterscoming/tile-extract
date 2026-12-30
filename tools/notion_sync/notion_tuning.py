#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""TileExtract 数值 ↔ Notion 双向同步。

设计：项目源码是运行时事实，Notion 是编辑 + 评估面板。
  - 数据表区块（ITEMS / CONTAINERS / WEAPONS / ENEMIES / KIT / CONSUMABLES / DEVICES / TASKS / FACILITIES /
    BIOMES / NEUTRALS / PICKUPS / TERRAINS）由本脚本按 Notion 行重新生成（区块由 `# >>> NOTION TUNING:xxx >>>` 标记包住）。
  - 散落常量（能量上限、连击概率、窗口时长……）按 GLOBAL_SPECS 里的精确正则替换；
    每条规则必须恰好匹配 1 次，否则报错中止（不会静默改错位置）。
  - 关卡 .tres 只回写 title / turn_limit / exit_turns / turn_pickups / cache_tier 五个字段。
  - Notion 里的「评估备注」只读回 Notion，不回写项目、也不会被 push 覆盖。
  - 在 Notion 新增行 → 追加进项目数据表；在 Notion 删除行 → 不会删除项目数据（防误删）。

命令（在项目根目录执行）：
  python tools/notion_sync/notion_tuning.py validate
  python tools/notion_sync/notion_tuning.py export [--rows-out docs/tuning/notion_rows.json]
  python tools/notion_sync/notion_tuning.py apply --rows <rows.json> [--dry-run]
  python tools/notion_sync/notion_tuning.py pull [--dry-run]      # 需要 NOTION_TOKEN
  python tools/notion_sync/notion_tuning.py push                  # 需要 NOTION_TOKEN
  python tools/notion_sync/notion_tuning.py check                 # pull --dry-run 的别名

直连 Notion 需要：环境变量 NOTION_TOKEN（Notion integration secret）+ 已填好 data_source_id 的
tools/notion_sync/notion_config.json。
"""
from __future__ import annotations

import argparse
import datetime as _dt
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG_PATH = Path(__file__).resolve().parent / "notion_config.json"
NOTION_VERSION = "2025-09-03"
NOTION_BASE = "https://api.notion.com/v1"


class SyncError(RuntimeError):
    pass


# --------------------------------------------------------------------------
# 基础读写（保留原文件换行风格）
# --------------------------------------------------------------------------

def _read_raw(rel: str):
    path = ROOT / rel
    raw = path.read_bytes()
    nl = "\r\n" if b"\r\n" in raw else "\n"
    return raw.decode("utf-8").replace("\r\n", "\n"), nl


def _write_raw(rel: str, text: str, nl: str) -> None:
    data = text.replace("\r\n", "\n")
    if nl == "\r\n":
        data = data.replace("\n", "\r\n")
    (ROOT / rel).write_bytes(data.encode("utf-8"))


def _block_re(name: str):
    return re.compile(
        r"^# >>> NOTION TUNING:%s >>>[^\n]*\n(.*?)^# <<< NOTION TUNING:%s <<<$"
        % (re.escape(name), re.escape(name)),
        re.M | re.S,
    )


def _get_block(text: str, name: str) -> str:
    m = _block_re(name).search(text)
    if not m:
        raise SyncError("找不到同步区块标记 NOTION TUNING:%s" % name)
    return m.group(1)


def _replace_block(text: str, name: str, body: str) -> str:
    m = _block_re(name).search(text)
    if not m:
        raise SyncError("找不到同步区块标记 NOTION TUNING:%s" % name)
    return text[: m.start(1)] + body.rstrip("\n") + "\n" + text[m.end(1) :]


# --------------------------------------------------------------------------
# GDScript 字面量解析（只覆盖本项目数据表用到的语法：dict/list/str/num/bool/Color(...)）
# --------------------------------------------------------------------------

class Raw(str):
    """保留原样的 GDScript 表达式（如 Color("f2aa4e")）。"""


class GDLiteral:
    def __init__(self, text: str):
        self.s = text
        self.i = 0
        self.n = len(text)

    def ws(self):
        while self.i < self.n:
            ch = self.s[self.i]
            if ch in " \t\r\n":
                self.i += 1
            elif ch == "#":  # 行注释
                nl = self.s.find("\n", self.i)
                self.i = self.n if nl < 0 else nl + 1
            else:
                break

    def parse(self):
        v = self.value()
        self.ws()
        if self.i != self.n:
            raise SyncError("GDScript 字面量解析后有多余内容: %r" % self.s[self.i : self.i + 40])
        return v

    def value(self):
        self.ws()
        if self.i >= self.n:
            raise SyncError("GDScript 字面量意外结束")
        c = self.s[self.i]
        if c == "{":
            return self.dict()
        if c == "[":
            return self.list()
        if c == '"' or c == "'":
            return self.string()
        if c == "&" and self.i + 1 < self.n and self.s[self.i + 1] in "\"'":
            self.i += 1
            return self.string()
        m = re.match(r"-?\d+(?:\.\d+)?", self.s[self.i :])
        if m:
            tok = m.group(0)
            self.i += m.end()
            return float(tok) if "." in tok else int(tok)
        m = re.match(r"[A-Za-z_][A-Za-z_0-9]*", self.s[self.i :])
        if m:
            word = m.group(0)
            self.i += m.end()
            if word == "true":
                return True
            if word == "false":
                return False
            self.ws()
            if self.i < self.n and self.s[self.i] == "(":
                start = self.i
                depth = 0
                while self.i < self.n:
                    ch = self.s[self.i]
                    self.i += 1
                    if ch == "(":
                        depth += 1
                    elif ch == ")":
                        depth -= 1
                        if depth == 0:
                            break
                return Raw(word + self.s[start : self.i])
            return Raw(word)
        raise SyncError("GDScript 字面量无法解析: %r" % self.s[self.i : self.i + 30])

    def string(self):
        q = self.s[self.i]
        self.i += 1
        out = []
        while self.i < self.n:
            ch = self.s[self.i]
            self.i += 1
            if ch == "\\":
                nxt = self.s[self.i]
                self.i += 1
                out.append({"n": "\n", "t": "\t", "r": "\r", '"': '"', "'": "'", "\\": "\\"}.get(nxt, nxt))
            elif ch == q:
                if self.i < self.n and self.s[self.i] == q:  # 不常见，但允许 ""
                    out.append(q)
                    self.i += 1
                    continue
                return "".join(out)
            else:
                out.append(ch)
        raise SyncError("GDScript 字符串未闭合")

    def dict(self):
        self.i += 1
        out = {}
        self.ws()
        if self.i < self.n and self.s[self.i] == "}":
            self.i += 1
            return out
        while True:
            self.ws()
            k = self.value()
            if not isinstance(k, str):
                raise SyncError("字典键必须是字符串，得到 %r" % (k,))
            self.ws()
            if self.s[self.i] != ":":
                raise SyncError("字典缺少冒号: %r" % self.s[self.i : self.i + 20])
            self.i += 1
            out[str(k)] = self.value()
            self.ws()
            if self.i >= self.n:
                raise SyncError("字典未闭合")
            if self.s[self.i] == ",":
                self.i += 1
                self.ws()
                if self.i < self.n and self.s[self.i] == "}":
                    self.i += 1
                    return out
                continue
            if self.s[self.i] == "}":
                self.i += 1
                return out
            raise SyncError("字典分隔符错误: %r" % self.s[self.i : self.i + 20])

    def list(self):
        self.i += 1
        out = []
        self.ws()
        if self.i < self.n and self.s[self.i] == "]":
            self.i += 1
            return out
        while True:
            out.append(self.value())
            self.ws()
            if self.i >= self.n:
                raise SyncError("列表未闭合")
            if self.s[self.i] == ",":
                self.i += 1
                self.ws()
                if self.i < self.n and self.s[self.i] == "]":
                    self.i += 1
                    return out
                continue
            if self.s[self.i] == "]":
                self.i += 1
                return out
            raise SyncError("列表分隔符错误: %r" % self.s[self.i : self.i + 20])


def _parse_const(text: str, var: str):
    m = re.search(r"^const %s := " % re.escape(var), text, re.M)
    if not m:
        raise SyncError("找不到 const %s := ..." % var)
    p = GDLiteral(text[m.end() :])
    return p.value()


def _gd_num(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        if v.is_integer():
            return str(int(v))
        return ("%.6f" % v).rstrip("0").rstrip(".")
    raise SyncError("不是数字: %r" % (v,))


def _gd_str(s: str) -> str:
    return json.dumps(str(s), ensure_ascii=False)


def _to_int(v, field: str) -> int:
    if isinstance(v, bool):
        raise SyncError("%s 应为整数，得到布尔值" % field)
    if isinstance(v, int):
        return v
    if isinstance(v, float) and v.is_integer():
        return int(v)
    if isinstance(v, str) and re.fullmatch(r"-?\d+", v.strip()):
        return int(v.strip())
    raise SyncError("%s 应为整数，得到 %r" % (field, v))


def _to_num(v, field: str):
    if isinstance(v, bool):
        raise SyncError("%s 应为数字，得到布尔值" % field)
    if isinstance(v, (int, float)):
        if isinstance(v, float) and v.is_integer():
            return int(v)
        return v
    if isinstance(v, str):
        try:
            f = float(v) if "." in v else int(v)
            return int(f) if isinstance(f, float) and f.is_integer() else f
        except ValueError:
            pass
    raise SyncError("%s 应为数字，得到 %r" % (field, v))


# --------------------------------------------------------------------------
# 全局参数：每个参数一条精确回写规则
# --------------------------------------------------------------------------

def _spec(key, name, group, unit, file, symbol, pattern, desc, status="当前", lo=None, hi=None, flags=0):
    return dict(key=key, name=name, group=group, unit=unit, file=file, symbol=symbol,
                pattern=pattern, desc=desc, status=status, lo=lo, hi=hi, flags=flags)


GLOBAL_SPECS = [
    _spec("energy_max", "能量上限", "战斗", "点", "core/models/battle_model.gd", "BattleModel.ENERGY_MAX",
          r"(^const ENERGY_MAX := )(\d+)(\s*$)",
          "共享能量池上限；四消充能与补给回能都会被截断到此值。", lo=1, hi=99, flags=re.M),
    _spec("max_chain", "最大连击段数", "战斗", "段", "core/commands/move_player_command.gd",
          "MovePlayerCommand.MAX_CHAIN",
          r"(^const MAX_CHAIN := )(\d+)(\s*$)",
          "一次移动最多触发的四消段数（含首段）；引力结算后若主角脚下自然又成四连就继续消，不再掷概率。",
          lo=1, hi=20, flags=re.M),
    _spec("gravity_range", "引力墙作用范围", "地图", "格", "core/systems/battle_system.gd",
          "BattleSystem.GRAVITY_RANGE",
          r"(^const GRAVITY_RANGE := )(\d+)(\s*$)",
          "引力墙沿其正对的线（行/列）把带颜色的色块朝墙压紧的最大格距；超出范围的色块不受影响。",
          lo=1, hi=64, flags=re.M),
    _spec("match_clear_threshold", "四消阈值（同色格数）", "战斗", "格", "core/systems/battle_system.gd",
          "BattleSystem.find_player_matches",
          r"(if cells\.size\(\) >= )(\d+)(:)",
          "横或竖一条直线经过主角的连续同色块达到该数即触发四消（同色 3 格 + 主角 = 4）；消除后原地留空白格，不生成新色块。", lo=1, hi=10),
    _spec("max_loadout", "战斗补给槽上限", "整备", "件", "core/commands/setup_battle_command.gd",
          "SetupBattleCommand.MAX_LOADOUT",
          r"(^const MAX_LOADOUT := )(\d+)(\s*$)",
          "进战斗时自动从背包挑进补给栏的消耗品上限（数字键 1-4）。", lo=0, hi=9, flags=re.M),
    _spec("window_time", "交锋窗口时长", "战斗", "秒", "scenes/battle.gd", "WINDOW_TIME",
          r"(^const WINDOW_TIME := )(\d+(?:\.\d+)?)(\s*$)",
          "敌人每次攻击结算前，可输入 1 次交锋（方向键借步走位 / 空格弹反）的窗口时长。", lo=0.05, hi=10.0, flags=re.M),
    _spec("dash_window_bonus", "反应披风：交锋窗口加成", "整备", "秒", "scenes/battle.gd",
          "battle.gd:_open_window",
          r"(WINDOW_TIME \+ \()(\d+(?:\.\d+)?)( if _model\.has_gear and _model\.kit\.y == 2 else 0\.0\))",
          "护具「反应披风」（kit.y == 2）附带的交锋窗口延长。", lo=0.0, hi=5.0),
    _spec("parry_cost", "弹反耗能", "战斗", "点", "core/models/battle_model.gd", "BattleModel.PARRY_COST",
          r"(^const PARRY_COST := )(\d+)(\s*$)",
          "交锋窗口里按空格弹反成功扣的能量：成立需此刻站在红区内且能量 ≥ 该值；成立则原地不动、反弹 100% 该次伤害并令攻击者硬直（不占借步额度，只受能量限制）。",
          lo=0, hi=99, flags=re.M),
    _spec("penalty_status_turns", "污染色块：滞重持续", "战斗", "回合", "core/models/battle_model.gd",
          "BattleModel.PENALTY_STATUS_TURNS",
          r"(^const PENALTY_STATUS_TURNS := )(\d+)(\s*$)",
          "四消清掉 1 格污染（惩罚）色块时给玩家挂的「滞重」持续行动数（每清 1 格加这么多，触发当拍不加价）。", lo=0, hi=12, flags=re.M),
    _spec("status_max_turns", "负面状态叠加上限", "战斗", "回合", "core/models/battle_model.gd",
          "BattleModel.STATUS_MAX_TURNS",
          r"(^const STATUS_MAX_TURNS := )(\d+)(\s*$)",
          "同一负面状态（当前只有「滞重」）剩余回合叠加的封顶值，防止一次连清多格污染把整局回合锁死。", lo=1, hi=24, flags=re.M),
    _spec("drag_move_tax", "滞重：每次移动额外耗回合", "战斗", "回合", "core/data/battle_catalog.gd",
          "BattleCatalog.STATUSES.drag.move_tax",
          r'("move_tax": )(\d+)',
          "「滞重」生效期间每次移动额外消耗的回合数（BattleSystem.move_turn_extra 累加；只在移动时加价，攻击/搜索/互动不加价）。", lo=0, hi=5),
    _spec("dodge_damage_mult", "完美闪避：下次攻击倍率", "战斗", "倍", "core/commands/attack_command.gd",
          "AttackCommand._on_execute",
          r"(damage = int\(ceil\(float\(damage\) \* )(\d+(?:\.\d+)?)(\)\))",
          "完美闪避后下一次攻击的伤害倍率（向上取整）。", lo=1.0, hi=10.0),
    _spec("resonance_bonus", "核心·共振：主武器色伤害加成", "整备", "点", "core/models/battle_model.gd",
          "BattleModel.weapon_damage",
          r"(kit\.z == 0 and equipped_color == BattleCatalog\.COLOR_ORDER\[kit\.x\]:\s*\n\s*damage \+= )(\d+)",
          "核心「共振」（kit.z == 0）用主武器槽位色攻击时的额外伤害。", lo=0, hi=999),
    _spec("flow_energy_bonus", "核心·回流：每次四消额外回能", "整备", "点",
          "core/commands/move_player_command.gd", "MovePlayerCommand._resolve_matches",
          r"(var gain := reward_tiles \+ \()(\d+)( if model\.has_gear and model\.kit\.z == 1 else 0\))",
          "核心「回流」（kit.z == 1）每次四消在可产能量的普通色块数（污染色块不计）之外额外回复的能量。", lo=0, hi=99),
    _spec("reverse_heal", "核心·逆转：闪避/弹反回血", "整备", "点",
          "core/commands/resolve_enemy_action_command.gd", "ResolveEnemyActionCommand._resolve_attack",
          r"(kit\.z == 2 and outcome in \[\"dodge\", \"parry\"\]:\s*\n\s*model\.set_player_hp\(model\.player_hp \+ )(\d+)",
          "核心「逆转」（kit.z == 2）成功闪避或弹反时恢复的生命。", lo=0, hi=999),
    _spec("pad_med_heal", "回复格（med）：回血", "地图", "点", "core/models/battle_model.gd",
          "BattleModel.set_player_pos",
          r"(\"med\":\s*set_player_hp\(player_hp \+ )(\d+)(\))",
          "踩到回复格（med）回复的生命；触发后该格消失。", lo=0, hi=999),
    _spec("pad_power_energy", "充能格（power）：回能", "地图", "点", "core/models/battle_model.gd",
          "BattleModel.set_player_pos",
          r"(\"power\":\s*set_energy\(energy \+ )(\d+)(\))",
          "踩到充能格（power）回复的能量；触发后该格消失。", lo=0, hi=99),
    _spec("pad_spike_damage", "陷阱格（spike）：伤害", "地图", "点", "core/models/battle_model.gd",
          "BattleModel.set_player_pos",
          r"(\"spike\":\s*damage_player\()(\d+)(\))",
          "踩到陷阱格（spike）受到的伤害；触发后该格消失。", lo=0, hi=999),
    _spec("reveal_radius", "大地图探索视野半径", "地图", "格", "core/models/battle_model.gd",
          "BattleModel._refresh_weather_sight",
          r"(func _refresh_weather_sight\(\) -> void:[\s\S]*?reveal_radius = )(\d+)( if width > 16 or height > 10 else 0)",
          "地图宽 > 16 或高 > 10 时开启的圆形探索视野（0 = 不遮罩，全部可见）；主图与副本子关卡通用（configure_sub_room 共用同一规则）。", lo=0, hi=30),
    _spec("grid_width", "背包/仓库/战利品格宽度", "搜刮", "格", "core/models/grid_model.gd",
          "GridModel.DEFAULT_WIDTH",
          r"(^const DEFAULT_WIDTH := )(\d+)(\s*$)",
          "GridModel 默认宽度（6×4 = 24 格）；背包、仓库、容器战利品格共用（仓库同时用于库房升级后的宽度）。", lo=1, hi=20, flags=re.M),
    _spec("grid_height", "背包/仓库/战利品格高度", "搜刮", "格", "core/models/grid_model.gd",
          "GridModel.DEFAULT_HEIGHT",
          r"(^const DEFAULT_HEIGHT := )(\d+)(\s*$)",
          "GridModel 默认高度（6×4 = 24 格）；仓库初始高度另见 stash_height。", lo=1, hi=20, flags=re.M),
    _spec("stash_height", "仓库初始行数", "搜刮", "行", "core/models/stash_model.gd",
          "StashModel.INITIAL_HEIGHT",
          r"(^const INITIAL_HEIGHT := )(\d+)(\s*$)",
          "仓库初始高度（6×12 = 72 格）；库房每升一级在初始高度上 +2 行（+12 格）。", lo=1, hi=40, flags=re.M),
    _spec("chest_search_tick", "死亡宝箱搜索节拍", "搜刮", "秒", "scenes/battle.tscn",
          "ChestSearchTimer.wait_time",
          r"(\[node name=\"ChestSearchTimer\"[\s\S]*?wait_time = )(\d+(?:\.\d+)?)",
          "战斗中开启宝箱/容器搜索时，每拍自动推进 1 格搜索（= 1 回合）。", lo=0.05, hi=5.0),
    _spec("raid_default_turn_limit", "关卡默认行动限", "关卡", "回合", "core/data/raid_room.gd",
          "RaidRoom.turn_limit",
          r"(@export_range\(4, 3000\) var turn_limit := )(\d+)",
          "RaidRoom 未在 .tres 覆写时的默认行动回合上限。", lo=1, hi=3000),
    _spec("raid_default_exit_turns", "关卡默认撤离读条回合", "关卡", "回合", "core/data/raid_room.gd",
          "RaidRoom.exit_turns",
          r"(@export_range\(1, 10\) var exit_turns := )(\d+)",
          "RaidRoom 未在 .tres 覆写时的默认撤离所需回合数。", lo=1, hi=10),
    _spec("ops_start_credits", "驻地工坊：初始信用点", "驻地工坊", "点", "core/models/operations_model.gd",
          "OperationsModel.credits",
          r"(^var credits := )(\d+)(\s*$)",
          "新档开局时据点持有的信用点（用于驻地工坊设施升级）。", lo=0, hi=9999999, flags=re.M),
    _spec("ops_extraction_pay", "驻地工坊：成功撤离发放信用", "驻地工坊", "点", "core/data/operations_catalog.gd",
          "OperationsCatalog.EXTRACTION_PAY",
          r"(^const EXTRACTION_PAY := )(\d+)(\s*$)",
          "每次成功撤离结算时发放的据点信用；委托板任务报酬另计。", lo=0, hi=9999999, flags=re.M),
    _spec("ops_max_level", "驻地工坊：设施等级上限", "驻地工坊", "级", "core/data/operations_catalog.gd",
          "OperationsCatalog.MAX_LEVEL",
          r"(^const MAX_LEVEL := )(\d+)(\s*$)",
          "每个设施可升级到的最高阶数（颜色等级：1 绿阶 / 2 蓝阶 / 3 紫阶 / 4 金阶，与物品品质同一套色板）；每阶效果与满阶累计费用见「驻地工坊设施表」。", lo=1, hi=20, flags=re.M),
    _spec("delay_tank_turns", "延时罐：行动时限加成", "地图", "回合", "core/data/pickup_catalog.gd",
          "PickupCatalog.PICKUPS.delay_tank.turns",
          r"(\"delay_tank\": \{[\s\S]*?\"turns\": )(\d+)",
          "踩到延时罐即拾取：行动时限（turn_limit）+ 该值；每张图按 RaidRoom.turn_pickups 从空地随机散布（每局位置随机）。", lo=0, hi=99),
    _spec("raid_default_turn_pickups", "关卡默认延时罐数量", "关卡", "件", "core/data/raid_room.gd",
          "RaidRoom.turn_pickups",
          r"(@export_range\(0, 12\) var turn_pickups := )(\d+)",
          "RaidRoom 未在 .tres 覆写时的默认随机散布延时罐数量（0 = 不摆；上限 12）。候选格 = 空地（非墙 / 非特殊地形 / 非污染与传送门色块 / 非出生撤离 / 不压点位与副本入口）。", lo=0, hi=12),
    _spec("sub_entry_turn_cost", "副本：进门耗主图回合", "关卡", "回合", "core/commands/enter_sub_room_command.gd",
          "EnterSubRoomCommand.ENTRY_TURN_COST",
          r"(^const ENTRY_TURN_COST := )(\d+)(\s*$)",
          "站在主图副本入口按 E 进入独立限时副本时扣的主图回合数（不推进主图敌方阶段）；主图时钟随后冻结，副本用自己的时限从 0 计时。", lo=0, hi=10, flags=re.M),
    _spec("sub_exit_turn_cost", "副本：离开耗副本回合", "关卡", "回合", "core/commands/exit_sub_room_command.gd",
          "ExitSubRoomCommand._on_execute",
          r"(model\.set_turn\(model\.turn \+ )(\d+)(\))",
          "站在副本返回信标按 E 离开时扣的副本回合数（按下 E 即成功离开，不触发副本敌方阶段、不因副本耗尽失败）；回主图不再扣主图回合。", lo=0, hi=10),
]
GLOBAL_SPEC_BY_KEY = {s["key"]: s for s in GLOBAL_SPECS}

TIER_ORDER = ["white", "green", "blue", "purple", "gold", "red"]
TIER_CN = {"white": "白", "green": "绿", "blue": "蓝", "purple": "紫", "gold": "金", "red": "红"}
TIER_KEY = {v: k for k, v in TIER_CN.items()}
ITEM_TIER_COMMENTS = [
    ("white", "白：废料"),
    ("green", "绿：基础材料"),
    ("blue", "蓝：进阶材料 / 消耗品"),
    ("purple", "紫：武器盘 / 关键组件"),
    ("gold", "金：稀有组件 / 背包"),
    ("red", "红：任务 / 剧情级大件"),
]
CONTAINER_ORDER = ["white", "green", "blue", "purple", "gold", "corpse"]
COLOR_ORDER = ["blue", "orange", "purple"]
WEAPON_PATTERNS = ["fan", "front", "line3"]
WEAPON_PATTERN_CN = {"fan": "扇形扫击", "front": "正面重击", "line3": "直线穿透"}
ENEMY_PATTERNS = ["cross", "line3", "pulse"]
DEVICE_ORDER = ["teeth", "vent", "arc"]
# 机关作用范围是代码里的固定形状（不在 RULES 数值表里），这里只用于展示说明。
DEVICE_SHAPE = {
    "teeth": "仅中心 1 格（踩中自身）",
    "vent": "十字：中心 + 上下左右各 1 格（共 5 格，遇墙/宝箱截断）",
    "arc": "水平：中心 + 左右各 2 格（共 5 格，遇墙/宝箱截断）",
}
DEVICE_DESC = {
    "teeth": "踩中即按周期结算伤害；预报剩余 1 回合时中心格亮起。",
    "vent": "按周期对十字 5 格（含中心格）喷汽；墙体/宝箱挡住范围。",
    "arc": "按周期沿水平方向放电（含中心格，左右各 2 格）；墙体/宝箱挡住范围。",
}
# ---- 特勤处（operations_catalog.gd / operations_model.gd）----
TASK_ORDER = ["signal", "supply_line", "survey", "routes", "salvage", "valuable", "archive", "weather_watch"]
TASK_KINDS = ["主线", "支线", "委托"]
TASK_METRICS = ["extract", "items", "search", "value", "deliver", "weather"]
TASK_METRIC_CN = {
    "extract": "成功撤离次数",
    "items": "撤离带回的新物资件数",
    "search": "撤离时搜完的容器数",
    "value": "撤离带回的新物资总价值",
    "deliver": "对话中交付指定任务物品的份数",
    "weather": "符合指定天气的成功撤离次数",
}
FACILITY_ORDER = ["storage", "training", "power", "vault"]
# ---- v0.8 / v0.9 / v1.0 新数据表 ----
BIOME_ORDER = ["mine", "furnace", "wetland", "outpost"]
BIOME_CN = {"mine": "矿区", "furnace": "熔炉", "wetland": "湿地", "outpost": "据点"}
NEUTRAL_ORDER = ["scavenger"]
PICKUP_ORDER = ["delay_tank"]
TERRAIN_ORDER = ["water", "swamp", "lava", "ice", "steam", "fire"]
FACILITY_RANK_SCHEME = "绿阶 → 蓝阶 → 紫阶 → 金阶（颜色等级，与物品品质同一套色板）"
# 设施每级效果只用于派生显示列（「每级效果」「满级累计费用」），不回写代码；
# 数值与 core/data/operations_catalog.gd 的 effect() / core/commands/operations_command.gd 保持一致：
#   storage  ≡ 仓库高度 = stash_height + (等级-1)*2 → 容量 = 宽 × 高 = 72 + (等级-1)*12 格（每级 +宽×2）
#   training ≡ 出击生命 + (等级-1)*10 ；power ≡ 初始能量 + (等级-1)*1
FACILITY_EFFECT_RULES = {
    "storage": "仓库容量 %s 格（每级 +%d 格）",
    "training": "出击生命 %s（每级 +10）",
    "power": "初始能量 %s（每级 +1）",
    "vault": "保险箱规格 1×2 → 2×2 → 2×3 → 3×3（绿阶→蓝阶→紫阶→金阶）",
}
GEAR_SLOTS = ["primary", "armor", "core", "pack"]
GEAR_SLOT_CN = {"primary": "主武器", "armor": "护具", "core": "核心", "pack": "背包"}
GEAR_SLOT_KEY = {v: k for k, v in GEAR_SLOT_CN.items()}
CORE_DESC = {
    "resonance": ("resonance_bonus", "主武器色攻击额外造成 {v} 伤害"),
    "flow": ("flow_energy_bonus", "每次四消额外回复 {v} 点能量"),
    "reverse": ("reverse_heal", "成功闪避或弹反时恢复 {v} 生命"),
}
LEVEL_FILES = {
    "relay": "core/data/relay.tres",
    "basin": "core/data/basin.tres",
    "tidal": "core/data/tidal.tres",
    "sunk_hold": "core/data/sunk_hold.tres",
}
LEVEL_ORDER = ["relay", "basin", "tidal", "sunk_hold"]
TRES_DEFAULT_TITLE = "北岭中继站"
DATA_BLOCKS = {
    "ITEMS": "core/data/loot_catalog.gd",
    "CONTAINERS": "core/data/loot_catalog.gd",
    "WEAPONS": "core/data/battle_catalog.gd",
    "ENEMIES": "core/data/battle_catalog.gd",
    "KIT": "core/data/field_kit.gd",
    "CONSUMABLES": "core/commands/use_consumable_command.gd",
    "DEVICES": "core/data/turn_devices.gd",
    "TASKS": "core/data/operations_catalog.gd",
    "FACILITIES": "core/data/operations_catalog.gd",
    "BIOMES": "core/data/biome_catalog.gd",
    "NEUTRALS": "core/data/neutral_catalog.gd",
    "PICKUPS": "core/data/pickup_catalog.gd",
    "TERRAINS": "core/data/terrain_catalog.gd",
}


# --------------------------------------------------------------------------
# 解析项目 → snapshot
# --------------------------------------------------------------------------

def parse_project() -> dict:
    texts = {}
    for rel in sorted(set(list(DATA_BLOCKS.values()) + [s["file"] for s in GLOBAL_SPECS] + list(LEVEL_FILES.values()))):
        texts[rel], _ = _read_raw(rel)

    snap = {"global": {}, "weapons": {}, "enemies": {}, "gear": {}, "items": {}, "containers": {},
            "consumables": {}, "devices": {}, "levels": {}, "tasks": {}, "facilities": {},
            "biomes": {}, "neutrals": {}, "pickups": {}, "terrains": {}}

    # 全局参数：从当前源码里按正则读出来（保证与代码一致）
    global_raw = {}
    for spec in GLOBAL_SPECS:
        text = texts[spec["file"]]
        ms = list(re.finditer(spec["pattern"], text, spec["flags"]))
        if len(ms) != 1:
            raise SyncError("全局参数 %s 的回写规则在 %s 中匹配到 %d 次（应为 1 次），请检查代码或更新 GLOBAL_SPECS"
                            % (spec["key"], spec["file"], len(ms)))
        m = ms[0]
        tok = m.group(2)
        global_raw[spec["key"]] = float(tok) if ("." in tok and spec["lo"] is not None and isinstance(spec["lo"], float)) or "." in tok else int(tok)

    # ITEMS / CONTAINERS / WEAPONS / ENEMIES
    items = _parse_const(_get_block(texts[DATA_BLOCKS["ITEMS"]], "ITEMS"), "ITEMS")
    containers = _parse_const(_get_block(texts[DATA_BLOCKS["CONTAINERS"]], "CONTAINERS"), "CONTAINERS")
    weapons = _parse_const(_get_block(texts[DATA_BLOCKS["WEAPONS"]], "WEAPONS"), "WEAPONS")
    enemies = _parse_const(_get_block(texts[DATA_BLOCKS["ENEMIES"]], "ENEMIES"), "ENEMIES")
    kit = _get_block(texts[DATA_BLOCKS["KIT"]], "KIT")
    gear_list = _parse_const(kit, "GEAR")
    hp_list = _parse_const(kit, "HP")
    energy_list = _parse_const(kit, "ENERGY")
    effects = _parse_const(_get_block(texts[DATA_BLOCKS["CONSUMABLES"]], "CONSUMABLES"), "EFFECTS")
    devices = _parse_const(_get_block(texts[DATA_BLOCKS["DEVICES"]], "DEVICES"), "RULES")
    task_list = _parse_const(_get_block(texts[DATA_BLOCKS["TASKS"]], "TASKS"), "TASKS")
    facility_list = _parse_const(_get_block(texts[DATA_BLOCKS["FACILITIES"]], "FACILITIES"), "FACILITIES")
    biomes = _parse_const(_get_block(texts[DATA_BLOCKS["BIOMES"]], "BIOMES"), "BIOMES")
    neutrals = _parse_const(_get_block(texts[DATA_BLOCKS["NEUTRALS"]], "NEUTRALS"), "NEUTRALS")
    pickups = _parse_const(_get_block(texts[DATA_BLOCKS["PICKUPS"]], "PICKUPS"), "PICKUPS")
    terrains = _parse_const(_get_block(texts[DATA_BLOCKS["TERRAINS"]], "TERRAINS"), "TERRAINS")

    # 统一数字类型：整数值的 float 归一为 int
    def norm(v):
        if isinstance(v, bool):
            return v
        if isinstance(v, float) and v.is_integer():
            return int(v)
        if isinstance(v, dict):
            return {k: norm(x) for k, x in v.items()}
        if isinstance(v, list):
            return [norm(x) for x in v]
        return v

    weapons = norm(weapons)
    enemies = norm(enemies)
    items = norm(items)
    containers = norm(containers)
    effects = norm(effects)
    devices = norm(devices)

    gear = {"slots": ["主武器", "护具", "核心", "背包"], "primary": [], "armor": [], "core": [], "pack": [],
            "hp": [int(x) for x in hp_list], "energy": [int(x) for x in energy_list]}
    for slot, idx in (("primary", 0), ("armor", 1), ("core", 2), ("pack", 3)):
        for entry in gear_list[idx]:
            gear[slot].append({"name": entry["name"], "id": entry["id"], "desc": str(entry.get("desc", ""))})

    snap["global"] = global_raw
    snap["weapons"] = weapons
    snap["enemies"] = enemies
    snap["gear"] = gear
    snap["items"] = items
    snap["containers"] = containers
    snap["consumables"] = effects
    snap["devices"] = devices
    device_kinds = set(devices.keys()) | set(DEVICE_ORDER)
    snap["levels"] = {key: parse_level(texts[rel], rel, device_kinds) for key, rel in LEVEL_FILES.items()}
    snap["tasks"] = _entries_by_id(task_list, "TASKS", TASK_ORDER, norm)
    snap["facilities"] = _entries_by_id(facility_list, "FACILITIES", FACILITY_ORDER, norm)
    snap["biomes"] = norm(biomes)
    snap["neutrals"] = norm(neutrals)
    snap["pickups"] = norm(pickups)
    snap["terrains"] = norm(terrains)
    return snap


def _entries_by_id(entries, const: str, order, norm) -> dict:
    """把 [{id: ...}, ...] 列表按 id 转成有序 dict（order 里的排前面，新加的追加在后面）。"""
    out = {}
    for entry in entries:
        if not isinstance(entry, dict) or "id" not in entry:
            raise SyncError("const %s 的每一项都必须是带 id 的字典" % const)
        key = str(entry["id"])
        if key in out:
            raise SyncError("const %s 里 id 重复：%s" % (const, key))
        item = norm(entry)
        item.pop("id", None)
        out[key] = item
    ordered = [k for k in order if k in out] + [k for k in out if k not in order]
    return {k: out[k] for k in ordered}


def parse_level(text: str, rel: str, device_kinds=()) -> dict:
    def num_field(key, default):
        m = re.search(r"^%s = (\d+)\s*$" % key, text, re.M)
        return int(m.group(1)) if m else default

    tm = re.search(r'^title = "(.*)"\s*$', text, re.M)
    title = tm.group(1) if tm else TRES_DEFAULT_TITLE
    cm = re.search(r'^cache_tier = "(\w+)"\s*$', text, re.M)
    cache_tier = cm.group(1) if cm else "white"

    terrain = ""
    tm2 = re.search(r'terrain = "((?:[^"\\]|\\.)*)"', text, re.S)
    if tm2:
        terrain = tm2.group(1)
    rows = [r for r in terrain.split("\n")]
    width = len(rows[0]) if rows else 0
    height = len(rows) if rows else 0

    points = {}
    pm = re.search(r"points = \{([\s\S]*?)\n\}", text)
    if pm:
        for m in re.finditer(r"Vector2i\((-?\d+), (-?\d+)\):\s*\"(\w+)\"", pm.group(1)):
            points[(int(m.group(1)), int(m.group(2)))] = m.group(3)

    def coord(key, default=(-1, -1)):
        m = re.search(r"^%s = Vector2i\((-?\d+), (-?\d+)\)\s*$" % key, text, re.M)
        return (int(m.group(1)), int(m.group(2))) if m else default

    features = {}
    cache_cell = coord("cache_cell")
    if cache_cell != (-1, -1):
        features[cache_cell] = cache_tier
    for key, default in (("melee", (9, 2)), ("crossbow", (10, 5))):
        c = coord(key, default)
        if c != (-1, -1) and key in text:
            features[c] = key
    features.update(points)

    enemy_kinds = [v for v in features.values() if v in ("melee", "crossbow", "warden")]
    chest_kinds = [v for v in features.values() if v in TIER_ORDER]
    pad_kinds = [v for v in features.values() if v in ("med", "power", "spike")]
    kinds = set(device_kinds) | set(DEVICE_ORDER)
    device_kinds_list = [v for v in features.values() if v in kinds]

    # v1.0：延时罐数量 / 副本入口 / 群落绑定 / 特殊地形统计（后三者为派生只读展示）
    turn_pickups = num_field("turn_pickups", 3)
    portals_text = "—"
    pm2 = re.search(r"sub_portals = \{([\s\S]*?)\n\}", text)
    if pm2:
        parts = []
        for m in re.finditer(r'Vector2i\((-?\d+), (-?\d+)\):\s*"([^"]+)"', pm2.group(1)):
            px, py, target = int(m.group(1)), int(m.group(2)), m.group(3)
            ttitle = Path(target).stem
            try:
                if target.startswith("res://"):
                    ttext, _ = _read_raw(target[len("res://"):])
                    tm3 = re.search(r'^title = "(.*)"\s*$', ttext, re.M)
                    if tm3:
                        ttitle = tm3.group(1)
            except Exception:
                pass
            parts.append("(%d,%d)→%s" % (px, py, ttitle))
        if parts:
            portals_text = " / ".join(parts)
    regions_map = {}
    rm = re.search(r"regions = \{([\s\S]*?)\n\}", text)
    if rm:
        for m in re.finditer(r'Vector2i\((-?\d+), (-?\d+)\):\s*"([^"]+)"', rm.group(1)):
            regions_map[(int(m.group(1)), int(m.group(2)))] = m.group(3)
    biomes_map = {}
    bm = re.search(r"region_biomes = \{([\s\S]*?)\n\}", text)
    if bm:
        for m in re.finditer(r'Vector2i\((-?\d+), (-?\d+)\):\s*"(\w+)"', bm.group(1)):
            biomes_map[(int(m.group(1)), int(m.group(2)))] = m.group(3)
    biomes_text = "—"
    if biomes_map:
        by_b = {}
        for center in sorted(biomes_map, key=lambda c: list(biomes_map).index(c)):
            bid = biomes_map[center]
            by_b.setdefault(bid, []).append(regions_map.get(center, "(%d,%d)" % center))
        biomes_text = "；".join("%s: %s" % (BIOME_CN.get(b, b), "、".join(names)) for b, names in by_b.items())
    terrain_parts = []
    for tk, tcn in (("water", "水"), ("swamp", "沼"), ("lava", "岩")):
        cnt = terrain.count({"water": "~", "swamp": "%", "lava": "L"}[tk])
        if cnt:
            terrain_parts.append("%s%d" % (tcn, cnt))
    terrain_summary = " / ".join(terrain_parts) if terrain_parts else "—"

    return {
        "key": Path(rel).stem,
        "file": rel,
        "title": title,
        "turn_limit": num_field("turn_limit", 0),
        "exit_turns": num_field("exit_turns", 3),
        "cache_tier": cache_tier,
        "turn_pickups": turn_pickups,
        "portals": portals_text,
        "biomes": biomes_text,
        "terrain_summary": terrain_summary,
        "width": width,
        "height": height,
        "enemies": len(enemy_kinds),
        "enemy_detail": " ".join("%s×%d" % (k, enemy_kinds.count(k)) for k in ("melee", "crossbow", "warden") if enemy_kinds.count(k)),
        "chests": len(chest_kinds),
        "pads": len(pad_kinds),
        "devices": len(device_kinds_list),
        "device_detail": " ".join("%s×%d" % (k, device_kinds_list.count(k)) for k in list(DEVICE_ORDER) + [x for x in kinds if x not in DEVICE_ORDER] if device_kinds_list.count(k)),
        "enemy_counts": {k: enemy_kinds.count(k) for k in ("melee", "crossbow", "warden") if enemy_kinds.count(k)},
        "device_counts": {k: device_kinds_list.count(k) for k in kinds if device_kinds_list.count(k)},
    }


# --------------------------------------------------------------------------
# 派生评估指标
# --------------------------------------------------------------------------

def weapon_dpt(cost, damage, m: float = 4.0) -> float:
    return round(damage * m / (cost + m), 1) if (cost + m) else 0.0


def item_per_cell(item) -> float:
    area = max(1, int(item["w"]) * int(item["h"]))
    return round(item["value"] / area, 1)


def container_expected(container, items) -> float:
    total_w = sum(float(d["weight"]) for d in container["drops"])
    if total_w <= 0:
        return 0.0
    avg_per_drop = 0.0
    for d in container["drops"]:
        pool = [it for it in items.values() if it["tier"] == d["tier"]]
        avg_val = sum(it["value"] for it in pool) / len(pool) if pool else 0.0
        avg_per_drop += (float(d["weight"]) / total_w) * avg_val
    avg_count = (int(container["count"][0]) + int(container["count"][1])) / 2.0
    return round(avg_count * avg_per_drop, 1)


def drops_to_text(drops) -> str:
    return " / ".join("%s:%s" % (d["tier"], _gd_num(d["weight"])) for d in drops)


def text_to_drops(text: str):
    out = []
    for part in re.split(r"[/,，、;\s]+", str(text or "")):
        if not part.strip():
            continue
        m = re.match(r"^([A-Za-z_]+)[:=](-?\d+(?:\.\d+)?)$", part.strip())
        if not m:
            raise SyncError("掉落权重格式应为 tier:weight，用 / 或逗号分隔；无法解析 %r" % part)
        tier = m.group(1)
        w = float(m.group(2))
        w = int(w) if w.is_integer() else w
        out.append({"tier": tier, "weight": w})
    return out


def bias_to_text(bias) -> str:
    return " / ".join("%s:%s" % (k, _gd_num(v)) for k, v in (bias or {}).items())


def text_to_bias(text) -> dict:
    out = {}
    for part in re.split(r"[/,，、;\s]+", str(text or "")):
        if not part.strip():
            continue
        m = re.match(r"^([A-Za-z_]+)[:=](-?\d+)$", part.strip())
        if not m:
            raise SyncError("容器倾向格式应为 tier:数量，用 / 或逗号分隔；无法解析 %r" % part)
        out[m.group(1)] = int(m.group(2))
    return out


def kinds_to_text(arr) -> str:
    return " / ".join(str(x) for x in (arr or [])) or "—"


def text_to_kinds(text) -> list:
    return [x for x in re.split(r"[/,，、;\s]+", str(text or "")) if x]


def terrain_effect_text(k: str, snap: dict) -> str:
    g = snap["global"]
    if k == "water":
        return "不可通行（v1.3 起删除涉水加价）：登记为墙 → 挡路 / 挡射线与红区 / 挡四消连线 / 引力滑落跳过；撞上只原地转向。冻成冰面后可走 %s 拍、蒸汽 %s 拍、着火 %s 拍（每拍 %s 伤）" % (
            _gd_num(g.get("ice_turns", 4)), _gd_num(g.get("steam_turns", 3)),
            _gd_num(g.get("fire_turns", 2)), _gd_num(g.get("fire_damage", 15)))
    if k == "swamp":
        return "踩进该格立刻挂「滞重」%s 回合（add_status(\"drag\")，与污染色块同一状态/上限 status_max_turns）" % _gd_num(g.get("penalty_status_turns", 2))
    if k == "lava":
        return "不可通行：登记为题名墙（is_wall）→ 挡路 / 挡射线与红区 / 挡四消连线 / 引力滑落跳过；撞上只原地转向"
    if k == "ice":
        return "水域冻成的冰面：可走 %s 拍（玩家与敌人都能踩），到期融回水域（天气可修正拍数）" % _gd_num(g.get("ice_turns", 4))
    if k == "steam":
        return "水烧成的蒸汽：%s 拍不可通行，到期凝回水，冷凝罐可立刻凝回（天气可修正拍数）" % _gd_num(g.get("steam_turns", 3))
    if k == "fire":
        return "着火地形：%s 拍不可通行，每拍灼烧 %s 伤，到期熄灭成空格（天气可修正拍数）" % (
            _gd_num(g.get("fire_turns", 2)), _gd_num(g.get("fire_damage", 15)))
    return "—"


# --------------------------------------------------------------------------
# snapshot → 文件内容
# --------------------------------------------------------------------------

def render_items(items: dict) -> str:
    lines = ["const ITEMS := {"]
    seen = set()
    for tier, comment in ITEM_TIER_COMMENTS:
        keys = [k for k, v in items.items() if v["tier"] == tier]
        if not keys:
            continue
        lines.append("\t# " + comment)
        for k in keys:
            v = items[k]
            lines.append('\t%s: {"name": %s, "tier": %s, "w": %s, "h": %s, "tag": %s, "value": %s},' % (
                _gd_str(k), _gd_str(v["name"]), _gd_str(v["tier"]), _gd_num(v["w"]), _gd_num(v["h"]),
                _gd_str(v["tag"]), _gd_num(v["value"])))
            seen.add(k)
    for k, v in items.items():
        if k in seen:
            continue
        lines.append('\t%s: {"name": %s, "tier": %s, "w": %s, "h": %s, "tag": %s, "value": %s},' % (
            _gd_str(k), _gd_str(v["name"]), _gd_str(v["tier"]), _gd_num(v["w"]), _gd_num(v["h"]),
            _gd_str(v["tag"]), _gd_num(v["value"])))
    lines.append("}")
    return "\n".join(lines)


def render_containers(containers: dict) -> str:
    lines = ["const CONTAINERS := {"]

    def one(k, v):
        drops = ", ".join('{"tier": %s, "weight": %s}' % (_gd_str(d["tier"]), _gd_num(d["weight"])) for d in v["drops"])
        gear = ', "gear_chance": %s' % _gd_num(v["gear_chance"]) if v.get("gear_chance") is not None else ""
        return '\t%s: {"name": %s, "turns": %s, "count": [%s, %s], "drops": [%s]%s},' % (
            _gd_str(k), _gd_str(v["name"]), _gd_num(v["turns"]),
            _gd_num(v["count"][0]), _gd_num(v["count"][1]), drops, gear)

    for k in CONTAINER_ORDER:
        if k not in containers:
            continue
        if k == "corpse":
            lines.append("\t# 死亡宝箱：敌人倒下后留在原地、可以在战斗中搜索的容器（不进主场景的 5 个常驻容器档位）")
        lines.append(one(k, containers[k]))
    for k, v in containers.items():
        if k not in CONTAINER_ORDER:
            lines.append(one(k, v))
    lines.append("}")
    return "\n".join(lines)


def render_weapons(weapons: dict) -> str:
    lines = ["const WEAPONS := {"]
    ordered = [k for k in COLOR_ORDER if k in weapons] + [k for k in weapons if k not in COLOR_ORDER]
    for k in ordered:
        v = weapons[k]
        lines.append('\t%s: {"name": %s, "cost": %s, "damage": %s, "pattern": %s},' % (
            _gd_str(k), _gd_str(v["name"]), _gd_num(v["cost"]), _gd_num(v["damage"]), _gd_str(v["pattern"])))
    lines.append("}")
    return "\n".join(lines)


def render_enemies(enemies: dict) -> str:
    lines = ["const ENEMIES := {"]
    for k, v in enemies.items():
        color = v.get("color")
        if not isinstance(color, Raw):
            color = Raw('Color(1.0, 0.42, 0.42)')
        parts = ['"name": %s' % _gd_str(v["name"]), '"hp": %s' % _gd_num(v["hp"]),
                 '"damage": %s' % _gd_num(v["damage"]), '"pattern": %s' % _gd_str(v["pattern"]),
                 '"period": %s' % _gd_num(v["period"]), '"aggro_range": %s' % _gd_num(v["aggro_range"])]
        if v.get("important"):
            parts.append('"important": true')
        parts.append('"color": %s' % str(color))
        parts.append('"chest_tier": %s' % _gd_str(v["chest_tier"]))
        lines.append('\t%s: {%s},' % (_gd_str(k), ", ".join(parts)))
    lines.append("}")
    return "\n".join(lines)


def gear_desc(snap: dict, slot: str, entry: dict) -> str:
    g = snap["global"]
    if slot == "primary":
        w = snap["weapons"].get(entry["id"], {})
        morph = WEAPON_PATTERN_CN.get(str(w.get("pattern", "")), str(w.get("pattern", "")))
        return "%s · %s 伤 / %s 能" % (morph, _gd_num(w.get("damage", 0)), _gd_num(w.get("cost", 0)))
    if slot == "armor":
        idx = next((i for i, a in enumerate(snap["gear"]["armor"]) if a["id"] == entry["id"]), 0)
        hp = snap["gear"]["hp"][idx] if idx < len(snap["gear"]["hp"]) else 0
        en = snap["gear"]["energy"][idx] if idx < len(snap["gear"]["energy"]) else 0
        desc = "生命 %s · 初始能量 %s" % (_gd_num(hp), _gd_num(en))
        if entry["id"] == "dash":
            desc += " · 借步 +%s 秒" % _gd_num(g.get("dash_window_bonus", 0.25))
        return desc
    if slot == "core":
        if entry["id"] in CORE_DESC:
            gkey, tpl = CORE_DESC[entry["id"]]
            return tpl.format(v=_gd_num(g.get(gkey, 0)))
        return ""
    if slot == "pack":
        return str(entry.get("desc", ""))
    return ""


def render_kit(snap: dict) -> str:
    gear = snap["gear"]
    lines = ["const GEAR := ["]
    for idx, slot in enumerate(GEAR_SLOTS):
        entries = gear[slot]
        lines.append("\t[" if idx == 0 else "\t], [")
        for e in entries:
            lines.append('\t\t{"name": %s, "id": %s, "desc": %s},' % (
                _gd_str(e["name"]), _gd_str(e["id"]), _gd_str(gear_desc(snap, slot, e))))
    lines.append("\t]")
    lines.append("]")
    lines.append("const HP := [%s]" % ", ".join(_gd_num(x) for x in gear["hp"]))
    lines.append("const ENERGY := [%s]" % ", ".join(_gd_num(x) for x in gear["energy"]))
    return "\n".join(lines)


def render_consumables(effects: dict) -> str:
    lines = ["const EFFECTS := {"]
    for k, v in effects.items():
        parts = []
        for field in ("heal", "energy", "aoe_damage", "smoke"):
            if field in v and v[field] is not None:
                parts.append('"%s": %s' % (field, _gd_num(v[field])))
        if v.get("element") is not None:
            parts.append('"element": %s' % _gd_str(v["element"]))
        lines.append("\t%s: {%s}," % (_gd_str(k), ", ".join(parts)))
    lines.append("}")
    return "\n".join(lines)


def render_devices(devices: dict) -> str:
    lines = ["const RULES := {"]
    ordered = [k for k in DEVICE_ORDER if k in devices] + [k for k in devices if k not in DEVICE_ORDER]
    for k in ordered:
        v = devices[k]
        lines.append('\t%s: {"name": %s, "period": %s, "damage": %s},' % (
            _gd_str(k), _gd_str(v["name"]), _gd_num(v["period"]), _gd_num(v["damage"])))
    lines.append("}")
    return "\n".join(lines)


def render_tasks(tasks: dict) -> str:
    lines = ["const TASKS := ["]
    ordered = [k for k in TASK_ORDER if k in tasks] + [k for k in tasks if k not in TASK_ORDER]
    for k in ordered:
        v = tasks[k]
        lines.append('\t{"id": %s, "kind": %s, "department": %s, "title": %s,' % (
            _gd_str(k), _gd_str(v["kind"]), _gd_str(v["department"]), _gd_str(v["title"])))
        lines.append('\t\t"brief": %s,' % _gd_str(v["brief"]))
        extra = []
        for f in ("item", "npc", "weather"):
            if v.get(f):
                extra.append('%s: %s' % (_gd_str(f), _gd_str(v[f])))
        if extra:
            lines.append('\t\t"objective": %s, "metric": %s, %s,' % (
                _gd_str(v["objective"]), _gd_str(v["metric"]), extra[0]))
            lines.append('\t\t%s"target": %s, "reward": %s, "requires": %s},' % (
                (", ".join(extra[1:]) + ", ") if len(extra) > 1 else "",
                _gd_num(v["target"]), _gd_num(v["reward"]), _gd_str(str(v.get("requires", "")).strip())))
        else:
            lines.append('\t\t"objective": %s, "metric": %s, "target": %s, "reward": %s, "requires": %s},' % (
                _gd_str(v["objective"]), _gd_str(v["metric"]), _gd_num(v["target"]), _gd_num(v["reward"]),
                _gd_str(str(v.get("requires", "")).strip())))
    lines.append("]")
    return "\n".join(lines)


def render_facilities(facilities: dict) -> str:
    lines = ["const FACILITIES := ["]
    ordered = [k for k in FACILITY_ORDER if k in facilities] + [k for k in facilities if k not in FACILITY_ORDER]
    for k in ordered:
        v = facilities[k]
        lines.append('\t{"id": %s, "title": %s, "code": %s, "icon": %s,' % (
            _gd_str(k), _gd_str(v["title"]), _gd_str(v["code"]), _gd_str(v["icon"])))
        lines.append('\t\t"brief": %s, "cost": %s},' % (_gd_str(v["brief"]), _gd_num(v["cost"])))
    lines.append("]")
    return "\n".join(lines)


def render_biomes(biomes: dict) -> str:
    lines = ["const BIOMES := {"]
    ordered = [k for k in BIOME_ORDER if k in biomes] + [k for k in biomes if k not in BIOME_ORDER]
    for k in ordered:
        v = biomes[k]
        color = v.get("color")
        if not isinstance(color, Raw):
            color = Raw("Color(0.7, 0.7, 0.7)")
        bias = v.get("container_bias") or {}
        bias_txt = ", ".join("%s: %s" % (_gd_str(bk), _gd_num(bv)) for bk, bv in bias.items())
        ek = ", ".join(_gd_str(x) for x in (v.get("enemy_kinds") or []))
        nk = ", ".join(_gd_str(x) for x in (v.get("neutral_kinds") or []))
        lines.append('\t%s: {"name": %s, "desc": %s, "hint": %s, "color": %s, "container_bias": {%s}, "enemy_kinds": [%s], "neutral_kinds": [%s]},' % (
            _gd_str(k), _gd_str(v["name"]), _gd_str(v.get("desc", "")), _gd_str(v.get("hint", "")), str(color), bias_txt, ek, nk))
    lines.append("}")
    return "\n".join(lines)


def render_neutrals(neutrals: dict) -> str:
    lines = ["const NEUTRALS := {"]
    ordered = [k for k in NEUTRAL_ORDER if k in neutrals] + [k for k in neutrals if k not in NEUTRAL_ORDER]
    for k in ordered:
        v = neutrals[k]
        color = v.get("color")
        if not isinstance(color, Raw):
            color = Raw("Color(0.85, 0.78, 0.55)")
        trade = v.get("trade") or {}
        parts = [
            '"name": %s' % _gd_str(v["name"]),
            '"glyph": %s' % _gd_str(v.get("glyph", "中")),
            '"desc": %s' % _gd_str(v.get("desc", "")),
            '"hp": %s' % _gd_num(v["hp"]),
            '"damage": %s' % _gd_num(v["damage"]),
            '"pattern": %s' % _gd_str(v["pattern"]),
            '"period": %s' % _gd_num(v["period"]),
            '"aggro_range": %s' % _gd_num(v["aggro_range"]),
            '"temper": %s' % _gd_str(v.get("temper", "by_stander")),
            '"pack_radius": %s' % _gd_num(v["pack_radius"]),
            '"provoked_turns": %s' % _gd_num(v["provoked_turns"]),
            '"flee_hp_ratio": %s' % _gd_num(v["flee_hp_ratio"]),
            '"trade": {"tag": %s, "gives": %s, "stock": %s}' % (_gd_str(trade.get("tag", "消耗品")), _gd_str(trade.get("gives", "green")), _gd_num(trade.get("stock", 0))),
            '"chest_tier": %s' % _gd_str(v.get("chest_tier", "corpse")),
            '"color": %s' % str(color),
        ]
        lines.append('\t%s: {%s},' % (_gd_str(k), ", ".join(parts)))
    lines.append("}")
    return "\n".join(lines)


def render_pickups(pickups: dict) -> str:
    lines = ["const PICKUPS := {"]
    ordered = [k for k in PICKUP_ORDER if k in pickups] + [k for k in pickups if k not in PICKUP_ORDER]
    for k in ordered:
        v = pickups[k]
        color = v.get("color")
        if not isinstance(color, Raw):
            color = Raw("Color(0.98, 0.84, 0.40)")
        lines.append('\t%s: {"name": %s, "glyph": %s, "desc": %s, "turns": %s, "color": %s},' % (
            _gd_str(k), _gd_str(v["name"]), _gd_str(v.get("glyph", "时")), _gd_str(v.get("desc", "")),
            _gd_num(v["turns"]), str(color)))
    lines.append("}")
    return "\n".join(lines)


def render_terrains(terrains: dict) -> str:
    lines = ["const TERRAINS := {"]
    ordered = [k for k in TERRAIN_ORDER if k in terrains] + [k for k in terrains if k not in TERRAIN_ORDER]
    for k in ordered:
        v = terrains[k]
        color = v.get("color")
        if not isinstance(color, Raw):
            color = Raw("Color(0.6, 0.6, 0.6)")
        extra = []
        if "walk" in v:
            extra.append('"walk": %s' % ("true" if v["walk"] else "false"))
        if v.get("turns") is not None:
            extra.append('"turns": %s' % _gd_num(v["turns"]))
        if v.get("expire") is not None:
            extra.append('"expire": %s' % _gd_str(v["expire"]))
        lines.append('\t%s: {"name": %s, "glyph": %s, "desc": %s, "color": %s, "blocks": %s%s},' % (
            _gd_str(k), _gd_str(v["name"]), _gd_str(v.get("glyph", "")), _gd_str(v.get("desc", "")), str(color),
            "true" if v.get("blocks") else "false", (", " + ", ".join(extra)) if extra else ""))
    lines.append("}")
    return "\n".join(lines)


def facility_effect_text(k: str, snap: dict) -> str:
    """设施每级效果（派生显示）：storage 按 grid_width/grid_height 与每级 +2 行推算，training/power 用固定系数。"""
    g = snap["global"]
    max_level = max(1, int(g.get("ops_max_level", 4)))
    lvs = list(range(1, max_level + 1))
    if k not in FACILITY_EFFECT_RULES:
        return "—"
    if k == "vault":
        return FACILITY_EFFECT_RULES[k]
    if k == "storage":
        w = int(g.get("grid_width", 6))
        base = w * int(g.get("stash_height", 12))
        per = w * 2
        return FACILITY_EFFECT_RULES[k] % (" → ".join(str(base + (lv - 1) * per) for lv in lvs), per)
    step = 10 if k == "training" else 1
    return FACILITY_EFFECT_RULES[k] % " → ".join("+%d" % ((lv - 1) * step) for lv in lvs)


def facility_full_cost(cost, max_level) -> int:
    """从 1 级升到满级的累计费用：Σ cost×当前等级 = cost × (1+2+…+(MAX_LEVEL-1))。"""
    n = max(0, int(max_level) - 1)
    return int(cost) * n * (n + 1) // 2


def device_per_turn(dev) -> float:
    """机关平均每回合伤害 = 单次伤害 / 周期。"""
    period = float(dev["period"])
    return round(float(dev["damage"]) / period, 1) if period > 0 else 0.0


def level_threat(lv: dict, enemies: dict, devices: dict) -> float:
    """关卡每回合威胁（全激活）= Σ 敌人数 × 伤害/周期 + Σ 机关数 × 伤害/周期。"""
    total = 0.0
    for k, cnt in lv.get("enemy_counts", {}).items():
        e = enemies.get(k)
        if e and float(e["period"]) > 0:
            total += cnt * float(e["damage"]) / float(e["period"])
    for k, cnt in lv.get("device_counts", {}).items():
        d = devices.get(k)
        if d and float(d["period"]) > 0:
            total += cnt * float(d["damage"]) / float(d["period"])
    return round(total, 1)


def set_tres_field(text: str, key: str, value_expr: str) -> str:
    pat = re.compile(r"^%s = .*$" % re.escape(key), re.M)
    if pat.search(text):
        return pat.sub(lambda _m: "%s = %s" % (key, value_expr), text, count=1)
    # 没有该字段则插在已有头部字段（script / title / turn_limit / exit_turns / cache_tier）的最后一个之后，
    # 这样 relay 的 title、basin/tidal 的 exit_turns / cache_tier 会补成显式值，顺序也稳定。
    ends = []
    for anchor in ("script", "title", "turn_limit", "exit_turns", "cache_tier"):
        m = re.search(r"^%s = [^\n]*$" % re.escape(anchor), text, re.M)
        if m:
            ends.append(m.end())
    if not ends:
        raise SyncError("无法在 .tres 里定位插入位置（缺少 script 行）")
    idx = max(ends)
    return text[:idx] + "\n%s = %s" % (key, value_expr) + text[idx:]


# --------------------------------------------------------------------------
# 校验
# --------------------------------------------------------------------------

def validate_snap(snap: dict) -> list:
    errors = []

    def err(msg):
        errors.append(msg)

    # 全局
    for spec in GLOBAL_SPECS:
        key = spec["key"]
        v = snap["global"].get(key)
        if v is None:
            err("全局参数 %s 缺失" % key)
            continue
        if isinstance(v, bool) or not isinstance(v, (int, float)):
            err("全局参数 %s 应为数字，得到 %r" % (key, v))
            continue
        if spec["lo"] is not None and v < spec["lo"]:
            err("全局参数 %s = %r 小于下限 %r" % (key, v, spec["lo"]))
        if spec["hi"] is not None and v > spec["hi"]:
            err("全局参数 %s = %r 大于上限 %r" % (key, v, spec["hi"]))

    # 武器
    for k, w in snap["weapons"].items():
        if not str(w.get("name", "")).strip():
            err("武器 %s 缺少名字" % k)
        if int(w["cost"]) < 0 or int(w["damage"]) < 0:
            err("武器 %s 的耗能/伤害不能为负" % k)
        if w["pattern"] not in WEAPON_PATTERNS:
            err("武器 %s 的形态 %r 不在 %s 中" % (k, w["pattern"], WEAPON_PATTERNS))

    # 敌人
    for k, e in snap["enemies"].items():
        if int(e["hp"]) <= 0:
            err("敌人 %s 的生命必须 > 0" % k)
        if int(e["damage"]) < 0:
            err("敌人 %s 的伤害不能为负" % k)
        if int(e["period"]) < 1:
            err("敌人 %s 的攻击周期必须 >= 1" % k)
        if int(e["aggro_range"]) < 0:
            err("敌人 %s 的触发范围不能为负" % k)
        if e["pattern"] not in ENEMY_PATTERNS:
            err("敌人 %s 的攻击形态 %r 不在 %s 中" % (k, e["pattern"], ENEMY_PATTERNS))
        if e["chest_tier"] not in ("corpse",) and e["chest_tier"] not in snap["containers"]:
            err("敌人 %s 的死亡宝箱档位 %r 不在容器表中" % (k, e["chest_tier"]))

    # 整备
    gear = snap["gear"]
    for slot in GEAR_SLOTS:
        if len(gear[slot]) < 3:
            err("整备槽位 %s 少于 3 件装备" % GEAR_SLOT_CN[slot])
    if len(gear["hp"]) != len(gear["armor"]) or len(gear["energy"]) != len(gear["armor"]):
        err("整备 HP/ENERGY 数组长度必须等于护具数量")
    for i, x in enumerate(gear["hp"]):
        if int(x) <= 0:
            err("护具 HP[%d] 必须 > 0" % i)
    for i, x in enumerate(gear["energy"]):
        if int(x) < 0:
            err("护具 ENERGY[%d] 不能为负" % i)
    weapon_ids = set(COLOR_ORDER)
    for p in gear["primary"]:
        if p["id"] not in snap["weapons"] or p["id"] not in weapon_ids:
            err("主武器装备 %s 的 id %r 没有对应武器" % (p["name"], p["id"]))

    # 物品
    for k, it in snap["items"].items():
        if it["tier"] not in TIER_ORDER:
            err("物品 %s 的品质 %r 无效" % (k, it["tier"]))
        if not (1 <= int(it["w"]) <= 6 and 1 <= int(it["h"]) <= 6):
            err("物品 %s 的占格 %sx%s 超出 1..6" % (k, it["w"], it["h"]))
        if int(it["value"]) < 0:
            err("物品 %s 的价值不能为负" % k)
        if not str(it.get("tag", "")).strip():
            err("物品 %s 缺少标签" % k)

    # 容器
    for k, c in snap["containers"].items():
        if int(c["turns"]) < 1:
            err("容器 %s 的搜索回合必须 >= 1" % k)
        lo, hi = int(c["count"][0]), int(c["count"][1])
        if lo < 0 or hi < lo:
            err("容器 %s 的件数区间 [%s, %s] 无效" % (k, lo, hi))
        if not c["drops"]:
            err("容器 %s 没有掉落权重" % k)
        for d in c["drops"]:
            if d["tier"] not in TIER_ORDER:
                err("容器 %s 的掉落品质 %r 无效" % (k, d["tier"]))
            if not any(it["tier"] == d["tier"] for it in snap["items"].values()):
                err("容器 %s 的掉落品质 %r 在物品表里没有物品" % (k, d["tier"]))
            if float(d["weight"]) <= 0:
                err("容器 %s 的掉落权重必须 > 0" % k)

    # 消耗品
    for k, eff in snap["consumables"].items():
        if k not in snap["items"]:
            err("消耗品效果 %s 在物品表中不存在" % k)
        if not eff:
            err("消耗品 %s 没有任何效果字段" % k)
        for field, v in eff.items():
            if field not in ("heal", "energy", "aoe_damage", "smoke", "element"):
                err("消耗品 %s 有未知效果字段 %r" % (k, field))
            elif field == "element":
                if not str(v).strip():
                    err("消耗品 %s 的 element 不能为空" % k)
            elif float(v) <= 0:
                err("消耗品 %s 的 %s 必须 > 0" % (k, field))

    # 机关（回合装置）
    for k, d in snap["devices"].items():
        if not str(d.get("name", "")).strip():
            err("机关 %s 缺少名字" % k)
        if int(d["period"]) < 1:
            err("机关 %s 的触发周期必须 >= 1" % k)
        if int(d["damage"]) < 0:
            err("机关 %s 的单次伤害不能为负" % k)

    # 特勤处任务
    tasks = snap["tasks"]
    for k, t in tasks.items():
        if not str(t.get("title", "")).strip():
            err("任务 %s 缺少标题" % k)
        if t["kind"] not in TASK_KINDS:
            err("任务 %s 的类型 %r 不在 %s 中" % (k, t["kind"], TASK_KINDS))
        if not str(t.get("department", "")).strip():
            err("任务 %s 缺少发布部门" % k)
        if t["metric"] not in TASK_METRICS:
            err("任务 %s 的统计指标 %r 不在 %s 中" % (k, t["metric"], TASK_METRICS))
        if int(t["target"]) < 1:
            err("任务 %s 的目标数量必须 >= 1" % k)
        if int(t["reward"]) < 0:
            err("任务 %s 的奖励信用不能为负" % k)
        req = str(t.get("requires", "")).strip()
        if req == k:
            err("任务 %s 不能把自己设为前置任务" % k)
        elif req and req not in tasks:
            err("任务 %s 的前置任务 %r 不存在" % (k, req))
    for k in tasks:
        seen, cur = set(), k
        while cur:
            if cur in seen:
                err("任务 %s 的前置链存在循环" % k)
                break
            seen.add(cur)
            cur = str(tasks.get(cur, {}).get("requires", "")).strip()
    if "signal" not in tasks:
        err("任务表缺少初始任务 signal（OperationsModel 默认已接取并追踪它）")

    # 特勤处设施
    facilities = snap["facilities"]
    for k, fc in facilities.items():
        if not str(fc.get("title", "")).strip():
            err("设施 %s 缺少名字" % k)
        if not str(fc.get("code", "")).strip():
            err("设施 %s 缺少编号" % k)
        if not str(fc.get("icon", "")).strip():
            err("设施 %s 缺少图标字" % k)
        if int(fc["cost"]) < 1:
            err("设施 %s 的升级基础费用必须 >= 1" % k)
    for k in FACILITY_ORDER:
        if k not in facilities:
            err("设施表缺少 %s（OperationsModel.levels 固定包含 storage/training/power）" % k)

    # 关卡
    for k, lv in snap["levels"].items():
        if int(lv["turn_limit"]) < 1:
            err("关卡 %s 的行动限必须 >= 1" % k)
        if int(lv.get("devices", 0)) < 0:
            err("关卡 %s 的机关数量不能为负" % k)
        if not (1 <= int(lv["exit_turns"]) <= 10):
            err("关卡 %s 的撤离回合应为 1..10" % k)
        if lv["cache_tier"] not in ("white", "green", "blue", "purple", "gold"):
            err("关卡 %s 的缓存箱档位 %r 无效" % (k, lv["cache_tier"]))
        tp = int(lv.get("turn_pickups", 3))
        if not (0 <= tp <= 12):
            err("关卡 %s 的延时罐数量应在 0..12，得到 %s" % (k, tp))

    # 群落（v0.8）
    for k, b in snap["biomes"].items():
        if not str(b.get("name", "")).strip():
            err("群落 %s 缺少名字" % k)
        if not str(b.get("hint", "")).strip():
            err("群落 %s 缺少一句话提示" % k)
        for tier, cnt in (b.get("container_bias") or {}).items():
            if tier not in TIER_ORDER:
                err("群落 %s 的容器倾向品质 %r 无效" % (k, tier))
            if int(cnt) < 0:
                err("群落 %s 的容器倾向数量不能为负" % k)
        for ek in b.get("enemy_kinds") or []:
            if ek not in snap["enemies"]:
                err("群落 %s 的敌人编成 %r 不在敌人表中" % (k, ek))
        for nk in b.get("neutral_kinds") or []:
            if nk not in snap["neutrals"]:
                err("群落 %s 的中立者编成 %r 不在中立者表中" % (k, nk))

    # 中立者（v0.8）
    for k, n in snap["neutrals"].items():
        if not str(n.get("name", "")).strip():
            err("中立者 %s 缺少名字" % k)
        if len(str(n.get("glyph", ""))) != 1:
            err("中立者 %s 的字形必须是 1 个字" % k)
        if int(n["hp"]) <= 0:
            err("中立者 %s 的生命必须 > 0" % k)
        if int(n["damage"]) < 0:
            err("中立者 %s 的伤害不能为负" % k)
        if int(n["period"]) < 1:
            err("中立者 %s 的攻击周期必须 >= 1" % k)
        if int(n.get("aggro_range", 0)) < 0:
            err("中立者 %s 的触发范围不能为负" % k)
        if n["pattern"] not in ENEMY_PATTERNS:
            err("中立者 %s 的攻击形态 %r 不在 %s 中" % (k, n["pattern"], ENEMY_PATTERNS))
        if n.get("temper", "by_stander") not in ("by_stander", "territorial", "rival"):
            err("中立者 %s 的态度 %r 无效（by_stander / territorial / rival）" % (k, n.get("temper")))
        if int(n.get("pack_radius", 0)) < 0:
            err("中立者 %s 的群体仇恨半径不能为负" % k)
        if int(n.get("provoked_turns", 0)) < 0:
            err("中立者 %s 的冷静所需阶段不能为负" % k)
        fr = float(n.get("flee_hp_ratio", 0.0))
        if not (0.0 <= fr <= 1.0):
            err("中立者 %s 的逃跑血量比例应在 0..1" % k)
        trade = n.get("trade") or {}
        if not str(trade.get("tag", "")).strip():
            err("中立者 %s 的交易收取标签不能为空" % k)
        if trade.get("gives", "") not in TIER_ORDER:
            err("中立者 %s 的交易给出品质 %r 无效" % (k, trade.get("gives")))
        if int(trade.get("stock", 0)) < 0:
            err("中立者 %s 的货量不能为负" % k)
        if n.get("chest_tier", "corpse") not in ("corpse",) and n.get("chest_tier") not in snap["containers"]:
            err("中立者 %s 的死亡宝箱档位 %r 不在容器表中" % (k, n.get("chest_tier")))

    # 回合道具（v0.9）
    for k, pk in snap["pickups"].items():
        if not str(pk.get("name", "")).strip():
            err("回合道具 %s 缺少名字" % k)
        if len(str(pk.get("glyph", ""))) != 1:
            err("回合道具 %s 的字形必须是 1 个字" % k)
        if int(pk.get("turns", 0)) < 0:
            err("回合道具 %s 的回合加成不能为负" % k)

    # 特殊地形（v1.0）
    for k, t in snap["terrains"].items():
        if not str(t.get("name", "")).strip():
            err("特殊地形 %s 缺少名字" % k)
        g_text = str(t.get("glyph", ""))
        if k in ("ice", "steam", "fire"):
            if g_text != "":
                err("动态地形 %s 没有关卡字符，glyph 应为空" % k)
        elif len(g_text) != 1:
            err("特殊地形 %s 的字符必须是 1 个" % k)
        if not str(t.get("desc", "")).strip():
            err("特殊地形 %s 缺少规则说明" % k)
    return errors


# --------------------------------------------------------------------------
# 应用（rows → snapshot → 写文件）
# --------------------------------------------------------------------------

def merge_rows(snap: dict, rows: dict, warnings: list) -> None:
    """把 Notion 行合并进 snapshot（只覆盖可编辑字段，保留本地不可编辑字段）。"""

    def each(table):
        return rows.get(table) or []

    # global
    for r in each("global"):
        key = str(r.get("key", "")).strip()
        if key not in GLOBAL_SPEC_BY_KEY:
            warnings.append("忽略未知全局参数 key=%r" % key)
            continue
        if r.get("value") is not None:
            snap["global"][key] = _to_num(r["value"], "global.%s" % key)

    # weapons
    for r in each("weapons"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        w = snap["weapons"].setdefault(key, {"name": key, "cost": 0, "damage": 0, "pattern": "front"})
        if r.get("name"):
            w["name"] = str(r["name"])
        if r.get("cost") is not None:
            w["cost"] = _to_int(r["cost"], "weapon.%s.cost" % key)
        if r.get("damage") is not None:
            w["damage"] = _to_int(r["damage"], "weapon.%s.damage" % key)
        if r.get("pattern"):
            w["pattern"] = str(r["pattern"])

    # enemies
    for r in each("enemies"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        e = snap["enemies"].setdefault(key, {"name": key, "hp": 1, "damage": 0, "pattern": "cross", "period": 2,
                                             "aggro_range": 1, "color": Raw('Color(1.0, 0.42, 0.42)'), "chest_tier": "corpse"})
        if r.get("name"):
            e["name"] = str(r["name"])
        for f in ("hp", "damage", "period", "aggro_range"):
            if r.get(f) is not None:
                e[f] = _to_int(r[f], "enemy.%s.%s" % (key, f))
        if r.get("pattern"):
            e["pattern"] = str(r["pattern"])
        if r.get("chest_tier"):
            e["chest_tier"] = str(r["chest_tier"])

    # gear
    gear = snap["gear"]
    for r in each("gear"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        slot_key = GEAR_SLOT_KEY.get(str(r.get("slot", "")), None)
        if slot_key is None:
            # 没填槽位就按已有装备查找
            for s in GEAR_SLOTS:
                if any(x["id"] == key for x in gear[s]):
                    slot_key = s
                    break
        if slot_key is None:
            warnings.append("忽略无法归类的装备 key=%r（槽位=%r）" % (key, r.get("slot")))
            continue
        entry = next((x for x in gear[slot_key] if x["id"] == key), None)
        if entry is None:
            if slot_key == "armor":
                warnings.append("忽略未知护具 key=%r（HP/ENERGY 数组按护具顺序对齐，不支持在 Notion 新增护具）" % key)
                continue
            entry = {"name": str(r.get("name") or key), "id": key}
            gear[slot_key].append(entry)
        if r.get("name"):
            entry["name"] = str(r["name"])
        if slot_key == "armor":
            idx = next(i for i, x in enumerate(gear["armor"]) if x["id"] == key)
            if r.get("hp") is not None:
                if idx >= len(gear["hp"]):
                    gear["hp"].extend([0] * (idx + 1 - len(gear["hp"])))
                gear["hp"][idx] = _to_int(r["hp"], "gear.%s.hp" % key)
            if r.get("energy") is not None:
                if idx >= len(gear["energy"]):
                    gear["energy"].extend([0] * (idx + 1 - len(gear["energy"])))
                gear["energy"][idx] = _to_int(r["energy"], "gear.%s.energy" % key)

    # items
    for r in each("items"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        it = snap["items"].setdefault(key, {"name": key, "tier": "white", "w": 1, "h": 1, "tag": "废料", "value": 0})
        if r.get("name"):
            it["name"] = str(r["name"])
        if r.get("tier"):
            tier = str(r["tier"]).strip()
            it["tier"] = TIER_KEY.get(tier, tier)
        for f in ("w", "h", "value"):
            if r.get(f) is not None:
                it[f] = _to_int(r[f], "item.%s.%s" % (key, f))
        if r.get("tag"):
            it["tag"] = str(r["tag"])

    # containers
    for r in each("containers"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        c = snap["containers"].setdefault(key, {"name": key, "turns": 1, "count": [1, 1], "drops": []})
        if r.get("name"):
            c["name"] = str(r["name"])
        if r.get("turns") is not None:
            c["turns"] = _to_int(r["turns"], "container.%s.turns" % key)
        if r.get("count_min") is not None and r.get("count_max") is not None:
            c["count"] = [_to_int(r["count_min"], "container.%s.count_min" % key),
                          _to_int(r["count_max"], "container.%s.count_max" % key)]
        if r.get("drops") is not None:
            c["drops"] = text_to_drops(r["drops"])
        if r.get("gear_chance") is not None:
            c["gear_chance"] = _to_int(r["gear_chance"], "container.%s.gear_chance" % key)
        elif "gear_chance" in c:
            del c["gear_chance"]

    # consumables
    for r in each("consumables"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        eff = {}
        for field in ("heal", "energy", "aoe_damage", "smoke"):
            if r.get(field) is not None:
                eff[field] = _to_int(r[field], "consumable.%s.%s" % (key, field))
        if r.get("element") is not None and str(r["element"]).strip():
            eff["element"] = str(r["element"]).strip()
        if eff or key in snap["consumables"]:
            snap["consumables"][key] = eff

    # 机关（回合装置）
    for r in each("devices"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        d = snap["devices"].setdefault(key, {"name": key, "period": 1, "damage": 0})
        if r.get("name"):
            d["name"] = str(r["name"])
        for f in ("period", "damage"):
            if r.get(f) is not None:
                d[f] = _to_int(r[f], "device.%s.%s" % (key, f))
        # 重新排序：已知装置按 DEVICE_ORDER 排前面
        ordered = [k for k in DEVICE_ORDER if k in snap["devices"]] + [k for k in snap["devices"] if k not in DEVICE_ORDER]
        snap["devices"] = {k: snap["devices"][k] for k in ordered}

    # 特勤处任务
    for r in each("tasks"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        t = snap["tasks"].setdefault(key, {"kind": "支线", "department": "调度所", "title": key, "brief": "",
                                           "objective": "", "metric": "extract", "target": 1, "reward": 0,
                                           "requires": ""})
        for f in ("kind", "department", "title", "brief", "objective", "metric", "item", "npc", "weather"):
            if r.get(f) is not None and str(r.get(f)).strip() != "":
                t[f] = str(r[f])
            elif f in ("item", "npc", "weather") and f in t:
                del t[f]
        for f in ("target", "reward"):
            if r.get(f) is not None:
                t[f] = _to_int(r[f], "task.%s.%s" % (key, f))
        if r.get("requires") is not None:
            req = str(r["requires"]).strip()
            t["requires"] = "" if req in ("—", "-", "无", "none", "None") else req
        # 重新排序：已知任务按 TASK_ORDER 排前面
        ordered = [k for k in TASK_ORDER if k in snap["tasks"]] + [k for k in snap["tasks"] if k not in TASK_ORDER]
        snap["tasks"] = {k: snap["tasks"][k] for k in ordered}

    # 特勤处设施
    for r in each("facilities"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        fc = snap["facilities"].setdefault(key, {"title": key, "code": "", "icon": "", "brief": "", "cost": 1})
        for f in ("title", "code", "icon", "brief"):
            if r.get(f) is not None and str(r.get(f)).strip() != "":
                fc[f] = str(r[f])
        if r.get("cost") is not None:
            fc["cost"] = _to_int(r["cost"], "facility.%s.cost" % key)
        ordered = [k for k in FACILITY_ORDER if k in snap["facilities"]] + [k for k in snap["facilities"] if k not in FACILITY_ORDER]
        snap["facilities"] = {k: snap["facilities"][k] for k in ordered}

    # levels
    for r in each("levels"):
        key = str(r.get("key", "")).strip()
        if key not in snap["levels"]:
            warnings.append("忽略未知关卡 key=%r" % key)
            continue
        lv = snap["levels"][key]
        if r.get("title"):
            lv["title"] = str(r["title"])
        if r.get("turn_limit") is not None:
            lv["turn_limit"] = _to_int(r["turn_limit"], "level.%s.turn_limit" % key)
        if r.get("exit_turns") is not None:
            lv["exit_turns"] = _to_int(r["exit_turns"], "level.%s.exit_turns" % key)
        if r.get("cache_tier"):
            lv["cache_tier"] = str(r["cache_tier"])
        if r.get("turn_pickups") is not None:
            lv["turn_pickups"] = _to_int(r["turn_pickups"], "level.%s.turn_pickups" % key)
    ordered_levels = [k for k in LEVEL_ORDER if k in snap["levels"]] + [k for k in snap["levels"] if k not in LEVEL_ORDER]
    snap["levels"] = {k: snap["levels"][k] for k in ordered_levels}

    # 群落（v0.8）
    for r in each("biomes"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        b = snap["biomes"].setdefault(key, {"name": key, "desc": "", "hint": "",
                                            "color": Raw("Color(0.7, 0.7, 0.7)"), "container_bias": {},
                                            "enemy_kinds": [], "neutral_kinds": []})
        for f in ("name", "hint", "desc"):
            if r.get(f) is not None and str(r.get(f)).strip() != "":
                b[f] = str(r[f])
        if r.get("bias") is not None and str(r.get("bias")).strip() != "":
            b["container_bias"] = text_to_bias(r["bias"])
        if r.get("enemy_kinds") is not None:
            b["enemy_kinds"] = text_to_kinds(r["enemy_kinds"])
        if r.get("neutral_kinds") is not None:
            b["neutral_kinds"] = text_to_kinds(r["neutral_kinds"])
        ordered = [k for k in BIOME_ORDER if k in snap["biomes"]] + [k for k in snap["biomes"] if k not in BIOME_ORDER]
        snap["biomes"] = {k: snap["biomes"][k] for k in ordered}

    # 中立者（v0.8）
    for r in each("neutrals"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        n = snap["neutrals"].setdefault(key, {"name": key, "glyph": "中", "desc": "", "hp": 1, "damage": 0,
                                              "pattern": "cross", "period": 2, "aggro_range": 0,
                                              "temper": "by_stander", "pack_radius": 0, "provoked_turns": 0,
                                              "flee_hp_ratio": 0.0,
                                              "trade": {"tag": "消耗品", "gives": "green", "stock": 0},
                                              "chest_tier": "corpse", "color": Raw("Color(0.85, 0.78, 0.55)")})
        for f in ("name", "desc", "pattern", "temper", "chest_tier"):
            if r.get(f) is not None and str(r.get(f)).strip() != "":
                n[f] = str(r[f])
        for f in ("hp", "damage", "period", "aggro_range", "pack_radius", "provoked_turns"):
            if r.get(f) is not None:
                n[f] = _to_int(r[f], "neutral.%s.%s" % (key, f))
        if r.get("flee_hp_ratio") is not None:
            n["flee_hp_ratio"] = _to_num(r["flee_hp_ratio"], "neutral.%s.flee_hp_ratio" % key)
        trade = n.get("trade") or {"tag": "消耗品", "gives": "green", "stock": 0}
        if r.get("trade_tag") is not None and str(r["trade_tag"]).strip() != "":
            trade["tag"] = str(r["trade_tag"])
        if r.get("trade_gives") is not None and str(r["trade_gives"]).strip() != "":
            trade["gives"] = str(r["trade_gives"])
        if r.get("stock") is not None:
            trade["stock"] = _to_int(r["stock"], "neutral.%s.stock" % key)
        n["trade"] = trade
        ordered = [k for k in NEUTRAL_ORDER if k in snap["neutrals"]] + [k for k in snap["neutrals"] if k not in NEUTRAL_ORDER]
        snap["neutrals"] = {k: snap["neutrals"][k] for k in ordered}

    # 回合道具（v0.9）
    for r in each("pickups"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        pk = snap["pickups"].setdefault(key, {"name": key, "glyph": "时", "desc": "", "turns": 0,
                                              "color": Raw("Color(0.98, 0.84, 0.40)")})
        for f in ("name", "desc"):
            if r.get(f) is not None and str(r.get(f)).strip() != "":
                pk[f] = str(r[f])
        if r.get("turns") is not None:
            pk["turns"] = _to_int(r["turns"], "pickup.%s.turns" % key)
        ordered = [k for k in PICKUP_ORDER if k in snap["pickups"]] + [k for k in snap["pickups"] if k not in PICKUP_ORDER]
        snap["pickups"] = {k: snap["pickups"][k] for k in ordered}

    # 特殊地形（v1.0）
    for r in each("terrains"):
        key = str(r.get("key", "")).strip()
        if not key:
            continue
        t = snap["terrains"].setdefault(key, {"name": key, "glyph": "", "desc": "",
                                              "color": Raw("Color(0.6, 0.6, 0.6)"), "blocks": False,
                                              "walk": True})
        for f in ("name", "desc"):
            if r.get(f) is not None and str(r.get(f)).strip() != "":
                t[f] = str(r[f])
        if r.get("passability") is not None and str(r["passability"]).strip() != "":
            pb = str(r["passability"])
            t["blocks"] = "题名墙" in pb
            t["walk"] = ("可走" in pb) and ("不可走" not in pb)
        if r.get("turns") is not None:
            t["turns"] = _to_int(r["turns"], "terrain.%s.turns" % key)
        if r.get("expire") is not None and str(r["expire"]).strip() != "":
            t["expire"] = str(r["expire"]).strip()
        ordered = [k for k in TERRAIN_ORDER if k in snap["terrains"]] + [k for k in snap["terrains"] if k not in TERRAIN_ORDER]
        snap["terrains"] = {k: snap["terrains"][k] for k in ordered}


def apply_snap(snap: dict, dry_run: bool = False) -> list:
    """把 snapshot 渲染回项目文件。返回改动文件列表 [(rel, changed)]。"""
    errors = validate_snap(snap)
    if errors:
        raise SyncError("校验未通过，未写入任何文件：\n  - " + "\n  - ".join(errors))

    files = {}  # rel -> [text, nl]
    orig = {}

    def load(rel):
        if rel not in files:
            text, nl = _read_raw(rel)
            files[rel] = [text, nl]
            orig[rel] = text
        return files[rel]

    # 数据表区块
    block_bodies = {
        "ITEMS": (DATA_BLOCKS["ITEMS"], render_items(snap["items"])),
        "CONTAINERS": (DATA_BLOCKS["CONTAINERS"], render_containers(snap["containers"])),
        "WEAPONS": (DATA_BLOCKS["WEAPONS"], render_weapons(snap["weapons"])),
        "ENEMIES": (DATA_BLOCKS["ENEMIES"], render_enemies(snap["enemies"])),
        "KIT": (DATA_BLOCKS["KIT"], render_kit(snap)),
        "CONSUMABLES": (DATA_BLOCKS["CONSUMABLES"], render_consumables(snap["consumables"])),
        "DEVICES": (DATA_BLOCKS["DEVICES"], render_devices(snap["devices"])),
        "TASKS": (DATA_BLOCKS["TASKS"], render_tasks(snap["tasks"])),
        "FACILITIES": (DATA_BLOCKS["FACILITIES"], render_facilities(snap["facilities"])),
        "BIOMES": (DATA_BLOCKS["BIOMES"], render_biomes(snap["biomes"])),
        "NEUTRALS": (DATA_BLOCKS["NEUTRALS"], render_neutrals(snap["neutrals"])),
        "PICKUPS": (DATA_BLOCKS["PICKUPS"], render_pickups(snap["pickups"])),
        "TERRAINS": (DATA_BLOCKS["TERRAINS"], render_terrains(snap["terrains"])),
    }
    for block, (rel, body) in block_bodies.items():
        entry = load(rel)
        entry[0] = _replace_block(entry[0], block, body)

    # 全局参数（逐条精确正则）
    for spec in GLOBAL_SPECS:
        rel = spec["file"]
        entry = load(rel)
        v = snap["global"][spec["key"]]
        ms = list(re.finditer(spec["pattern"], entry[0], spec["flags"]))
        if len(ms) != 1:
            raise SyncError("全局参数 %s 的规则在 %s 匹配到 %d 次（应为 1 次）。代码结构可能变了，请更新 GLOBAL_SPECS。"
                            % (spec["key"], rel, len(ms)))
        val_txt = _gd_num(v)

        def repl(m):
            out = m.group(1) + val_txt
            if m.lastindex and m.lastindex >= 3 and m.group(3) is not None:
                out += m.group(3)
            return out

        entry[0] = re.sub(spec["pattern"], repl, entry[0], count=1, flags=spec["flags"])

    # 关卡 tres
    for key, rel in LEVEL_FILES.items():
        lv = snap["levels"][key]
        entry = load(rel)
        text = entry[0]
        text = set_tres_field(text, "title", _gd_str(lv["title"]))
        text = set_tres_field(text, "turn_limit", _gd_num(lv["turn_limit"]))
        text = set_tres_field(text, "exit_turns", _gd_num(lv["exit_turns"]))
        text = set_tres_field(text, "turn_pickups", _gd_num(lv.get("turn_pickups", 3)))
        text = set_tres_field(text, "cache_tier", _gd_str(lv["cache_tier"]))
        entry[0] = text

    results = []
    for rel, (text, nl) in files.items():
        changed = text != orig[rel]
        results.append((rel, changed))
        if changed and not dry_run:
            _write_raw(rel, text, nl)
    return results


# --------------------------------------------------------------------------
# snapshot → Notion 行（rows：同时用于导出、push、AI 中转）
# --------------------------------------------------------------------------

def snapshot_to_rows(snap: dict) -> dict:
    rows = {"global": [], "weapons": [], "enemies": [], "gear": [], "items": [], "containers": [],
            "consumables": [], "devices": [], "levels": [], "tasks": [], "facilities": [],
            "biomes": [], "neutrals": [], "pickups": [], "terrains": []}
    for spec in GLOBAL_SPECS:
        rows["global"].append({
            "key": spec["key"], "name": spec["name"], "value": snap["global"][spec["key"]],
            "unit": spec["unit"], "group": spec["group"],
            "source": "%s · %s" % (spec["file"], spec["symbol"]),
            "desc": spec["desc"], "status": spec["status"],
        })
    for k, w in snap["weapons"].items():
        rows["weapons"].append({"key": k, "name": w["name"], "cost": w["cost"], "damage": w["damage"],
                                "pattern": w["pattern"], "pattern_cn": WEAPON_PATTERN_CN.get(w["pattern"], w["pattern"]),
                                "dpt": weapon_dpt(w["cost"], w["damage"])})
    for k, e in snap["enemies"].items():
        rows["enemies"].append({"key": k, "name": e["name"], "hp": e["hp"], "damage": e["damage"],
                                "pattern": e["pattern"], "period": e["period"], "aggro_range": e["aggro_range"],
                                "chest_tier": e["chest_tier"]})
    for slot in GEAR_SLOTS:
        for i, entry in enumerate(snap["gear"][slot]):
            row = {"key": entry["id"], "name": entry["name"], "slot": GEAR_SLOT_CN[slot],
                   "desc": gear_desc(snap, slot, entry)}
            if slot == "armor":
                row["hp"] = snap["gear"]["hp"][i] if i < len(snap["gear"]["hp"]) else None
                row["energy"] = snap["gear"]["energy"][i] if i < len(snap["gear"]["energy"]) else None
            else:
                row["hp"] = None
                row["energy"] = None
            rows["gear"].append(row)
    for k, it in snap["items"].items():
        rows["items"].append({"key": k, "name": it["name"], "tier": TIER_CN.get(it["tier"], it["tier"]),
                              "w": it["w"], "h": it["h"], "tag": it["tag"], "value": it["value"],
                              "per_cell": item_per_cell(it)})
    for k, c in snap["containers"].items():
        exp = container_expected(c, snap["items"])
        rows["containers"].append({"key": k, "name": c["name"], "turns": c["turns"],
                                   "count_min": c["count"][0], "count_max": c["count"][1],
                                   "drops": drops_to_text(c["drops"]), "gear_chance": c.get("gear_chance"),
                                   "exp_value": exp,
                                   "exp_per_turn": round(exp / c["turns"], 1) if c["turns"] else 0.0})
    for k, eff in snap["consumables"].items():
        rows["consumables"].append({"key": k, "name": snap["items"].get(k, {}).get("name", k),
                                    "heal": eff.get("heal"), "energy": eff.get("energy"),
                                    "aoe_damage": eff.get("aoe_damage"), "smoke": eff.get("smoke"),
                                    "element": eff.get("element")})
    device_keys = [k for k in DEVICE_ORDER if k in snap["devices"]] + [k for k in snap["devices"] if k not in DEVICE_ORDER]
    for k in device_keys:
        d = snap["devices"][k]
        rows["devices"].append({"key": k, "name": d["name"], "period": d["period"], "damage": d["damage"],
                                "shape": DEVICE_SHAPE.get(k, "—"),
                                "desc": DEVICE_DESC.get(k, "—"),
                                "per_turn": device_per_turn(d)})
    level_keys = [k for k in LEVEL_ORDER if k in snap["levels"]] + [k for k in snap["levels"] if k not in LEVEL_ORDER]
    for k in level_keys:
        lv = snap["levels"][k]
        rows["levels"].append({"key": k, "title": lv["title"], "file": lv["file"], "turn_limit": lv["turn_limit"],
                               "exit_turns": lv["exit_turns"], "cache_tier": lv["cache_tier"],
                               "turn_pickups": lv.get("turn_pickups", 3),
                               "portals": lv.get("portals", "—"), "biomes": lv.get("biomes", "—"),
                               "terrain_summary": lv.get("terrain_summary", "—"),
                               "width": lv["width"], "height": lv["height"], "enemies": lv["enemies"],
                               "enemy_detail": lv.get("enemy_detail", ""),
                               "chests": lv["chests"], "pads": lv["pads"],
                               "devices": lv.get("devices", 0), "device_detail": lv.get("device_detail", ""),
                               "threat_per_turn": level_threat(lv, snap["enemies"], snap["devices"])})
    task_keys = [k for k in TASK_ORDER if k in snap["tasks"]] + [k for k in snap["tasks"] if k not in TASK_ORDER]
    for k in task_keys:
        t = snap["tasks"][k]
        rows["tasks"].append({"key": k, "title": t["title"], "kind": t["kind"], "department": t["department"],
                              "objective": t["objective"], "metric": t["metric"],
                              "metric_cn": TASK_METRIC_CN.get(t["metric"], "—"),
                              "target": t["target"], "reward": t["reward"],
                              "requires": str(t.get("requires", "")).strip() or None,
                              "item": t.get("item"), "npc": t.get("npc"), "weather": t.get("weather"),
                              "brief": t["brief"]})
    facility_keys = [k for k in FACILITY_ORDER if k in snap["facilities"]] + [k for k in snap["facilities"] if k not in FACILITY_ORDER]
    max_level = int(snap["global"].get("ops_max_level", 1))
    for k in facility_keys:
        fc = snap["facilities"][k]
        rows["facilities"].append({"key": k, "title": fc["title"], "code": fc["code"], "icon": fc["icon"],
                                   "cost": fc["cost"], "max_level": max_level,
                                   "full_cost": facility_full_cost(fc["cost"], max_level),
                                   "effect": facility_effect_text(k, snap), "ranks": FACILITY_RANK_SCHEME,
                                   "brief": fc["brief"]})
    biome_keys = [k for k in BIOME_ORDER if k in snap["biomes"]] + [k for k in snap["biomes"] if k not in BIOME_ORDER]
    for k in biome_keys:
        b = snap["biomes"][k]
        rows["biomes"].append({"key": k, "name": b["name"], "hint": b.get("hint", ""),
                               "bias": bias_to_text(b.get("container_bias")),
                               "enemy_kinds": kinds_to_text(b.get("enemy_kinds")),
                               "neutral_kinds": kinds_to_text(b.get("neutral_kinds")),
                               "desc": b.get("desc", "")})
    neutral_keys = [k for k in NEUTRAL_ORDER if k in snap["neutrals"]] + [k for k in snap["neutrals"] if k not in NEUTRAL_ORDER]
    for k in neutral_keys:
        v = snap["neutrals"][k]
        trade = v.get("trade") or {}
        rows["neutrals"].append({"key": k, "name": v["name"], "glyph": v.get("glyph", ""),
                                 "hp": v["hp"], "damage": v["damage"], "pattern": v["pattern"],
                                 "period": v["period"], "aggro_range": v.get("aggro_range", 0),
                                 "temper": v.get("temper", "by_stander"), "pack_radius": v.get("pack_radius", 0),
                                 "provoked_turns": v.get("provoked_turns", 0), "flee_hp_ratio": v.get("flee_hp_ratio", 0.0),
                                 "trade_tag": trade.get("tag", ""), "trade_gives": trade.get("gives", ""),
                                 "stock": trade.get("stock", 0), "chest_tier": v.get("chest_tier", "corpse"),
                                 "desc": v.get("desc", "")})
    pickup_keys = [k for k in PICKUP_ORDER if k in snap["pickups"]] + [k for k in snap["pickups"] if k not in PICKUP_ORDER]
    for k in pickup_keys:
        v = snap["pickups"][k]
        rows["pickups"].append({"key": k, "name": v["name"], "glyph": v.get("glyph", ""),
                                "turns": v["turns"], "desc": v.get("desc", "")})
    terrain_keys = [k for k in TERRAIN_ORDER if k in snap["terrains"]] + [k for k in snap["terrains"] if k not in TERRAIN_ORDER]
    for k in terrain_keys:
        v = snap["terrains"][k]
        passability = "不可走（题名墙）" if v.get("blocks") else ("不可走" if v.get("walk") is False else "可走")
        rows["terrains"].append({"key": k, "name": v["name"], "glyph": v.get("glyph", ""),
                                 "passability": passability, "turns": v.get("turns"),
                                 "expire": v.get("expire") or None,
                                 "desc": v.get("desc", ""), "effect": terrain_effect_text(k, snap)})
    return rows


def rows_to_plain(rows: dict) -> dict:
    """去掉值为 None 的字段，便于 Notion 写入 / 人工阅读。"""
    out = {}
    for table, items in rows.items():
        out[table] = []
        for r in items:
            out[table].append({k: v for k, v in r.items() if v is not None})
    return out


# --------------------------------------------------------------------------
# 行 / Notion 属性互转
# --------------------------------------------------------------------------

TABLE_DEFS = {
    "global": {
        "title": "全局数值", "icon": "🎛️", "title_key": "name",
        "schema": """CREATE TABLE (
 "参数" TITLE,
 "Key" RICH_TEXT,
 "数值" NUMBER,
 "单位" SELECT('点':blue, '格':green, '秒':yellow, '回合':orange, '件':purple, '段':pink, '概率':red, '倍':brown, '级':gray),
 "分组" SELECT('战斗':red, '整备':blue, '地图':green, '搜刮':yellow, '关卡':orange, '驻地工坊':purple),
 "来源" RICH_TEXT,
 "说明" RICH_TEXT,
 "状态" SELECT('当前':green, '占位':yellow, '待调':orange),
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "参数", "value": "数值", "unit": "单位", "group": "分组",
                   "source": "来源", "desc": "说明", "status": "状态", "note": "评估备注"},
        "editable": ["name", "value", "unit", "group", "source", "desc", "status"],  # push 只写这些，note 不覆盖
    },
    "weapons": {
        "title": "武器表", "icon": "⚔️", "title_key": "name",
        "schema": """CREATE TABLE (
 "武器" TITLE,
 "Key" RICH_TEXT,
 "耗能" NUMBER,
 "伤害" NUMBER,
 "形态" SELECT('fan':blue, 'front':orange, 'line3':purple),
 "形态说明" RICH_TEXT,
 "DPT（m=4）" NUMBER,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "武器", "cost": "耗能", "damage": "伤害", "pattern": "形态",
                   "pattern_cn": "形态说明", "dpt": "DPT（m=4）", "note": "评估备注"},
        "editable": ["name", "cost", "damage", "pattern"],
    },
    "enemies": {
        "title": "敌人表", "icon": "👹", "title_key": "name",
        "schema": """CREATE TABLE (
 "敌人" TITLE,
 "Key" RICH_TEXT,
 "生命" NUMBER,
 "伤害" NUMBER,
 "攻击形态" SELECT('cross':blue, 'line3':purple, 'pulse':red),
 "攻击周期" NUMBER,
 "触发范围" NUMBER,
 "死亡宝箱档位" SELECT('corpse':brown, 'white':gray, 'green':green, 'blue':blue, 'purple':purple, 'gold':yellow),
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "敌人", "hp": "生命", "damage": "伤害", "pattern": "攻击形态",
                   "period": "攻击周期", "aggro_range": "触发范围", "chest_tier": "死亡宝箱档位",
                   "note": "评估备注"},
        "editable": ["name", "hp", "damage", "pattern", "period", "aggro_range", "chest_tier"],
    },
    "gear": {
        "title": "整备装备表", "icon": "🧰", "title_key": "name",
        "schema": """CREATE TABLE (
 "装备" TITLE,
 "Key" RICH_TEXT,
 "槽位" SELECT('主武器':red, '护具':blue, '核心':purple, '背包':green),
 "生命" NUMBER,
 "初始能量" NUMBER,
 "效果说明" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "装备", "slot": "槽位", "hp": "生命", "energy": "初始能量",
                   "desc": "效果说明", "note": "评估备注"},
        "editable": ["name", "slot", "hp", "energy"],
    },
    "items": {
        "title": "物品表", "icon": "📦", "title_key": "name",
        "schema": """CREATE TABLE (
 "物品" TITLE,
 "Key" RICH_TEXT,
 "品质" SELECT('白':gray, '绿':green, '蓝':blue, '紫':purple, '金':yellow, '红':red),
 "宽" NUMBER,
 "高" NUMBER,
 "标签" SELECT('废料':gray, '材料':green, '消耗品':orange, '组件':blue, '武器':red, '任务':purple),
 "价值" NUMBER,
 "单格价值" NUMBER,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "物品", "tier": "品质", "w": "宽", "h": "高", "tag": "标签",
                   "value": "价值", "per_cell": "单格价值", "note": "评估备注"},
        "editable": ["name", "tier", "w", "h", "tag", "value"],
    },
    "containers": {
        "title": "容器表", "icon": "🗃️", "title_key": "name",
        "schema": """CREATE TABLE (
 "容器" TITLE,
 "Key" RICH_TEXT,
 "搜索回合" NUMBER,
 "最少件数" NUMBER,
 "最多件数" NUMBER,
 "掉落权重" RICH_TEXT,
 "装备掉率%" NUMBER,
 "期望价值" NUMBER,
 "期望价值每回合" NUMBER,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "容器", "turns": "搜索回合", "count_min": "最少件数",
                   "count_max": "最多件数", "drops": "掉落权重", "gear_chance": "装备掉率%",
                   "exp_value": "期望价值", "exp_per_turn": "期望价值每回合", "note": "评估备注"},
        "editable": ["name", "turns", "count_min", "count_max", "drops", "gear_chance"],
    },
    "consumables": {
        "title": "消耗品效果表", "icon": "🧪", "title_key": "name",
        "schema": """CREATE TABLE (
 "物品" TITLE,
 "Key" RICH_TEXT,
 "回复生命" NUMBER,
 "回复能量" NUMBER,
 "范围伤害" NUMBER,
 "烟雾回合" NUMBER,
 "元素效果" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "物品", "heal": "回复生命", "energy": "回复能量",
                   "aoe_damage": "范围伤害", "smoke": "烟雾回合", "element": "元素效果", "note": "评估备注"},
        "editable": ["name", "heal", "energy", "aoe_damage", "smoke", "element"],
    },
    "devices": {
        "title": "机关装置表", "icon": "⚙️", "title_key": "name",
        "schema": """CREATE TABLE (
 "机关" TITLE,
 "Key" RICH_TEXT,
 "触发周期" NUMBER,
 "单次伤害" NUMBER,
 "作用范围" RICH_TEXT,
 "平均每回合伤害" NUMBER,
 "说明" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "机关", "period": "触发周期", "damage": "单次伤害",
                   "shape": "作用范围", "per_turn": "平均每回合伤害", "desc": "说明", "note": "评估备注"},
        "editable": ["name", "period", "damage"],
    },
    "levels": {
        "title": "关卡表", "icon": "🗺️", "title_key": "title",
        "schema": """CREATE TABLE (
 "关卡" TITLE,
 "Key" RICH_TEXT,
 "文件" RICH_TEXT,
 "行动限" NUMBER,
 "撤离回合" NUMBER,
 "缓存箱档位" SELECT('white':gray, 'green':green, 'blue':blue, 'purple':purple, 'gold':yellow),
 "延时罐数量" NUMBER,
 "副本入口" RICH_TEXT,
 "群落绑定" RICH_TEXT,
 "特殊地形" RICH_TEXT,
 "地图宽" NUMBER,
 "地图高" NUMBER,
 "敌人数量" NUMBER,
 "敌人构成" RICH_TEXT,
 "容器数量" NUMBER,
 "设施格数量" NUMBER,
 "机关数量" NUMBER,
 "机关构成" RICH_TEXT,
 "每回合威胁" NUMBER,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "title": "关卡", "file": "文件", "turn_limit": "行动限", "exit_turns": "撤离回合",
                   "cache_tier": "缓存箱档位", "turn_pickups": "延时罐数量",
                   "portals": "副本入口", "biomes": "群落绑定", "terrain_summary": "特殊地形",
                   "width": "地图宽", "height": "地图高", "enemies": "敌人数量",
                   "enemy_detail": "敌人构成", "chests": "容器数量", "pads": "设施格数量",
                   "devices": "机关数量", "device_detail": "机关构成", "threat_per_turn": "每回合威胁",
                   "note": "评估备注"},
        "editable": ["title", "turn_limit", "exit_turns", "cache_tier", "turn_pickups"],
    },
    "tasks": {
        "title": "委托板任务表", "icon": "📋", "title_key": "title",
        "schema": """CREATE TABLE (
 "任务" TITLE,
 "Key" RICH_TEXT,
 "类型" SELECT('主线':red, '支线':blue, '委托':purple),
 "发布方" RICH_TEXT,
 "目标说明" RICH_TEXT,
 "统计指标" SELECT('extract':blue, 'items':green, 'search':yellow, 'value':orange, 'deliver':pink, 'weather':brown),
 "指标含义" RICH_TEXT,
 "目标数量" NUMBER,
 "奖励信用" NUMBER,
 "前置任务" RICH_TEXT,
 "交付物品" RICH_TEXT,
 "交付对象" RICH_TEXT,
 "指定天气" RICH_TEXT,
 "简报" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "title": "任务", "kind": "类型", "department": "发布方", "objective": "目标说明",
                   "metric": "统计指标", "metric_cn": "指标含义", "target": "目标数量", "reward": "奖励信用",
                   "requires": "前置任务", "item": "交付物品", "npc": "交付对象", "weather": "指定天气",
                   "brief": "简报", "note": "评估备注"},
        "editable": ["title", "kind", "department", "objective", "metric", "target", "reward", "requires",
                     "item", "npc", "weather", "brief"],
    },
    "facilities": {
        "title": "驻地工坊设施表", "icon": "🏗️", "title_key": "title",
        "schema": """CREATE TABLE (
 "设施" TITLE,
 "Key" RICH_TEXT,
 "编号" RICH_TEXT,
 "图标" RICH_TEXT,
 "升级基础费用" NUMBER,
 "等级上限" NUMBER,
 "满级累计费用" NUMBER,
 "每级效果" RICH_TEXT,
 "等级颜色" RICH_TEXT,
 "说明" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "title": "设施", "code": "编号", "icon": "图标", "cost": "升级基础费用",
                   "max_level": "等级上限", "full_cost": "满级累计费用", "effect": "每级效果",
                   "ranks": "等级颜色", "brief": "说明", "note": "评估备注"},
        "editable": ["title", "code", "icon", "cost", "brief"],
    },
    "biomes": {
        "title": "群落表", "icon": "🌿", "title_key": "name",
        "schema": """CREATE TABLE (
 "群落" TITLE,
 "Key" RICH_TEXT,
 "一句话提示" RICH_TEXT,
 "编成倾向" RICH_TEXT,
 "敌编成" RICH_TEXT,
 "中立者编成" RICH_TEXT,
 "说明" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "群落", "hint": "一句话提示", "bias": "编成倾向",
                   "enemy_kinds": "敌编成", "neutral_kinds": "中立者编成", "desc": "说明", "note": "评估备注"},
        "editable": ["name", "hint", "bias", "enemy_kinds", "neutral_kinds", "desc"],
    },
    "neutrals": {
        "title": "中立者表", "icon": "🧳", "title_key": "name",
        "schema": """CREATE TABLE (
 "中立者" TITLE,
 "Key" RICH_TEXT,
 "字形" RICH_TEXT,
 "生命" NUMBER,
 "伤害" NUMBER,
 "攻击形态" SELECT('cross':blue, 'line3':purple, 'pulse':red),
 "攻击周期" NUMBER,
 "触发范围" NUMBER,
 "态度" SELECT('by_stander':green, 'territorial':orange, 'rival':red),
 "群体仇恨半径" NUMBER,
 "冷静所需阶段" NUMBER,
 "逃跑血量比例" NUMBER,
 "交易收" RICH_TEXT,
 "交易给" SELECT('white':gray, 'green':green, 'blue':blue, 'purple':purple, 'gold':yellow),
 "货量" NUMBER,
 "死亡宝箱档位" SELECT('corpse':brown, 'white':gray, 'green':green, 'blue':blue, 'purple':purple, 'gold':yellow),
 "说明" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "中立者", "glyph": "字形", "hp": "生命", "damage": "伤害",
                   "pattern": "攻击形态", "period": "攻击周期", "aggro_range": "触发范围",
                   "temper": "态度", "pack_radius": "群体仇恨半径", "provoked_turns": "冷静所需阶段",
                   "flee_hp_ratio": "逃跑血量比例", "trade_tag": "交易收", "trade_gives": "交易给",
                   "stock": "货量", "chest_tier": "死亡宝箱档位", "desc": "说明", "note": "评估备注"},
        "editable": ["name", "hp", "damage", "pattern", "period", "aggro_range", "temper", "pack_radius",
                     "provoked_turns", "flee_hp_ratio", "trade_tag", "trade_gives", "stock", "chest_tier", "desc"],
    },
    "pickups": {
        "title": "回合道具表", "icon": "⏳", "title_key": "name",
        "schema": """CREATE TABLE (
 "道具" TITLE,
 "Key" RICH_TEXT,
 "字形" RICH_TEXT,
 "行动时限增加" NUMBER,
 "说明" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "道具", "glyph": "字形", "turns": "行动时限增加",
                   "desc": "说明", "note": "评估备注"},
        "editable": ["name", "turns", "desc"],
    },
    "terrains": {
        "title": "特殊地形表", "icon": "🌊", "title_key": "name",
        "schema": """CREATE TABLE (
 "地形" TITLE,
 "Key" RICH_TEXT,
 "字符" RICH_TEXT,
 "能否通行" RICH_TEXT,
 "持续拍数" NUMBER,
 "到期去向" RICH_TEXT,
 "规则说明" RICH_TEXT,
 "效果" RICH_TEXT,
 "评估备注" RICH_TEXT
)""",
        "fields": {"key": "Key", "name": "地形", "glyph": "字符", "passability": "能否通行",
                   "turns": "持续拍数", "expire": "到期去向", "desc": "规则说明", "effect": "效果", "note": "评估备注"},
        "editable": ["name", "passability", "turns", "expire", "desc"],
    },
}

# 行字段类型（用于 Notion 写入时决定属性格式）
NUMBER_FIELDS = {"value", "cost", "damage", "dpt", "hp", "energy", "period", "aggro_range", "w", "h",
                 "per_cell", "turns", "count_min", "count_max", "exp_value", "exp_per_turn", "heal",
                 "aoe_damage", "smoke", "turn_limit", "exit_turns", "width", "height", "enemies", "chests", "pads",
                 "devices", "per_turn", "threat_per_turn", "target", "reward", "max_level", "full_cost",
                 "turn_pickups", "pack_radius", "provoked_turns", "flee_hp_ratio", "stock", "gear_chance"}
# 对应 Notion 里是 SELECT 的字段（写入 API 时必须是 {"select":{"name":...}}，不能当文本写）
SELECT_FIELDS = {"unit", "group", "status", "pattern", "chest_tier", "slot", "tier", "tag", "cache_tier",
                 "kind", "metric", "temper", "trade_gives"}
# 只读派生列：pull 时即使 Notion 被人改过也不回写项目（push 时会用项目值刷新它们）
DERIVED_FIELDS = {"dpt", "pattern_cn", "desc", "per_cell", "exp_value", "exp_per_turn", "width", "height",
                  "enemies", "chests", "pads", "device_detail", "devices", "enemy_detail", "shape", "per_turn",
                  "threat_per_turn", "source", "file", "metric_cn", "effect", "max_level", "full_cost",
                  "ranks", "portals", "biomes", "terrain_summary", "glyph", "passability"}


def row_to_notion_props(table: str, row: dict, include_note: bool = False) -> dict:
    td = TABLE_DEFS[table]
    f = td["fields"]
    title_key = td["title_key"]
    props = {}
    for k, v in row.items():
        if v is None:
            continue
        if k == "note" and not include_note:
            continue
        name = f.get(k)
        if not name:
            continue
        if k == title_key:
            props[name] = {"title": [{"text": {"content": str(v)}}]}
        elif k == "key":
            props[name] = {"rich_text": [{"text": {"content": str(v)}}]}
        elif k in SELECT_FIELDS:
            props[name] = {"select": {"name": str(v)}}
        elif k in NUMBER_FIELDS:
            props[name] = {"number": v}
        else:
            props[name] = {"rich_text": [{"text": {"content": str(v)}}]}
    return props


def notion_props_to_row(table: str, props: dict) -> dict:
    f = TABLE_DEFS[table]["fields"]

    def plain(p):
        t = p.get("type")
        if t == "title":
            return "".join(x.get("plain_text", "") for x in p.get("title", []))
        if t == "rich_text":
            return "".join(x.get("plain_text", "") for x in p.get("rich_text", []))
        if t == "number":
            return p.get("number")
        if t == "select":
            return (p.get("select") or {}).get("name")
        if t == "formula":
            fv = p.get("formula", {})
            return fv.get("number", fv.get("string"))
        return None

    row = {}
    for k, name in f.items():
        if name in props:
            row[k] = plain(props[name])
    return row


def clean_rows(rows: dict) -> dict:
    """把 API/MCP 读回来的值规范化（去掉空字符串/空值，数字字段转数字）。"""
    out = {}
    for table in TABLE_DEFS:
        out[table] = []
        for r in rows.get(table) or []:
            nr = {}
            for k, v in r.items():
                if v is None:
                    continue
                if isinstance(v, str) and v.strip() == "":
                    continue
                if k in NUMBER_FIELDS and isinstance(v, str):
                    try:
                        v = float(v) if "." in v else int(v)
                    except ValueError:
                        pass
                nr[k] = v
            out[table].append(nr)
    return out


# --------------------------------------------------------------------------
# Notion API 直连
# --------------------------------------------------------------------------

class NotionClient:
    def __init__(self, token: str):
        self.token = token

    def request(self, method: str, path: str, body=None):
        data = json.dumps(body).encode("utf-8") if body is not None else None
        req = urllib.request.Request(NOTION_BASE + path, data=data, method=method, headers={
            "Authorization": "Bearer " + self.token,
            "Notion-Version": NOTION_VERSION,
            "Content-Type": "application/json",
        })
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            detail = e.read().decode("utf-8", "replace")[:600]
            raise SyncError("Notion API %s %s -> HTTP %s: %s" % (method, path, e.code, detail))
        except urllib.error.URLError as e:
            raise SyncError("Notion API 网络错误: %s" % e)

    def query_data_source(self, ds_id: str):
        pages, cursor = [], None
        while True:
            body = {"page_size": 100}
            if cursor:
                body["start_cursor"] = cursor
            res = self.request("POST", "/data_sources/%s/query" % ds_id, body)
            pages += res.get("results", [])
            if not res.get("has_more"):
                break
            cursor = res.get("next_cursor")
        return pages

    def create_page(self, ds_id: str, props: dict):
        return self.request("POST", "/pages", {"parent": {"type": "data_source_id", "data_source_id": ds_id},
                                               "properties": props})

    def update_page(self, page_id: str, props: dict):
        return self.request("PATCH", "/pages/%s" % page_id, {"properties": props})


def load_config() -> dict:
    if not CONFIG_PATH.exists():
        return {}
    return json.loads(CONFIG_PATH.read_text(encoding="utf-8"))


def api_pull_rows(client: NotionClient, config: dict) -> dict:
    rows = {}
    dbs = config.get("databases", {})
    for table in TABLE_DEFS:
        ds = (dbs.get(table) or {}).get("data_source_id")
        if not ds:
            raise SyncError("notion_config.json 缺少 %s 的 data_source_id，请先建库并写入配置" % table)
        rows[table] = []
        for page in client.query_data_source(ds):
            props = page.get("properties", {})
            row = notion_props_to_row(table, props)
            if table == "global":
                # Notion 的 Key 属性是 rich_text；统一成小写 key
                row["key"] = str(row.get("key", "")).strip()
            rows[table].append(row)
    return clean_rows(rows)


def api_push_rows(client: NotionClient, config: dict, rows: dict) -> dict:
    stats = {}
    dbs = config.get("databases", {})
    for table in TABLE_DEFS:
        ds = (dbs.get(table) or {}).get("data_source_id")
        if not ds:
            raise SyncError("notion_config.json 缺少 %s 的 data_source_id" % table)
        existing = {}
        for page in client.query_data_source(ds):
            row = notion_props_to_row(table, page.get("properties", {}))
            key = str(row.get("key", "")).strip()
            if key:
                existing[key] = page["id"]
        created = updated = 0
        for row in rows.get(table, []):
            key = str(row.get("key", "")).strip()
            props = row_to_notion_props(table, row, include_note=False)
            if key in existing:
                client.update_page(existing[key], props)
                updated += 1
            else:
                props_full = row_to_notion_props(table, row, include_note=True)
                client.create_page(ds, props_full)
                created += 1
        stats[table] = {"created": created, "updated": updated}
    return stats


# --------------------------------------------------------------------------
# CLI
# --------------------------------------------------------------------------

def _load_rows(path: str) -> dict:
    p = Path(path)
    if not p.is_absolute():
        p = ROOT / p
    return json.loads(p.read_text(encoding="utf-8"))


def cmd_validate(_args) -> int:
    snap = parse_project()
    errors = validate_snap(snap)
    if errors:
        print("校验失败：")
        for e in errors:
            print("  -", e)
        return 1
    print("校验通过：全局 %d 项 / 武器 %d / 敌人 %d / 装备 %d / 物品 %d / 容器 %d / 消耗品 %d / 机关 %d / 关卡 %d / 任务 %d / 设施 %d / 群落 %d / 中立者 %d / 回合道具 %d / 特殊地形 %d"
          % (len(snap["global"]), len(snap["weapons"]), len(snap["enemies"]),
             sum(len(snap["gear"][s]) for s in GEAR_SLOTS), len(snap["items"]),
             len(snap["containers"]), len(snap["consumables"]), len(snap["devices"]), len(snap["levels"]),
             len(snap["tasks"]), len(snap["facilities"]), len(snap["biomes"]), len(snap["neutrals"]),
             len(snap["pickups"]), len(snap["terrains"])))
    return 0


def cmd_export(args) -> int:
    snap = parse_project()
    errors = validate_snap(snap)
    if errors:
        print("校验失败：")
        for e in errors:
            print("  -", e)
        return 1
    rows = rows_to_plain(snapshot_to_rows(snap))
    text = json.dumps(rows, ensure_ascii=False, indent=2)
    out = Path(args.rows_out) if args.rows_out else (ROOT / "docs" / "tuning" / "notion_rows.json")
    out.parent.mkdir(parents=True, exist_ok=True)
    # 固定写 LF：Windows 上 write_text 会把 \n 转成 \r\n，导致每次导出都产生换行符噪声。
    out.write_bytes((text + "\n").encode("utf-8"))
    print("已导出 %d 张表 → %s" % (len(rows), out))
    return 0


def cmd_apply(args) -> int:
    if not args.rows:
        print("apply 需要 --rows <rows.json>（通常是 Notion 导出或 pull 得到的行 JSON）", file=sys.stderr)
        return 2
    rows = clean_rows(_load_rows(args.rows))
    snap = parse_project()
    warnings = []
    merge_rows(snap, rows, warnings)
    for w in warnings:
        print("  [warn]", w)
    results = apply_snap(snap, dry_run=args.dry_run)
    changed = [r for r, c in results if c]
    mode = "预演（未写入）" if args.dry_run else "已写入"
    print("%s：改动文件 %d 个" % (mode, len(changed)))
    for r in changed:
        print("  -", r)
    if not changed:
        print("  （Notion 行与项目当前值完全一致，无变更）")
    return 0


def _require_token(args) -> str:
    token = args.token or os.environ.get("NOTION_TOKEN", "").strip()
    if not token:
        raise SyncError("缺少 NOTION_TOKEN（Notion integration secret）。可在命令后加 --token，或设置环境变量。")
    return token


def cmd_pull(args) -> int:
    config = load_config()
    client = NotionClient(_require_token(args))
    rows = api_pull_rows(client, config)
    snap = parse_project()
    warnings = []
    merge_rows(snap, rows, warnings)
    for w in warnings:
        print("  [warn]", w)
    results = apply_snap(snap, dry_run=args.dry_run)
    changed = [r for r, c in results if c]
    mode = "预演（未写入）" if args.dry_run else "已写入"
    print("从 Notion 拉取完成，%s：改动文件 %d 个" % (mode, len(changed)))
    for r in changed:
        print("  -", r)
    if not changed:
        print("  （Notion 与项目当前值完全一致）")
    return 0


def cmd_push(_args) -> int:
    config = load_config()
    client = NotionClient(_require_token(_args))
    snap = parse_project()
    rows = rows_to_plain(snapshot_to_rows(snap))
    stats = api_push_rows(client, config, rows)
    for table, s in stats.items():
        print("  %-12s 新增 %d 行 / 更新 %d 行" % (table, s["created"], s["updated"]))
    return 0


def cmd_status(_args) -> int:
    snap = parse_project()
    rows = rows_to_plain(snapshot_to_rows(snap))
    print("当前数值快照（%s）" % _dt.datetime.now().isoformat(timespec="seconds"))
    for table, items in rows.items():
        print("  %-12s %d 行" % (table, len(items)))
    print("\n全局：")
    for r in rows["global"]:
        print("  %-26s %-8s %s" % (r["key"], str(r["value"]), r["name"]))
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="TileExtract 数值 ↔ Notion 同步")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("validate", help="校验项目当前数值自洽")
    p.set_defaults(func=cmd_validate)

    p = sub.add_parser("status", help="打印当前数值快照")
    p.set_defaults(func=cmd_status)

    p = sub.add_parser("export", help="导出 Notion 行 JSON（用于 push 或交给 AI 上传）")
    p.add_argument("--rows-out", default="")
    p.set_defaults(func=cmd_export)

    p = sub.add_parser("apply", help="把行 JSON 合并并回写项目")
    p.add_argument("--rows", default="docs/tuning/notion_rows.json")
    p.add_argument("--dry-run", action="store_true")
    p.set_defaults(func=cmd_apply)

    p = sub.add_parser("pull", help="从 Notion API 拉取并回写项目")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--token", default="")
    p.set_defaults(func=cmd_pull)

    p = sub.add_parser("check", help="pull --dry-run：只看 Notion 与项目的差异")
    p.add_argument("--token", default="")
    p.set_defaults(func=lambda a: cmd_pull(argparse.Namespace(dry_run=True, token=a.token)))

    p = sub.add_parser("push", help="把项目当前数值推送到 Notion")
    p.add_argument("--token", default="")
    p.set_defaults(func=cmd_push)

    args = ap.parse_args()
    try:
        return args.func(args)
    except SyncError as e:
        print("错误：%s" % e, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
