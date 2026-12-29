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
| M1 | 同一 WiFi/热点 ENet 房主直连（`host_direct/join_direct`）跑通并接入游戏 | ✅ 1.15（含 UDP 附近房间发现、大厅选章、联机边界） |
| M2 | WebRTC 最小 Demo：两台电脑/手机出邀请码+应答码，打通 DataChannel | **受阻（12-28 实测：引擎与安卓模板均未编入 WebRTC 原生实现，见 §12）** |
| M3 | 接入游戏同步（pose/interact/event/state），4 人房验收 | ✅ 1.15（2 人 + 中途加入 e2e 全过；4 人房未实测） |
| M4 | 免费公共信令（房间号加入）或二维码扫码体验优化 | 部分：局域网 UDP 自动发现已完成（1.15）；公共信令/二维码未做 |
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

---

## 13. 1.15 联机可玩版落地记录（2026-12-29）

WebRTC 按 §12 结论暂缓（换引擎/GDExtension 是另一个量级的改动），先把现有 ENet 直连做成「同一 WiFi / 热点下能一起玩通」的完整版，异地留给端口映射 / 虚拟局域网（不改代码即可用）。

### 13.1 这一版做了什么

- **附近房间自动发现（`net_session.gd`）**：房主「创建直连房间」后每秒 UDP 广播 `{"nw":1,addr,port,ch,n,v}` 到 `255.255.255.255:9001`（同时发 `127.0.0.1` 便于同机自测）。客端点「刷新附近房间」绑定 9001 监听约 2.4 秒，列表显示「加入 IP · N 人 · 章节」，点一下即 `join_direct`。免去手机手打 IP；手输 `IP` / `IP:端口` 与 6 位房间号（8787 服务）入口保留。
- **大厅选章节**：房主在「夜班值班室」点「开始章节（点击切换）」在 序章·门诊楼 / 第一章·住院楼 间切换，`net.selected_chapter` 随 `net_start(ch)` 一起下发，全员同章开局。
- **中途加入 / 状态对齐**：房主在游戏中收到新连接 → `_peer_in` 调 `on_peer_join` → `_net_peer_join` 把 `_world_snapshot()`（版本、章节、位置、线索板、`export_state`：flags/collected/journal/doors/taken/lights/med_step/药屉/fx_done/查房异常、时钟）用 `rpc_id net_state` 发给新人（去掉 pos/yaw/pitch 让其落出生点）。新人收到 `_net_state` → 已在同章则 `import_state` 原地对齐；否则直接走 `_enter_with_loading(ch, data)` 加载页落到房主所在章节。房主正在加载页时先记入 `_net_pending_join`，加载完 `_net_after_enter` 补发；新人正在加载页时先进 `_net_pending_state` 缓冲。
- **跨章同步**：序章开后廊铁门由房主裁决 —— `_on_clear` 开头 `if 联机 and 不是房主: return`（防止队友本地重放交互时各自切章）；房主切章前 `send_event("chapter","1")`，队友 `_net_follow_chapter` 走同样的 1.0s+1.4s 过场过加载页进住院楼、线索板与时钟照旧带入；第一章通关广播 `chapter`→"done"，队友 `_net_show_done` 同显结算页。`exit`/换章都带 `_transitioning` 防重入。
- **事件与字幕广播**：`send_event("scare", msg)`（`_on_scare` 本地触发时发，远端只显示字幕不吃二次惊吓）、`send_event("subtitle", text)`（观察旁白 `_on_observe` 仅非远端触发时发、旁白 `_play_narration` 播完后发）、`send_event("leave", my_id)`（离房通知）。进度类环境恐怖（查房异常激活/灯闪/掉落）仍由确定性世界在两端各自重放（`_after_progress` 由交互事件驱动），实测两端 `anomalies.active` 一致。
- **联机边界**：联机中 `_save_now` 直接返回（不污染单人存档，`_net_host_left` 走 `back_to_menu(false)`）；`_pause` 在联机中不冻结世界（只收本地输入）；`back_to_menu` 发 `leave` + `close` 并清远端替身；`server_disconnected` → `_server_gone` → `_net_host_left` 提示并回菜单；游戏中有人进出不再弹大厅（只在菜单且未加载时显示大厅），大厅只在大厅阶段出现。
- **远端队友**：10Hz 位姿改 12~14 倍率的插值跟随（首帧或 >8m 瞬移直接落位），手电开合同步；河里仍是程序化胶囊+头+手电。
- **顺手修掉的旧缺陷**：`night_access.gd` 的滑动门（挂号处 / 药房 / 后廊 / 值班室）在 `tick` 里滑开完成后没有任何回调 → 这些门永远不会触发 `_after_progress`，1.13 设计的开门旁白（`c0_west_open/c0_rx_open/c0_duty_open/c0_gate_open`）与门口查房异常队列（`anom_west/rx`）实际从未触发。现 `access.on_opened = Callable(self,"_after_progress")`，滑开完成时回报。
- **CLI 便利参数**：`--net-direct-host` / `--net-direct-join <addr>`（与已有 `--net-host/--net-join <房间号>` 并存）。

### 13.2 现在怎么联机（1.15+）

- **同一 WiFi / 热点**：两台设备都装 1.15+ → 菜单「多人联机 · 直连」→ 房主点「创建直连房间」→ 另一端点「刷新附近房间」后点列表加入（或直接输房主 IP，如 `192.168.1.23`）→ 房主在大厅选章节，点「统一开始夜班」。支持 2~4 人（上限 4）。
- **异地**：房主用 cpolar（`cpolar tcp 9000`）、路由器端口映射或花生壳把 TCP 9000 映射到公网，客端在「直连加入」填 `公网域名:端口`（例 `xxxx.cpolar.cn:12345`）；或者两台设备都装 Tailscale / ZeroTier 组虚拟局域网，当同一 WiFi 用（可被「附近房间」发现）。免费穿透延迟较高、端口可能变，适合 2 人试玩。
- 注意：两端版本号必须一致（`net_session._local_version`）；同一台电脑同时开多个实例做测试时用 `--net-direct-host` / `--net-direct-join 127.0.0.1`。

### 13.3 验收（详见 `tools/env_pass/opt_21/验证.txt`）

- `net_e2e.gd` 三进程真实 ENet 回环（房主 / 队友 / 迟到者）：连接 → 统一开局（序章）→ 取钥匙 + 开门（门开完成回调触发旁白+查房异常）→ 两端异常一致 → 切到第一章（队友跟随过加载页）→ 交班本进度同步 → 队友退出 → 迟到者中途加入直接落到第一章并带护士交班本进度与 2 条线索板 → 全程 PASS；`lan_scan_test.gd` 验证 UDP 广播可被发现、关房后消失。
- 回归：`net_logic_test`、`test_19`、`test_20`、`clear_test`、`test_18`、`test_A`、`test_B`、`test_C1`、`test_C1_main`、`scare`、`face_points`、`visual_pc`（无头）与 `save_restore`×2、`mobile_ui`、`touch_v2`、`test_17`、`C1_begin`（窗口）全部 FAILURES=0。
- 1.15 模拟器冷升级 PASS（见 `tools/droid/crashfix/release/v18/`），APK `Android/Share/1.15/NightWard-1.15.apk`（code 18，72,663,895 B，sha256 `a0bc50ef…`）。

### 13.4 尚未做

- WebRTC P2P 打洞（§12 引擎无模块）；公共信令/房间号服务（8787 仍需电脑跑 `patch/server.py`）；断线重连；队友名字、语音、表情；4 人房满载实测；真机双机实测；跨平台（PC↔手机已同一 ENet 协议，模拟器/真机未实测）。

## 14. 1.16 异地联机落地：WebSocket 中转 + 6 位房间号（2026-12-29）

> 结论：WebRTC 在本引擎不可用（§12），ENet 又无法打洞/端口映射；1.16 改走「公网中转」路线 —— 房主与队友都只**向外**连一台轻量中转服务（WorkBuddy 托管发布的 Node 单端口服务），不需要同一 WiFi、不用路由器映射、不依赖谁家电脑常开。

### 14.1 架构

```
房主(PC/手机) ──wss──▶ ┌────────────────────────────┐ ◀──wss── 队友(手机/PC)
                       │ tools/net/relay/server.js   │
                       │ 零依赖 Node：HTTP 健康检查 + │
                       │ WebSocket 房间（≤4 人）      │
                       └────────────────────────────┘
```

- **服务端** `tools/net/relay/server.js`（零依赖、单端口读 `PORT`、绑 `0.0.0.0`）：
  - `GET /` 或 `/health` → `{ok,service:"nightward-relay",rooms,clients,uptime}`。
  - WebSocket 任意路径（推荐 `/ws`）：手写 RFC6455 握手/分帧/掩码/分片/控制帧，256KB 帧上限，20s 服务端 ping、75s 无活动断开。
  - 房间协议（JSON 文本帧）：`create{v}` → `created{code,id,members}`（房主 id=1）；`join{code,v}` → `joined{code,id,members}` 并向同房其他人广播 `members{joined}`；`msg{d,to?}` → 默认广播给房间内其他人，带 `to` 只发指定 id；`left{id,members}`；房主离开 / `close_room` → 其余人收 `host_left` 并解散；`err{msg}`（房间不存在 / 已满 / 版本不一致）；`ping`/`pong`。
  - 版本校验：房主与加入者 `v>0` 且不等 → 拒绝；PC 开发机可用 `--net-version=N` 对齐（默认读 `user://patch/version.cfg`，可能残留旧热更版本号）。
  - 房间只在内存，随机 6 位码（100000~999999），上限 4 人。
- **客户端** `net_session.gd` 新增 `mode="relay"`：
  - `host_relay()` / `join_relay(code)` → `WebSocketPeer.connect_to_url(DEFAULT_RELAY)`，连上后发 create/join；`_tick_relay()` 在 `_process` 里 poll / 连接超时 12s / 心跳 8s 一次 ping / 收包派发。
  - 地址解析 `_relay_url()` 优先级：`--net-relay-url=<url>` > `user://patch/relay.cfg [relay] url` > `res://relay_server.cfg` > `DEFAULT_RELAY`。
  - 收发：`send_interact / send_pose / send_event / start_game / send_cmd / send_state_to` 在 relay 模式改走 `_relay_send([...])`（中转广播即全员可达，房主不再二次转发）；收到 `msg` → `_relay_dispatch()` 还原成 `on_pose / on_interact / on_event / on_cmd / on_state` 回调，主程序与章节脚本无改动。
  - 成员与回调：`_relay_ids` 维护成员表（`_members()` 在 relay 模式用它）；加入 → 房主 `on_peer_join(id)`（中途加入快照逻辑照旧）；离开 → `on_pose(id,…,remove=true)` + 成员刷新；房主离开 → `on_host_left`（回菜单不存档）；与中转断开 / 连接失败走 `[NET] relay ...` 日志与 `room_status` 提示。
  - **公开地址**：`DEFAULT_RELAY = "wss://nightward-relay.app.workbuddy.host/ws?sharecode=KM6CWJUBBQ"`（平台分享链接需带 `sharecode`，WS 同样带上；不带时平台返回 HTML 门户页）。
- **联机面板** `_multiplayer_ui()` 重排：① 异地联机（6 位房间号输入 + 加入房间 / 创建异地房间，数字键盘）；② 同一 WiFi 直连（创建直连房间 / 刷新附近房间 / 两行扫描结果 / IP 直连输入）；底部 开始夜班 / 返回主菜单。主菜单按钮改名「多人联机 · 合作」，大厅文案区分 relay / 直连。CLI 新增 `--net-relay-host` / `--net-relay-join <code>`。

### 14.2 现在怎么联机（1.16+）

- **异地（推荐，跨网络 / 手机流量均可）**：房主「多人联机 · 合作」→「创建异地房间」→ 大厅显示 6 位房间号 → 朋友输入房间号点「加入房间」→ 房主选章节 →「统一开始夜班」（2~4 人）。
- **同一 WiFi / 热点**：仍可「创建直连房间」→ 另一端「刷新附近房间」点列表加入，或 IP 直连（不过互联网，延迟更低）。
- 两端版本不一致会被中转拒绝并提示「版本不一致（房主 X / 你 Y）」。

### 14.3 部署

- 目录 `tools/net/relay/`（`server.js`、`package.json`、`selftest.js`）；`workbuddy_sites_deploy` 发布（Node，`installCmd:""`，`startCmd:"node server.js"`，appName「回魂夜联机中转」，domainPrefix `nightward-relay`）。
- 分享链接 `https://nightward-relay.app.workbuddy.host/?sharecode=KM6CWJUBBQ`；健康检查需带 sharecode：`https://nightward-relay.app.workbuddy.host/health?sharecode=KM6CWJUBBQ`。
- 重新发布（更新中转代码）后 sharecode 可能变化：以新 shareLink 为准更新 `DEFAULT_RELAY` 并重编 APK，或让用户用 `user://patch/relay.cfg` 覆盖地址。
- 本机跑：`cd tools/net/relay && PORT=8790 node server.js`；协议自测 `node selftest.js 127.0.0.1 8790`。

### 14.4 验收

- `node selftest.js`：13 PASS（create / join / 广播 / 单发 / 离开 / 房主离开 / 错误房间 / 版本不一致）。
- `tools/env_pass/opt_22/net_relay_e2e.gd` + `run_relay_e2e.py`：三个无头进程（host / client / late）经**公网中转**跑与 1.15 相同的端到端断言，全部 FAILURES=0（本地中转与公网中转各跑一遍）。
- 模拟器：`verify_release.py --code 19 --label 1.16 --cold` PASS；PC 房主 + 模拟器 1.16 APK 客端经公网中转实测（输入房间号加入 → 统一开局 → 位姿/交互同步），记录见 `tools/env_pass/opt_22/验证.txt`。
- 模拟器 DNS：`emu.ps1` 增加 `-dns-server 223.5.5.5,8.8.8.8`（宿主默认 DNS 拒绝查询时模拟器解析不了域名），并修掉 `$ErrorActionPreference='Stop'` 导致 boot 轮询提前抛错退出的问题。

### 14.5 尚未做

- 断线重连（中转断开目前直接结束会话）、房主迁移；4 人满载与真机双机/真异地实测；语音；托管沙箱若长时间无流量休眠，首次连接可能慢（客户端 12s 超时）。

---

## 15. 1.17 自购轻量云做主中转 + 云端备用自动回退（2026-12-29）

> 动机：WorkBuddy 托管的中转与应用账号绑定，换账号/删应用就失效；用户自购阿里云轻量（47.95.230.23:8790）部署同一份 `server.js`，让游戏优先走自己的服务器、连不上再自动回退到云端备用。

### 15.1 服务器侧（阿里云轻量，CentOS 8.3，1C1G，公网 47.95.230.23）

- 文件：`/opt/nightward-relay/{server.js,package.json,selftest.js}`（与仓库 `tools/net/relay/` 完全一致）。
- 常驻：`/etc/systemd/system/nightward-relay.service` → `PORT=8790 /usr/local/bin/node /opt/nightward-relay/server.js`，`Restart=always`、`WantedBy=multi-user.target`。
- 防火墙：阿里云控制台 → 轻量应用服务器 → 安全 → 防火墙 → 添加规则 TCP `8790`，源 `0.0.0.0/0`（实测添加后外部 `/health` 返回 200）。
- 验证：本机 `node selftest.js 127.0.0.1 8790` 13 PASS；外部 `http://47.95.230.23:8790/health` 200；三进程 `run_relay_e2e.py ws://47.95.230.23:8790/ws` 全 PASS。
- 明文 `ws://`：不走域名/80/443，无需备案，也不用证书；4 人 10Hz 位姿对延迟不敏感（同省 20~40ms）。

### 15.2 客户端双中转（`net_session.gd`）

- `DEFAULT_RELAY = "ws://47.95.230.23:8790/ws"`（主），`BACKUP_RELAY = "wss://nightward-relay.app.workbuddy.host/ws?sharecode=KM6CWJUBBQ"`（备）。
- `_relay_urls()` 按优先级返回候选：显式覆盖（`--net-relay-url=` / `user://patch/relay.cfg` / `res://relay_server.cfg`）只给一个；否则 `[主, 备]`。
- `_relay_open()` → `_relay_try()` 连当前候选；连接失败（`connect_to_url` 报错）、12s 连接超时、未激活即 `STATE_CLOSED` 时 `_relay_next()` 依次回退，日志 `[NET] relay fallback -> ...`。
- **一致顺序保证同房**：两端都按「主→备」尝试，只要主服务器可用就都落在主上；主不可用时都落到备上。已建房/已加入（`active=true`）后再断开不回退，直接结束会话（避免换服后房间丢失）。
- 注意：若主服务器在线但房间里没有对方（例如一方此前已回退到备），不会跨服务器补连，重启房间即可。

### 15.3 验收（1.17 / code20）

- `diag_fallback.gd`：主地址故意指向 `ws://127.0.0.1:1/ws` → 12s 超时 → `fallback -> 云端 wss` → 成功建房（`FALLBACK active=true`）。
- `run_relay_e2e.py ws://47.95.230.23:8790/ws`：host/client/late 三进程 27 项断言全 PASS。
- 模拟器：`verify_release.py --code 20 --label 1.17 --cold` PASS；`sim_net_live.py`（默认主地址、无 `--net-relay-url`）：PC 房主 + 模拟器 1.17 APK 经自购服务器联机实测通过（见 `tools/env_pass/opt_22/验证.txt`）。

---

*文档完。相关：主设计文档 §6「联机设计」；现有实现 `GodotProject/scripts/net_session.gd`（ENet 直连 + WebSocket 中转 + 主备回退）与 `tools/net/relay/server.js`（中转服务）。*
