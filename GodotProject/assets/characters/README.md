# assets/characters — 可选值班人员模型（1.18）

主菜单「值班人员」页的可选人物。花名册与朝向 / 缩放校准值在 `scripts/character_roster.gd`，
资源由 `tools/chars/build_assets.py` 从 `tools/chars/raw/` 的原始下载压缩生成（贴图 ≤512、GLB 只保留 7 个动作、FBX 贴图转 512 JPEG/PNG）。

| 目录 | 来源 | 许可 | 说明 |
|---|---|---|---|
| `shino/` | VRoid 官方样例 Sendagaya Shino（`Chengyunlai/komorebi`） | CC0 | VRM → GLB，148 骨骼，程序化摆腿摆臂 |
| `rb_med_m/ rb_med_f/ rb_security/` | Microsoft Rocketbox（Medical_Male_01 / Medical_Female_02 / Security_Male_01） | MIT | FBX 保持躺倒 AABB，实际姿态由引擎导入；`fit/lift` 校准；贴图按材质名覆盖（`opacity` 走 alpha scissor） |
| `m_*/`（11 个） | mint.gg（动画鬼、吸血鬼、恶魔、白裙、游魂、死神、死灵法师、瓷偶、骷髅、写实丧尸×2） | CC0 | 静态网格 19k 面，整体起伏动画 |
| `vu_*/`（4 个） | Vuena CC0 Starter（ghost / skeleton / pumpkinhead / blocky_zombie） | CC0 | 骨骼动画（idle/walk/run 裁剪保留） |
| `kk_*/`（4 个）`kka_*/`（2 个） | KayKit Character Pack Skeletons / Adventurers | CC0 | 骨骼动画（Idle/Walking_A/Running_A 等 7 个片段） |
| `thumbs/*.png` | 由 `tools/env_pass/opt_23/capture_char.gd` 转台渲染裁切（224×224） | — | 卡片缩略图 |

朝向：游戏前向 -Z。原生朝 +Z 的模型 `yaw: 180`；`character_select.gd` 的转台预览把模型再转 180° 正脸对镜头。
校准：`tools/chars/calibrate.gd` 用正交相机量白模剪影的可见身高/脚底，把 `fit`（倍率）与 `lift`（落地偏移）写回花名册。

未纳入：gdquest-demos（CC-BY-NC-SA，禁商用）、glitch-3d（CC BY-NC）、VRM1_Constraint_Twist_Sample（导入崩溃，移出到 `tools/chars/vrm_twist_hold/`）、grab3d horror-monster（12MB 静态，包体过大）。
