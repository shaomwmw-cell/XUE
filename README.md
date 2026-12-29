# 夜班病历 · 回魂夜

第一人称中式恐怖解谜游戏（Godot 4.3，横屏手游 / PC 双端）。

凌晨三点，你被临时叫去顶一个夜班：整栋旧医院只剩你、一支手电和一班没写完的病历。

- **序章 · 门诊楼**：导诊台取挂号处钥匙 → 挂号处旧挂号簿 → 药房钥匙 → 按配药单（茯苓→柴胡→甘草→半夏）拉开药柜四屉 → 值班室门禁卡 → 后廊铁门。
- **第一章 · 住院楼**：护士站交班本 → 307 病房钥匙 → 床头柜值班钥匙 → 走廊东端后廊铁门。
- 序章通关后自动经过加载页进入第一章（线索板与时钟延续），无需重开。
- 夜班状态：手电有电量（开着耗、关着回充、低电抽搐）、奔跑有体力、暗处会心跳加快（暗角+镜头微晃）；线索推进后走廊里会悄悄多出“不对劲”的东西，走近对准可上报。

## 仓库里有什么

| 路径 | 说明 |
|---|---|
| `GodotProject/` | 主工程：`project.godot`、脚本（`scripts/`）、场景（`scenes/`）与运行资源（`assets/`） |
| [Android/待上传/1.21/NightWard-1.21.apk](Android/待上传/1.21/NightWard-1.21.apk) | 最新内测包（versionCode 24，ARM64，89.0 MiB），改进联机角色朝向、动作与外观，加入同步惊吓、主菜单优化和两条调查支线 |
| `设计文档/` | 游戏设计文档、优化清单、联机方案、安装页文案 |
| `tools/droid/` | 出包脚本 `stage.py`、`share_export/build_release.py`、手机工程入口场景与脚本 |
| `tools/net/relay/` | 异地联机中转服务 `server.js`（零依赖 Node，WebSocket 房间 + 健康检查）与协议自测 `selftest.js` |
| `tools/env_pass/clear_test.gd` | 无头冒烟测试入口 |

## 怎么跑

1. 安装 Godot 4.3（标准版）。
2. 用 Godot 打开 `GodotProject/project.godot`，首次会导入资源，然后 F5 运行。
3. 电脑端：WASD 移动、鼠标转视角、Shift 奔跑、Ctrl 蹲、E 调查、F 手电、Tab 门诊档案。
4. 手机端：左半屏摇杆移动（推到底奔跑）、右半屏滑动转视角、右下按钮调查/手电；右上有蹲/跳。
5. 人物（1.18 起，1.19 固定第一人称）：主菜单右下「值班人员」→ 转台预览 + 分类卡片选择外观（6 类 26 位），确认即写入 `user://character.cfg`。游戏固定第一人称（无第三人称）：第一人称始终是持手电的手，带头骨的模型低头可见自己的身体，联机时队友会看到你选的人物。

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
- 联机同步：位姿 10Hz（插值）、交互广播重放、中途加入全量快照、跨章跟随过场、惊吓/字幕广播；联机不写单人存档、暂停不冻结世界；房主离开/中转断开回菜单。
- 自己搭中转：`cd tools/net/relay && PORT=8790 node server.js`（零依赖 Node，单端口 HTTP + 手写 WebSocket）；`node selftest.js 127.0.0.1 8790` 协议自测；游戏端用 `--net-relay-url=ws://地址:端口/ws` 或 `user://patch/relay.cfg`（`[relay] url=...`）覆盖默认中转地址。

## 最新内测包

- [回魂夜 1.21](Android/待上传/1.21/NightWard-1.21.apk) 使用独立测试签名和包名 `com.nightward.huihunye.share.cloud`，可与 1.20 同时安装，两个版本各自保存进度。联机时请全员使用 1.21。
- 蒲公英安装页：https://www.pgyer.com/ybblfxb-android
- 1.14 安装链接：https://www.pgyer.com/cc737fa05f1207c60b100be84ef3f99c
- 1.17 内测包：`Android/待上传/1.17/NightWard-1.17.apk`（蒲公英待上传）
- 1.18 内测包：`Android/待上传/1.18/NightWard-1.18.apk`（蒲公英待上传）
- 1.19 内测包：`Android/待上传/1.19/NightWard-1.19.apk`（蒲公英待上传）
- 1.20 内测包：`Android/待上传/1.20/NightWard-1.20.apk`（蒲公英待上传）
- 自建中转：阿里云轻量 47.95.230.23，`/opt/nightward-relay` + systemd `nightward-relay.service`（PORT=8790），防火墙放行 TCP 8790；部署步骤见 `设计文档/联机方案-WebRTC-P2P打洞.md` §15
- 1.13 安装链接：https://www.pgyer.com/2650fbfe0005276c41bbcda5c3c4ebc8

## 许可

仅供学习与个人体验；素材版权归原作者所有（ambientCG、字体等见 `GodotProject/assets` 内说明）。
