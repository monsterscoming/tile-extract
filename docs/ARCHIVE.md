# 归档说明（Archive）

> 清理日期：2027-01-01。`main` 只保留现役内容；被取代的过程稿与试听候选库全部保存在
> GitHub 的 `archive/legacy` 分支（指针同为 tag `archive/pre-cleanup`，提交 `617ef17`）。
> 归档内容**不再推入工作区**，只有明确需要时才按下文命令取回。

## 1. 归档内容

| 归档路径 | 体积 | 内容与原因 |
|---|---|---|
| `assets/audio/_audition/` | 258 MB | 试听候选库：13 首 BGM + 26 个 SFX（wav）。正式音效已另存 `assets/audio/sfx_*.wav` 并接入；`core/game_flow.gd` 的 `PHASE_MUSIC` 仍指向其中 3 首 BGM 的路径，**取回后自动生效**，缺失时静默跳过 |
| `docs/design/ui/_shots/` | 9.3 MB | v2 时期实机截图 9 张（历史评审 `lobby_ui_review.md` 的配图） |
| `docs/design/ui/battle_hud_review.md`、`lobby_ui_review.md`、`lobby_mockup_v2.png`、`lobby_controls_spec.png`、`vitals_spec.png`、`arrow_family_spec.png`、`compare_before_after.png`、`generate_mockups.py`、`generate_lobby_mockup.py` | ~2 MB | v2「复古铆钉宝石风」评审与配图，已被 `docs/design/ui/ui_consistency_audit.md`（云岭 1993 搪瓷面板）取代 |
| `docs/design/ui/title_mockup_v1.png`–`title_mockup_v5.png`、`title_mockup_v5_zoom.png`、`generate_title_mockup.py`、`generate_title_mockup_v2.py`–`v5.py` | ~6.5 MB | 标题画面过程稿与生成脚本；现行基准是 `title_mockup_v6.png`（`docs/design/ui/title_screen_spec.md`） |
| `docs/design/formation_cards/kit/TileExtract-kit.zip` | 2.7 MB | 与同目录 `kit/` 内容重复的打包文件 |

同期清理的**未入库**本地产物（不在 GitHub，删了即没，需要时重跑工具即可）：
`.godot/` 导入缓存、`builds/pawnshop/` 截图与日志、`builds/debug_v1_migrate.gd`、
根目录 `Clipboard_Screenshot*.png`、`assets/Clipboard_Screenshot*.jpg`、`docs/**/*.import` 导入元数据。

## 2. 取回

```bash
# 整包取回（例：全部试听音频，一取回 BGM 就恢复）
git checkout archive/legacy -- assets/audio/_audition

# 取回单个文件 / 目录
git checkout archive/legacy -- docs/design/ui/title_mockup_v3.png

# 只看不落地
git show archive/legacy:docs/design/ui/lobby_ui_review.md
git show archive/legacy:assets/audio/_audition/README.md

# 查归档分支里有哪些文件
git ls-tree -r --name-only archive/legacy -- assets/audio/_audition
git ls-tree -r --name-only archive/legacy -- docs/design/ui

# 浏览整份归档快照的历史
git log archive/legacy -5
```

取回的文件默认是**未跟踪**状态，不想要了直接删掉即可，不会再回到 `main`。

> 新克隆的仓库默认只有远程跟踪分支 `origin/archive/legacy`，上述命令里的 `archive/legacy`
> 换成 `origin/archive/legacy` 即可；本地已建同名分支，可直接照抄。

## 3. 本地仓库形态

本地是**部分克隆**（partial clone，`--filter=blob:none`）：

- 提交历史与目录树完整保存在本地和 GitHub，旧版本的 wav / png 等大文件 blob **不在本地**；
- 在上面执行 `git checkout` / `git show` 访问旧 blob 时，Git 才按需从 GitHub 下载（需联网）；
- 第一次打开工程 Godot 会重建 `.godot/` 导入缓存，属正常现象。
