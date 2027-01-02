# 06 · Unity 6 × AI Agent 最佳实践与工程协议（`D-103`）

> **目的**：从 Godot 4 切换到 **Unity 6 LTS（URP 2.5D）** 后，把“AI Agent 和 Unity 协作容易踩的坑”提前用工程纪律堵死，让本机不熟悉引擎的开发者也能顺畅让 Agent 写代码、建场景、跑测试、修报错。
> **对齐决策**：`D-103`（迁往 Unity 6 LTS，保留 `game/` Godot 原型作历史机制参考）· `D-22`（自动 `push` 与 Git LFS）· `D-94`（`.worktrees/` 隔离与推分支纪律）· `D-100`（巴掌大 `eevo` × 成年人类工程尺度）

---

## 1. 为什么以前大家觉得 Unity 对 AI Agent 不友好？

核心就 4 个痛点，都有非常成熟的解法：

| 痛点 | 传统做法为何翻车 | **`eevo` 现代解法（本协议铁律）** |
| :--- | :--- | :--- |
| **场景/预制体是巨型 YAML** | AI 手改 `.unity`/`.prefab` 极易漏 `fileID`、断引用 | **Code-First + Editor Builder**：场景/材质/光照/音量后处理全部由 C# `EevoPrototypeBuilder` 一键生成，绝不让 AI 裸改巨型 YAML |
| **`.meta` GUID 断链** | AI 新建图片/脚本/预制体没走 Editor，导致 GUID 错乱丢引用 | **严禁 AI 手编 `.meta` 文件！** 只写 `.cs` 源码或调 Editor/MCP API；`.meta` 一律由 Unity Editor 或 batchmode 自动生成并与对应资产一起提交 |
| **单一大程序集编译慢** | 全工程挤在 `Assembly-CSharp`，改一行全量重编 | **严格分层 `.asmdef`**：纯 C# `Core`（零引擎依赖）→ `Gameplay` → `Presentation` → `Editor` → `Tests`，改逻辑秒编、可独立单测 |
| **看不到报错/运行态** | AI 盲写完 C# 不知道有没有红错 | **CLI Batchmode + Unity MCP 双通道闭环**：改完立刻调 CLI / MCP 查 Console 红错、跑 `EditMode/PlayMode` NUnit 测试并自愈 |

---

## 2. MCP 与命令行工具选型（2026–2027 推荐）

1. **首选官方 Unity 6 CLI（`unity`）+ Antigravity Unity 插件**：
   - Unity 6 原生提供命令行入口与 `unity mcp`，Terminal 能力强的 Agent 优先走 **CLI / batchmode**（省 token、不撑爆上下文），需要实时查看层级/Console/点 Play 时再接 MCP。
   - **Antigravity 插件市场**：可直接安装官方 **Unity** 插件获取开发、性能与工作流技能。
2. **第三方 Unity MCP 备选（按需装一个，别堆多个）**：
   - **`CoplayDev/unity-mcp`（MIT）**：装机最省心、向导一键写配置，适合想快速连 IDE/GUI 操作。
   - **`IvanMurzak/Unity-MCP`（Apache-2.0）**：支持 `[AiTool]` 自定义游戏内命令、RQL 省 token 查询与运行时测试，适合中后期深度自动化调优。
3. **本机无头校验命令模板（macOS · Unity 6 LTS）**：
   ```bash
   # 一键编译 + 跑 Editor Builder 生成场景/资产（自动产 .meta）
   /Applications/Unity/Hub/Editor/<UNITY_VER>/Unity.app/Contents/MacOS/Unity \
     -batchmode -nographics -quit \
     -projectPath "/Users/tgeng/dev/eevo/unity" \
     -executeMethod Eevo.Editor.EevoPrototypeBuilder.BuildAll \
     -logFile "/Users/tgeng/dev/eevo/unity/Logs/ai_build.log"

   # 一键跑 EditMode NUnit 单元测试
   /Applications/Unity/Hub/Editor/<UNITY_VER>/Unity.app/Contents/MacOS/Unity \
     -batchmode -nographics \
     -projectPath "/Users/tgeng/dev/eevo/unity" \
     -runTests -testPlatform EditMode \
     -testResults "/Users/tgeng/dev/eevo/unity/Logs/editmode_results.xml" \
     -logFile "/Users/tgeng/dev/eevo/unity/Logs/ai_test.log"
   ```
   > **安全红线**：本地 MCP / Unity Pipeline 端口仅监听 `127.0.0.1`，绝不暴露公网；每次 `-batchmode` **必须带 `-logFile`** 方便 Agent 精确解析报错。

---

## 3. Clean-House 工程架构（`unity/`）

彻底告别早期原型堆在单个巨型脚本里的旧债，新 Unity 工程按 **5 层单向依赖** 搭建：

```text
unity/
├── Packages/manifest.json          # URP + Input System + Cinemachine + Test Framework + uGUI
├── ProjectSettings/                # Force Text (2) + Visible Meta Files
└── Assets/_Eevo/
    ├── Core/                       # Eebo.Core.asmdef · 纯 C#（noEngineReferences: true！）
    │   ├── EevoConfig.cs           # 数值单一真相源（D-56/D-65/D-70/D-92b/D-96/D-100）
    │   ├── EnergyBank.cs           # 普通蓝条 + 爆槽备用电池 + 静止/力竭百分比回蓝（D-35/36/54/78）
    │   ├── ParryRule.cs            # 轻 LB / 重 B+LB / 地波禁弹 / 仅 LB 吞弹 / 红激光 D-83（D-60/87）
    │   ├── GrappleSpring.cs        # D-96 欠阻尼弹簧拉环（上方直下拉、按住不脱钩）
    │   ├── ZeroGravityPhysics.cs   # D-76/79/92b 失重方向键仅转朝向、有气刹车 vs 真空零阻力
    │   └── ChimeSeedAndEnv.cs      # Chime-000~999 确定性种子 + 4 参数 RoomEnv（D-50/D-85）
    ├── Gameplay/                   # Eevo.Gameplay.asmdef · 薄 MonoBehaviour 物理与输入适配层
    │   ├── EevoController.cs       # D-62 8 键输入 + XY 平面 3D 物理驱动 Core 规则
    │   ├── CameraGravityRig.cs     # D-18 有重力平滑转正永远朝下，0.0g 方向自由
    │   ├── WorldSurface.cs         # SOLID / BRITTLE / ORANGE_BOUNCE / HAZARD_BOUNCE / MAGNETIC
    │   ├── GrappleAnchorRing.cs    # 黄铜拉环实体锚点
    │   ├── EnemyProjectile.cs      # 可吞抛射物（can_swallow=true）
    │   ├── BossGroundWave.cs       # 贴地冲击波（can_parry=false，D-87）
    │   ├── RoomEnvZone.cs          # 重力/气压/风/电 4 参数环境触发区
    │   └── VerticalSliceBootstrap.cs # 轻量运行时 HUD、R 键瞬时重生（D-06）、场景联动
    ├── Editor/                     # Eevo.Editor.asmdef · 仅 Editor 平台
    │   └── EevoPrototypeBuilder.cs # 一键生成 URP 材质/光照/体积雾/人类尺度原型场景 + 合法 .meta
    └── Tests/EditMode/             # Eevo.Tests.EditMode.asmdef · NUnit 自动化单元测试
        └── EevoCoreTests.cs        # 覆盖能量/弹反/弹簧拉环/失重真空/Seed 全规则断言
```

**依赖方向铁律**：`Core` 不引用任何引擎或下层；`Gameplay` 只引 `Core`；`Editor` 可引 `Core + Gameplay`；`Tests` 只测 `Core`（后续 `PlayMode` 再测场景）。

---

## 4. 画面管线（为什么迁 Unity 6 URP 2.5D）

对齐 `D-26` **`G + E` 风格（硬核几何工程 × *Ori* 温暖光雾）** 与 `D-100`（巴掌大 `EEVO-03` × 成年人类巨型尺度）：
- **渲染管线**：**Unity 6 URP（Universal 3D）**，锁 `Z = 0` 为主玩平面，充分利用 `Z < 0 / Z > 0` 多层几何纵深、实时阴影、点光源/聚光灯、体积光束片与后期 `Volume`（`Bloom` / `Vignette` / `Color Adjustments` / `Tone Mapping ACES`）。
- **材质与粒子**：Shader Graph 做瓷白冰裂釉微光、`旧祈带` 织金朱砂红布料拖尾、熔金轨道环与水雾丁达尔光束。
- **性能底线**：前期原型先保 `60fps` 清晰构图，再逐步叠加烘焙光贴图与体积雾插件。

---

## 5. Git、`.meta` 与并行 Worktree 纪律

1. **必须提交**：`unity/Assets/`、`unity/Packages/manifest.json`（及后续生成的 `packages-lock.json`）、`unity/ProjectSettings/`、**以及全部对应的 `.meta` 文件**。
2. **必须忽略**（已写入根 `.gitignore`）：`unity/Library/`、`unity/Temp/`、`unity/Obj/`、`unity/Build(s)/`、`unity/Logs/`、`unity/UserSettings/`、`unity/*.csproj`、`unity/*.sln`。
3. **Git LFS 边界**：图片/模型/音频走 LFS；**`*.meta`、`*.asmdef`、`*.cs`、`*.unity`、`*.prefab`、`*.asset`、`*.mat` 绝不进 LFS**，始终走普通 LF 文本 Git（已写入 `.gitattributes`）。
4. **并行 Worktree 注意**：Unity 每个独立 `.worktrees/` 首次打开都会建自己的 `Library/`（GB 级），并行开发优先**按模块拆 `.asmdef`** 或**只对少数重型 Boss 分支开 worktree**，别一口气给 15 个 Unity worktree 同时冷启动建 `Library/`（磁盘会爆！）。
5. **过渡期规则**：**原 `game/`（Godot 4.8 原型 + 15 个 Boss）暂保留作只读机制/手感参考**，未经用户明确确认绝不删除。

---

## 6. Agent 操作 4 条铁律 & 失败熔断

1. **写代码先想纯 C# `Core`**：能放进 `Eevo.Core` 的公式、状态机、种子规则绝不塞进 `MonoBehaviour`。
2. **不手造 `.meta` / 不手搓复杂 `.unity` YAML**：需要新场景、新材质、新 Prefab 时，更新 `EevoPrototypeBuilder.cs` 或通过 MCP Editor 工具生成。
3. **改完必验**：Unity 安装就绪后，每次修改 C# 必查编译日志或跑 `EditMode` NUnit 测试；无报错后再 `git commit && git push`（`D-22`）。
4. **不装大包不猜版本**：缺少 Unity Editor、插件或 License 时立刻停下如实汇报并给出极简安装步骤。

---

## 7. 给你（非引擎用户）的 3 步首次启动清单

1. **安装 Unity Hub + Unity 6 LTS**：去官网下载 Unity Hub（macOS Apple Silicon），登录免费 Personal 账号，在 Installs里装 **`Unity 6 LTS`（`6000.0 LTS` 或最新 `6000.x`）**。
2. **打开新工程**：Unity Hub 点 **Add → Add project from disk**，选中 **`/Users/tgeng/dev/eevo/unity`** 并打开（首次导入包大约 2~5 分钟）。
3. **一键生成并试玩新原型**：编辑器顶栏点 **`Eevo → Build Vertical Slice Prototype`**（会自动生成材质、URP 灯光、`EEVO-03`、人类巨型台阶/栏杆、三态撞墙、`RT` 弹簧拉环与 `0.0g` 测试舱并打开场景！），然后点中间 **Play ▶** 按钮即可试玩。

*(完成后跟我说一声“Unity 装好了”，我就接管后面的 CLI 自动编译、NUnit 单测、报错自愈与画面精修！)*
