# 夜班病历 · 回魂夜

第一人称中式恐怖解谜游戏（Godot 4.3，横屏手游 / PC 双端）。

凌晨三点，你被临时叫去顶一个夜班：整栋旧医院只剩你、一支手电和一班没写完的病历。

- **序章 · 门诊楼**：导诊台取挂号处钥匙 → 挂号处旧挂号簿 → 药房钥匙 → 按配药单（茯苓→柴胡→甘草→半夏）拉开药柜四屉 → 值班室门禁卡 → 后廊铁门。
- **第一章 · 住院楼**：护士站交班本 → 307 病房钥匙 → 床头柜值班钥匙 → 走廊东端后廊铁门。
- 序章通关后自动经过加载页进入第一章（线索板与时钟延续），无需重开。
- 夜班状态：手电有电量（开着耗、关着回充、低电抽搐）、奔跑有体力、暗处会心跳加快（暗角+镜头微晃）；线索推进后走廊里会悄悄多出“不对劲”的东西，走近对准可上报。

**内测与后续开发** · [1.28 后续优化与验收计划](设计文档/1.28-roadmap.md) · [下载 1.31 内测包](Android/待上传/1.31/NightWard-1.31.apk)

## 仓库里有什么

| 路径 | 说明 |
|---|---|
| `GodotProject/` | 主工程：`project.godot`、脚本（`scripts/`）、场景（`scenes/`）与运行资源（`assets/`） |
| [Android/待上传/1.31/NightWard-1.31.apk](Android/待上传/1.31/NightWard-1.31.apk) | 1.31 内测包（versionCode 36，ARM64，89.1 MiB，`com.nightward.huihunye.share`），含 1.21–1.30 全部内容，并新增住院楼旧楼连廊扩建：3 间新房、1 条连廊、6 条可选线索与太平间钥匙链、2 处查房异常与 5 处新惊吓 |
| [Android/待上传/1.30/NightWard-1.30.apk](Android/待上传/1.30/NightWard-1.30.apk) | 1.30 P1 内测包（versionCode 35，ARM64，89.1 MiB，`com.nightward.huihunye.share`），含 1.21–1.29 联机/调查/生存玩法、P0 稳定性修复，以及 1.30 第一人称握点适配、队友动作、大厅配置版本与追逐出生点避让 |
| [Android/待上传/1.29.1/NightWard-1.29.1.apk](Android/待上传/1.29.1/NightWard-1.29.1.apk) | 1.29 修订包（versionCode 33，ARM64，89.1 MiB，`com.nightward.huihunye.share`），含 1.21–1.29 联机/调查/生存玩法、P0 稳定性修复与续玩卡关修复 |
| [Android/待上传/1.28/NightWard-1.28.apk](Android/待上传/1.28/NightWard-1.28.apk) | 综合内测包（versionCode 31，ARM64，89.1 MiB），包含 1.21 至 1.28 的联机、调查和生存玩法 |
| `设计文档/` | 游戏设计文档、优化清单、联机方案、安装页文案 |
| `tools/droid/` | 出包脚本 `stage.py`、`share_export/build_release.py`、手机工程入口场景与脚本 |
| `tools/net/relay/` | 异地联机中转服务 `server.js`（零依赖 Node，WebSocket 房间 + 健康检查）与协议自测 `selftest.js` |
| `tools/env_pass/` | 主线、支线、角色、夜班玩法、双人和四人联机回归测试 |

## 怎么跑

1. 安装 Godot 4.3（标准版）。
2. 用 Godot 打开 `GodotProject/project.godot`，首次会导入资源，然后 F5 运行。
3. 电脑端：WASD 移动、鼠标转视角、Shift 奔跑、Ctrl 蹲、E 调查、F 手电、Tab 门诊档案。
4. 手机端：左半屏摇杆移动（推到底奔跑）、右半屏滑动转视角、右下按钮调查/手电；右上有蹲/跳。
5. 主菜单或多人大厅点击「更换人物」，可旋转预览 26 种外观。选择保存在 `user://character.cfg`。

## 1.28 内测玩法

- 主菜单的「异象频率」控制额外随机事件。联机由房主决定，其他玩家在大厅确认准备后开局。
- 门诊楼去候诊区和处置室，住院楼去 301 病房和污洗间。单人依次合闸，多人由两名队员在 12 秒内分别操作东西配电箱。监控台的两个镜头各有一段密码。
- 保险柜打开后再调查一次可进入密档室，打开抽屉收集底片，回头调查出口返回。护身符只能抵挡一次袭击，瞄准队友调查可转交。
- 鬼怪会听见奔跑声，也能发现亮着的手电。对准柜门或床尾调查可躲藏。靠近倒地队友并瞄准身体调查即可救援。
- 同一局断线后，房主仍在线时可从多人菜单「重新加入上局」，恢复章节和共享调查进度。

## 注意：大贴图未入库

`GodotProject/assets/pbr/` 下 5 套 8K 原始贴图（`OfficeCeiling001_8K`、`Tiles133D_8K`、`Terrazzo019L_8K`、
`worn_tile_floor_8K`、`painted_plaster_wall_8K`，合计约 945MB，其中单张法线 160MB 超出 GitHub 100MB 限制）
未上传。缺它们时工程仍可打开，但地面/墙面/吊顶材质会缺失。

这 5 套来自 ambientCG 的免费素材（同名 ID），下载 8K JPG 版本后解压到
`GodotProject/assets/pbr/<同名目录>/`，保持文件名里的 `_Color/_NormalGL/_Roughness/_AmbientOcclusion/_AO`
后缀即可（`scripts/pbr.gd` 按文件名前缀加载）。

## 联机（1.17 起）

- **异地（推荐，跨网络 / 手机流量都行）**：菜单「多人联机 · 合作」→ 房主点「创建异地房间」得 6 位房间号 → 朋友输入房间号点「加入房间」→ 大厅选章节 → 房主「统一开始夜班」。两端都只向外连公网 WebSocket 中转：优先自有轻量云 `ws://47.95.230.23:8790/ws`，连不上自动回退到云端备用 `wss://nightward-relay.app.workbuddy.host/ws?sharecode=KM6CWJUBBQ`；不需要同一 WiFi、不用端口映射或 cpolar。
- **同一 WiFi / 热点**：仍可「创建直连房间」→ 队友「刷新附近房间」点列表加入（或输入房主 IP）→ 大厅选章节 → 房主「统一开始夜班」。支持 2~4 人。
- 联机同步：位姿 10Hz（插值）、交互广播重放、中途加入全量快照、跨章跟随过场、惊吓/字幕广播；联机不写单人存档、暂停不冻结世界；房主离开回菜单。1.29.2 起非房主端中转闪断会在 30 秒内自动重连同一房间，复用席位凭据恢复原席位与进度，超时才结束联机；`--net-relay-url=` 可重复指定主/备地址。1.30 起大厅有房间配置版本：房主改开始章节或异象频率会清空所有人的准备，需按新版本重新准备才能开局。
- 自己搭中转：`cd tools/net/relay && PORT=8790 node server.js`（零依赖 Node，单端口 HTTP + 手写 WebSocket）；`node selftest.js 127.0.0.1 8790` 协议自测；游戏端用 `--net-relay-url=ws://地址:端口/ws` 或 `user://patch/relay.cfg`（`[relay] url=...`）覆盖默认中转地址。弱网验收：`NW_NETEM_ENABLE=1 NW_LATENCY_MS=150 NW_LOSS_PCT=3 node server.js` + `node netem_selftest.js`，配合 `tools/env_pass/run_net_stress.py` / `run_rejoin_test.py`。

## 最新内测包

- [回魂夜 1.28](Android/待上传/1.28/NightWard-1.28.apk) 沿用 [1.21](Android/待上传/1.21/NightWard-1.21.apk) 云端测试签名和包名 `com.nightward.huihunye.share.cloud`，与 1.20 独立安装。联机请全员使用同一版本。
- 蒲公英安装页：https://www.pgyer.com/ybblfxb-android
- 1.14 安装链接：https://www.pgyer.com/cc737fa05f1207c60b100be84ef3f99c
- 1.17 内测包：`Android/待上传/1.17/NightWard-1.17.apk`（蒲公英待上传）
- 1.18 内测包：`Android/待上传/1.18/NightWard-1.18.apk`（蒲公英待上传）
- 1.19 内测包：`Android/待上传/1.19/NightWard-1.19.apk`（蒲公英待上传）
- 1.20 内测包：`Android/待上传/1.20/NightWard-1.20.apk`（蒲公英 Build 6 已上传）
- 1.29.1 修订包：`Android/待上传/1.29.1/NightWard-1.29.1.apk`（code33，修复续玩卡关；`verify_release.py --cold` 全 PASS）
- 1.29.2 修订包：`Android/待上传/1.29.2/NightWard-1.29.2.apk`（code34，修复异地中转断线后的自动重连与席位恢复；蒲公英 Build 8 https://www.pgyer.com/89e9f2ffbc5bbc5a17c69652d822a665 ）
- 1.30 P1 内测包：`Android/待上传/1.30/NightWard-1.30.apk`（code35，26 皮肤握点/三档视野适配、队友动作、大厅房间配置版本与追逐出生点避让；蒲公英 Build 9 https://www.pgyer.com/287a4dfd30a4f76017b8717a3cb5dd45 ；GitHub Release v1.30 asset）
- 1.31 内测包：`Android/待上传/1.31/NightWard-1.31.apk`（code36，住院楼地图从 18×11 扩到 18×17，新增旧楼连廊、配液间/值班室/太平间与可选调查线；蒲公英 Build 10 https://www.pgyer.com/209c89904ed44ffc28110a6c8479c501 ；GitHub Release v1.31 asset https://github.com/shaomwmw-cell/XUE/releases/download/v1.31/NightWard-1.31.apk ）
- 自建中转：阿里云轻量 47.95.230.23，`/opt/nightward-relay` + systemd `nightward-relay.service`（PORT=8790），防火墙放行 TCP 8790；部署步骤见 `设计文档/联机方案-WebRTC-P2P打洞.md` §15
- 1.13 安装链接：https://www.pgyer.com/2650fbfe0005276c41bbcda5c3c4ebc8

## 许可

仅供学习与个人体验；素材版权归原作者所有（ambientCG、字体等见 `GodotProject/assets` 内说明）。
