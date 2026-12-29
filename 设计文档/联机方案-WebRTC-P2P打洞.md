# 《夜班病历 · 回魂夜》联机方案（二）：WebRTC P2P 打洞直连

> 本文是 [游戏设计文档](夜班病历-回魂夜_游戏设计文档.md) 第 6 节「联机设计」的补充篇。
> 适用范围：**异地好友 2–4 人联机，不租任何服务器**。
> 当前状态：**方案已做 M2 可行性实测，结果受阻（见 §12）**。项目现有 `GodotProject/scripts/net_session.gd` 已实现同 WiFi/热点的 ENet 房主直连（`host_direct` / `join_direct`）；本篇的 WebRTC 通道计划作为它的异地补充，共用同一套上层接口，但在换用带 WebRTC 模块的引擎构建（或 GDExtension 插件）之前无法落地。

---

## 1. 一句话原理

**房主手机当主机，客人手机当客户端；两台手机通过 WebRTC 打洞建立点对点（P2P）直连，之后位置、交互、游戏状态全部走手机到手机的加密数据通道，不经过任何云服务器中转。**

```
同 WiFi / 热点（已有）：  ENet 直连 1–10ms，零依赖
异地好友（本篇）：        WebRTC P2P 打洞 ≈ 30–80ms，不租服务器
打洞失败（少数网络）：    免费 TURN 中转兜底（≈100–200ms）或改开热点
```

---

## 2. 为什么能不用服务器

WebRTC 的三个部件各自解决一件事：

| 部件 | 作用 | 费用 |
|---|---|---|
| **ICE** | 收集双方所有可用网络路径（局域网 IP、公网映射 IP），尝试连通 | 协议自带，免费 |
| **STUN** | 询问公网 STUN 服务器“我的公网 IP:端口映射是什么”，用来打洞 | 用 Google / Cloudflare 等**免费公共 STUN**，0 元 |
| **DataChannel** | 打洞成功后，双方直连传输数据（DTLS 加密，类似 UDP 的可靠/不可靠可选） | 点对点，0 元 |

**唯一需要交换的是“连接信息”（SDP 描述 + ICE 候选地址）**——这就是**房间码 / 二维码**存在的原因：它只是用来把这点信息从房主传给客人，连上之后房间码就没用了，所有游戏数据都不经过任何服务器。

> 说明：如果走“手动交换邀请码/二维码”路线，连信令服务器都不需要；若为了让流程更自动，可以选 PeerJS 免费公共信令之类的**免费公共服务**，仍然不需要自己租服务器。两种都在下面给出。

---

## 3. 角色与架构（与 ENet 方案一致）

- **房主（Host）= 主机 + 玩家**：跑全部游戏逻辑——门禁状态、线索拾取、开关灯、寿衣人 AI、追逐判定、结局分支；每 100ms 广播状态。
- **客人（Client）**：只上传自己的输入（移动方向、交互请求、对话选择），接收状态后本地渲染。
- **适合人数**：2–4 人（1 个房主 + 最多 3 个客人）。手机热点/家庭 WiFi 同时 4 台设备很轻松。

```
        房主手机 (Host / 权威)
        ├─ 世界状态：门/灯/线索/惊吓/追逐/结局
        ├─ 收到客人 RPC → 校验 → 更新状态 → 广播
        └─ WebRTC DataChannel × N  ←→  客人手机 × N
```

---

## 4. 完整连接流程（两种交换方式）

### 4.1 方式 A：手动交换邀请码 / 二维码（纯零基础设施）

**适用**：不想依赖任何第三方服务；房主和客人都在微信/QQ 等聊天软件里。

1. **房主建房**
   - 创建 `RTCPeerConnection`（配好 STUN 列表），创建两条 `RTCDataChannel`（`pose` 不可靠、`reliable` 可靠，见 §5）。
   - 生成 Offer（SDP），等待 ICE 收集完成（或收集完后把候选地址内嵌进 SDP）。
   - 把 Offer 数据压缩、Base64 编码，包装成**房间码/二维码**（房间码 ≈ 1–2KB 文本，二维码容量不足时用短链文本或分段二维码；二维码里只放压缩后的 offer，SDP 通常 1–3KB，压缩到 700–1500 字节左右）。
   - 屏幕上显示：**邀请码（复制按钮）+ 二维码 + 房主昵称**。
2. **客人加入**
   - 输入/粘贴房主邀请码（或扫码），创建自己的 `RTCPeerConnection`，设置远端 Offer，生成 Answer。
   - 客人屏幕上生成**应答码（二维码）**。
3. **回传 Answer**
   - 客人把应答码发给房主（或房主扫客人的码）。
   - 房主粘贴/扫描应答码，设置远端 Answer。
4. **建立连接**
   - 双方 ICE 检查连通，状态变为 connected；DataChannel `open` 触发。
   - 互发一条 `hello`（昵称、版本号、角色）→ 进大厅 → 房主点「开始夜班」→ 各端进入游戏。

> 简化体验：把“复制邀请码、粘贴”做成两个大按钮；手机之间用“扫码”更快。若嫌三步麻烦，可改用方式 B。

### 4.2 方式 B：公共免费信令（房间号加入，推荐体验）

**仍然不租服务器**，只是借用一个免费的公共信令通道（例如 PeerJS 免费云信令、公共 MQTT/WebSocket 信令服务，或不需要人工传递的免费 STUN/TURN 配套信令）。房间号仅用于信令交换：

1. 房主建房 → 生成 6 位房间号，向免费信令登记“房间号 ↔ 房主 SDP/ICE”；屏幕显示 **房间号 + 二维码**。
2. 客人输入房间号/扫码 → 向信令取房主信息 → 生成 Answer 回信令 → 双方 ICE 打洞。
3. 连接建立后，信令连接可以关闭，游戏全程走 P2P。

**注意**：免费公共信令可能有速率限制/偶发不可用。设计上把信令做成可选（可配置 URL/开关）；信令挂了仍可用方式 A 或热点兜底。

### 4.3 现有 ENet 直连的关系

- **同一 WiFi/热点**：优先用现有 `net_session.gd` 的 `host_direct()` / `join_direct()`（ENet 端口 9000），延迟最低、最稳。
- **异地**：走本篇 WebRTC 打洞。两者对上层暴露同一组接口：`send_pose / send_interact / send_event / start_game / close`，主程序与 `chapter1_world.gd` 不需要区分底层传输。
- 建议菜单里显示三种入口：
  1. 「同一 WiFi / 热点直连」（现有）
  2. 「异地联机（WebRTC 打洞）」
  3. 房间号加入（可选，需公共信令）

---

## 5. 数据通道与同步协议

### 5.1 两条 DataChannel

| 通道 | 创建参数 | 用途 | 频率 |
|---|---|---|---|
| **pose**（位置/朝向） | `ordered: false, maxRetransmits: 0`（不可靠、不重传，UDP 语义） | 位置、yaw、pitch、手电开关、蹲下状态、小步/手臂动作 | 10–15Hz，每包 <100 字节 |
| **reliable**（可靠） | 默认（ordered + 重传） | 交互请求、门开/关、灯开关、线索拾取、惊吓触发、追逐状态、冷柜救人、开始/结束、结局选择、聊天/字幕 | 事件驱动 |

**为什么这样分**：位置包丢一个无所谓，下一帧立刻覆盖，永远不会堆积延迟；关键事件必须准确送达，走可靠通道。

### 5.2 消息格式（建议）

用紧凑二进制或小 JSON（推荐二进制前 1 字节消息类型）：

| 类型 | 发送方 | 内容 |
|---|---|---|
| `POSE` | 所有人 | `[type][seq u16][x f32][y f32][z f32][yaw f32][pitch f32][flags u8]`（不可靠） |
| `INTERACT` | 客人→房主 | `[type][seq][player_pos xyz][look_dir xyz][entity_id]`，房主校验距离与视线后在权威世界执行并广播结果 |
| `STATE` | 房主→所有 | `[type][门位mask][灯状态][已拾取线索bitmask][当前章节点][惊吓/追逐状态]`（关键变化时即发；新加入者连接后全量发一次） |
| `EVENT` | 房主/所有人 | 字幕、惊吓触发、线索文档标题/正文、章节完成 |
| `START` / `GO` | 房主 | 开始夜班、角色分配、重生点 |
| `PING` / `PONG` | 双方 | 测延迟显示在 HUD（可选） |

### 5.3 同步哪些内容

- 玩家位姿（每端只发自己的，由房主转发给其他客人，或全互联——2–4 人建议**星型经房主转发**，便于权限控制与 NAT 简化，代价是额外一跳）。
  - 注：星型经房主 = 客人只跟房主建立 DataChannel；客人之间的数据由房主转发。这样 N 个客人只需要 N 条连接，管理简单、延迟增加约 30–80ms（一般可接受）；若要最低延迟，可让客人与客人全互联（Mesh），但需要额外的信令交换。**首版建议星型**。
- 世界状态：门开合、灯开关、物品拾取/线索阅读、电闸/保险丝进度、惊吓事件（各端播放同一表现）、寿衣人位置与追击目标、被抓进冷柜/救援进度、结局投票/抉择。
- 确定性世界：现有 `chapter1_world.gd` 场景由确定性代码生成，各端构建结果一致；只需同步“谁做了什么”的事件（现有 `net_session.gd` 的 `net_interact` 广播思路已如此）。新加交互必须保证可重复执行且幂等（同一 id 不会被重复拾取）。

### 5.4 角色与门禁分工（沿用设计文档）

2–4 人身份：**医生 / 护士 / 保安 / 护工**，各持不同门禁卡：医生开手术室/医生办公室；护士开药房/治疗室/长明灯室；保安开值班室/配电室/后廊铁门/太平间货梯；护工开治疗室药柜/冷柜编号柜。
- 客人看到的门禁提示与房主权威校验一致；越权请求被房主拒绝。
- 被寿衣人抓到的队友被关进编号冰柜，其他人找对编号柜才能救出；房主统一计时与判定。
- 中途掉线：本局继续，重连后房主发全量 `STATE` 快照即可恢复；房主退出则本局结束（可后做主机迁移）。

---

## 6. 延迟与带宽预期

| 连接情况 | 延迟 | 说明 |
|---|---|---|
| 同一 WiFi / 热点 | **1–10ms** | 走现有 ENet 直连即可 |
| 异地 P2P 打洞成功 | **30–80ms** | 跨省/跨运营商 50–90ms，同省 15–60ms |
| 打洞失败 → TURN 中转 | **100–200ms** | 兜底方案 |
| 跨运营商 + 远距离 | 50–90ms | 可玩 |

- 每客人上行约 10 包/s × 100B ≈ 1KB/s；4 人房总带宽 < 20KB/s，手机流量毫无压力。
- 对本游戏（探索/解密/轻度追逐，非竞技射击）完全够用；10Hz 位置同步在接收端做 100ms 插值即可顺滑。

---

## 7. 失败处理与兜底（必须设计好）

1. **打洞失败（对称型 NAT，常见于部分校园网/公司网/4G 双重 NAT）**
   - ICE 状态长时间停在 checking → 自动准备兜底提示：“切换为 TURN 中转”或“一人开热点变回局域网直连”。免费 TURN 可用 Metered 免费额度、OpenRelay 等；也可让一方开热点。
2. **连接超时**：邀请码/应答码交换后 15–20 秒未 connected，显示“连接超时，请确认双方网络/重新生成邀请码”。
3. **信令不可用（方式 B）**：回退方式 A（手动邀请码）或热点直连。
4. **WiFi ↔ 蜂窝切换 / 息屏断线**：移动端切网通常导致 ICE 重协商或断线，需监听 DataChannel 状态，断线后提示重连并允许房主重发快照。
5. **WebRTC 在目标平台的支持**：
   - Godot 4.3 内置 `WebRTCPeerConnection` / `WebRTCDataChannel`（桌面/Web 正常）。**Android/iOS 导出模板对 WebRTC 的支持需实测**：若官方导出模板不支持，需引入 WebRTC 原生插件（如 godot-webrtc-native / 平台原生库）或改用原生插件桥接。
   - Android 需 `INTERNET` 权限（以及部分系统需要网络状态权限）；iOS 需网络权限声明。
   - 若移动端 WebRTC 一时接不上，先保证「同一 WiFi/热点 ENet 直连」可用，异地联机作为增强项。
6. **防火墙**：STUN 用 UDP 3478/19302 等；家庭路由器默认允许出站 UDP。校园网若封 UDP，直接退回热点。

---

## 8. 界面/交互设计（手机横屏）

### 房主
- 菜单 →「多人联机」→「异地联机（WebRTC 打洞）」→ 点击「创建房间」：
  - 显示：**房间码/邀请码（可复制）**、二维码、本机版本号、连接状态（等待客人 / 已连接 N/4）。
  - 客人连上后显示成员列表（昵称 + 角色）。
  - 房主可点「开始夜班」，至少 1 名客人连上后启用。
- 可切换/查看「同一 WiFi 直连（本机 IP）」。

### 客人
- 「加入」→ 输入邀请码/扫二维码 → 生成应答码给房主 → 等待连接成功 → 显示房间成员 → 等待房主开始。
- 连接中/失败都有大字提示和“重试/改开热点”的引导按钮。

### 联机中 HUD
- 左上角：房间人数、延迟（PING ms）。
- 队友头顶名字/角色标识（可选）；语音可用外部语音软件，游戏内最简可用文字快捷语（可选）。
- 掉线/被关冰柜时清晰提示。

---

## 9. Godot 4.3 实现要点（伪代码/清单）

> 仅示意，API 名称以 Godot 4.3 文档为准；实现前先做最小 Demo 验证。

```gdscript
# 房主
var pc := WebRTCPeerConnection.new()
pc.initialize({"iceServers": [
    {"urls": ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302", "stun:stun.cloudflare.com:3478"]}
]})
var pose_ch := pc.create_data_channel("pose", {"ordered": false, "maxRetransmits": 0})
var rel_ch  := pc.create_data_channel("reliable", {})
pc.create_offer()
# 等 session_description_created(type, sdp) 和 ice_candidate_created(media, index, name) 收集完
# 把 SDP + ICE 候选压缩编码为邀请码/二维码

# 客人
var pc2 := WebRTCPeerConnection.new()
pc2.initialize({"iceServers": [...]})
pc2.set_remote_description("offer", offer_sdp)
pc2.create_answer()
# 等 answer SDP + ICE 收集完 → 应答码
# 房主 set_remote_description("answer", answer_sdp)

# 两端各自把对方 ICE 候选加入 add_ice_candidate(media, index, name)
# 监听 data_channel_received(channel) / channel 的 open / 数据到达
# 每帧调用 pc.poll()（在 _process 中）
```

**实现清单**
- [ ] 公共 STUN 配置（Google + Cloudflare 双保险）
- [ ] 手动交换（方式 A）：邀请码/应答码生成、复制、二维码编解码（可用 Godot QR 插件或自行生成 PNG）
- [ ] 或方式 B：免费公共信令接入（可配置、可关闭）
- [ ] 双 DataChannel：pose 不可靠 / reliable 可靠
- [ ] 星型转发：客人 ↔ 房主 ↔ 其他客人
- [ ] 与现有 `net_session.gd` 统一接口（`send_pose / send_interact / send_event / start_game`），主程序无感切换
- [ ] 全量 `STATE` 快照 + 增量事件
- [ ] 连接状态 UI、延迟显示、超时/失败兜底文案
- [ ] Android 导出实测 WebRTC（不支持则准备插件/退路）

---

## 10. 验收标准（测试清单）

1. 两台手机在同一路由器 WiFi 下：用 ENet 直连路径进入同一门诊楼，可互相看到队友移动、开门同步、灯泡开关同步、线索拾取同步。
2. 两台手机在**不同网络**（如一个 WiFi + 一个 4G/5G）：用 WebRTC 打洞成功建立房间，延迟显示在 30–100ms 内；走完序章（拿挂号簿→拿卡→开后廊铁门→同步显示序章完成）。
3. 至少 3 人房：A 开门、B 看到门已开；A 拾取病历、B 的该物品消失；任何人开灯，全员灯亮。
4. 中途一个客人退出/重连：其余人不受影响，重连后状态恢复。
5. 对称 NAT 环境：出现兜底提示，切到热点直连可继续玩。
6. 无服务器验证：断开互联网（仅保留热点/局域网）仍能完成第 1 条（这是 ENet 直连路径）；WebRTC 需要 STUN 仅用于发现地址，连上后不再依赖信令。

---

## 11. 待办与里程碑（建议）

| 阶段 | 内容 | 状态 |
|---|---|---|
| M1 | 同一 WiFi/热点 ENet 房主直连（`host_direct/join_direct`）跑通并接入游戏 | 已有代码基础，需联调验收 |
| M2 | WebRTC 最小 Demo：两台电脑/手机出邀请码+应答码，打通 DataChannel | **受阻（12-28 实测：引擎与安卓模板均未编入 WebRTC 原生实现，见 §12）** |
| M3 | 接入游戏同步（pose/interact/event/state），4 人房验收 | 待做 |
| M4 | 免费公共信令（房间号加入）或二维码扫码体验优化 | 待做 |
| M5 | TURN 兜底 + 断线重连 + 移动端真机测试 | 待做 |
| M6 | 多结局的多人投票/抉择同步 | 待做（依赖终章） |

---

## 12. M2 实测记录（2026-12-28）

**目的**：按 §11 的 M1→M2 顺序，先在本机验证 Godot 4.3 能否创建 `WebRTCPeerConnection` 并在同进程两个 peer 之间完成握手 + DataChannel 收发。

**探针**：`tools/net/webrtc_probe.gd`（同进程建两个 peer，用内存队列互换 `session_description_created` 的 SDP；日志 `tools/net/webrtc_probe.log`），另有 `tools/net/webrtc_classes.gd` 枚举引擎类。

**结果（全部为实测输出）**

| 检查项 | 结果 |
|---|---|
| `ClassDB` 中的 WebRTC 类 | 只有 `WebRTCPeerConnection` / `WebRTCPeerConnectionExtension`、`WebRTCDataChannel` / `Extension`、`WebRTCMultiplayerPeer` |
| `WebRTCPeerConnection.new()` 实际类型 | `WebRTCPeerConnectionExtension`，`_initialize / _create_data_channel / _create_offer / _poll` 等虚方法全部报 “must be overridden” |
| 可执行文件 `tools/Godot_v4.3-stable_win64*.exe` 检索 `WebRTCPeerConnectionNative` / `libdatachannel` | 0 命中（`tools/droid/engine/` 同版本同样为 0） |
| 安卓导出模板 `tools/droid/android_release.apk` 的 `libgodot_android.so` 检索同上符号 | 0 命中 |
| 握手 / 收发 | 连接状态始终为 0（DISCONNECTED），`create_data_channel` 返回 null，无法进入 M2 |

**结论**：当前项目使用的 Godot 4.3 官方 Windows 构建与 Android 导出模板都**没有编入 WebRTC 原生模块**（libdatachannel）。M2 无法在本机引擎上验证，原因不在游戏代码。

**另外**：Godot 4.3 的 WebRTC 是 non-trickle 风格——候选地址并入 `session_description_created` 给出的 SDP，没有 `candidate_created` 信号；换用带模块的构建后，探针脚本可直接复用（已按此写法实现）。

**后续三选一（对应优化清单 P2-7）**

1. 换用/自编译带 `webrtc` 模块的 Godot 4.3（含 Android 模板），复跑 `webrtc_probe.gd`；
2. 接 WebRTC 的 GDExtension 插件，不改引擎；
3. 关闭该方向，保留现有 ENet 热点 / 局域网直连（`net_session.gd`），异地联机不投入。

**与现有 ENet 实现的关系**：`net_session.gd`（ENet 直连、6 位房间号）与本探针解耦，未受任何改动影响；回归 `net_logic_test` 仍为 `NET_LOGIC PASS FAILURES=0`。

---

*文档完。相关：主设计文档 §6「联机设计」；现有实现 `GodotProject/scripts/net_session.gd`（ENet 直连与房间号服务）。*
