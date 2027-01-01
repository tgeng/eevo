> [!NOTE] 现行参考稿 · 最新同步提示（基准：D-100）
> - **有效部分**：12 位主线重构 Boss 的 2.5D 正交概念图 Prompt 与冷暖色温矩阵依然有效。
> - **最新同步**：实际出图前须叠加 **`D-86` 现行 `01~15` 编号与俗称**、**`D-92a` `14 断音巨钟` 彻底去底部 UI 化（改 3D 物理声波）**，并严格校对 **`D-100` 巴掌大 `eevo`（`15~20 cm`）× 成年人类尺度环境**（注意调低 `~1/6` 比例描述或放大人类参照物）；专名对齐 `D-98 / D-99`（`旧祈带` / `引音铜环` / `调度控制室` / `镇轴巨像`）。

# `exp-27` · 12 位主线重构 Boss 概念原画设定 Prompt（v2）

> **状态**：美术总监 v2 修订稿（基于 Critic R1 **`7.4 / 10`** 审查逐条重构：彻底拆掉 `C-01` 老虎机窗、拆开 3 组撞脸剪影、统一正交平视与 `eevo` 中前段锚点、拉开 12 张冷暖色温矩阵、修正 4 处错技能与生理词）  
> **用途**：供文生图 / 图生图管线生成 12 位主线重构 Boss 的 **16:9 正交横版实机视角（2.5D Orthographic Gameplay-Angle）概念原画**。  
> **单框模型高危警告**：若您使用的出图工具**只有一个输入框（无独立 Negative Prompt 栏）**，**切勿将 `Avoid / Negative` 列表拼入正文！** 负向词拼进单框会触发反向召回，反而把老虎机、多米诺、桌球桌与数字文字直接画进画面。  
> **固定参考图锚点（图生图强烈建议挂载）**：
> - 主角造型：[eevo-final-turnaround.jpg](../../art/concepts/eevo-final-turnaround.jpg)
> - `G+E` 环境光影基准：[biome-steam-furnace.jpg](../../art/concepts/biome-steam-furnace.jpg) · [biome-jade-greenhouse.jpg](../../art/concepts/biome-jade-greenhouse.jpg) · [biome-ice-vault.jpg](../../art/concepts/biome-ice-vault.jpg)
> - `Chime` 方舟直体模块与双巨爪：[ship-master-claw-ark.jpg](../../art/concepts/ship-master-claw-ark.jpg)

---

## 全局美术纪律 v2（全 12 张通用底盘）

1. **严格正交平视机位**：全部 12 条均锁定 **`strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane`**——彻底杜绝电影斜透视压扁可读面、吞没凹龛/豁口或把横梁歪成多米诺。
2. **冷暖分区（打破“12 张全是暖黄斜阳 + 青藤”同质化）**：
   - **纯冷区（撤走暖黄斜阳与植被）**：`F7` 深靛星空、`C-04` 高明度青白穹光、`A6` 冷钢蓝舱肋、`F10` 潮湿深青灰船底。
   - **冷暖对冲区**：`F12` 石板蓝坞 × 亮橙提把、`C-02` 天青穹顶 × 湛蓝/炽橙/翠青桩、`W-5` 青白鼓风/深钢真空 × 暖琥珀电容、`A3` 清亮冷白 × 熔金双环 × 水青井。
   - **纯暖金工业区**：`F9` 古铜炉火 × 青白电弧、`F11` 赭黄暖井 × 蜜金撑梁、`C-03` 暮金拱窗 × 警示黄龙门、`C-01` 蜜琥珀分选炉 × 玉金火星。
3. **统一 `eevo` 英文锚点（置于中前段，绝不压在句尾！）**：
   - 删去易失真的 `tiny` 与 `lantern`，统一改为清晰可读比例与标志零件：`clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings`
   - 忠实形态态规则：`F9` 为黑铁球顶正立瓷钟（`D-53`）；`F12`/`A3`/`A6` 为熔金重钟弹反壳（无小锤子、无骑士盾）。
4. **零文字 / 零 UI / 零反向召回词**：正文禁用一切 `no / not / without / never`、禁止桌游原词、禁止 GDD 黑话（`LB`、`B+LB`、`0.0g`、`4t` 等）；所有禁忌词仅限隔离在独立 `Avoid / Negative` 栏中。

---

## 12 位主线重构 Boss Prompt 清单（v2 · 按 `exp-26` R2 评分排序）

---

### 1. `F12` · 失控修船机甲（外环双巨爪船坞 · 冷暖对冲）

- **剪影锚点**：宽肩倒梯形重型双足修船机甲 + **双肩 U 形亮橙钢提把** + 顶梁绞车滑轨垂下**两只舰身巨型工业吊爪**（`D-48`）。
- **招牌机制瞬间**：`eevo` 熔金重钟壳**正中撞偏左巨爪爪尖**迸出金弧（真实 `19°` 钟摆甩向机甲右肩橙提把）；左电弧维修槽内废箱带同款橙提把噼啪爆电，右侧液压压机拆解槽张开琥珀活塞待命。

**English Prompt** (200 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and architectural linework. Inside a cavernous slate-blue and weathered-ivory orbital docking bay with golden roof trusses and pale steam wisps, two colossal articulated gantry claw arms hang on taut heavy hoist cables descending from overhead winch trolleys. Mid-left on the deck stands a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings, its body flared inside a molten-gold bell shockwave making direct spark contact against the plunging left claw tip, deflecting it on a curved pendulum arc inside a sharp crimson vertical target beam. Centered stands a broad-shouldered squat bipedal repair mech in matte porcelain-white and dark-titanium armor, amber welding-lens eye, heavy wrench forearm, and two arched U-shaped bright-orange steel lifting handles on its shoulders. Below flank two sunken pits behind low chamfered curbs: left cobalt electric-arc pit holding a sparking hull crate with an identical arched orange handle, right hydraulic crusher slot lined with hot-amber piston rams.

**Avoid / Negative**:
> arcade claw machine, glass cabinet, plush toys, stuffed animals, gachapon capsules, neon pink or purple LEDs, giant red push button, knight shield, hammer, spider legs, glossy 3D plastic render, cluttered sci-fi greeble, isometric angle, text, letters, numbers, UI, health bars, damage popups

---

### 2. `F9` · 铁枢柜匠（压载转轮与过载电路大厅 · 暖金×电弧）

- **剪影锚点**：**倒悬吊在闭合环形工字轨底缘**的矮胖铸铁锅炉调度机（不对称双钳 + 炉心橙），每壁仅 **`2` 个宽距墙内凹龛托架**（彻底去格子感）。
- **招牌机制瞬间**：外环黄铜转轮**正倾转至 `18°` 半途**；`eevo` 化作**黑铁球顶正立瓷钟（`D-53`）**重撞黄铜转闸；下方歪斜电容箱铜栓拉出耀眼青白粗电弧轰击倒悬柜匠！

**English Prompt** (203 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and architectural linework in warm oxidized brass, furnace-amber light, drifting steam, and sharp cyan-white electric accents. A square ballast chamber sits tilted mid-rotation at 18 degrees inside a colossal brass turntable wheel lined with a continuous closed rectangular I-beam crane track hugging all four walls. Each wall carves only two widely spaced deep recessed wall pockets with short upturned brass retaining lips, paired with two angled diverter wedges and heavy brushed-copper rotary lever gates. Mid-left, a clearly legible small foreground figure (~1/6 the boss's height) rolls curled as a compact matte-black iron sphere topped steadily upright by its cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, and tattered cinnabar-red cloth scarf with faint brass weave wrapped around the rim, slamming hard against a brass lever gate in bright sparks. Hanging upside-down beneath the bottom flange of the upper rail looms the squat barrel-chested cast-iron steward automaton with furnace-orange boiler core and asymmetrical pincer tongs. Huge capacitor crates wedge in pockets and tip crookedly below, thick copper corner studs bridging jagged cyan-white arcs into the steward.

**Avoid / Negative**:
> Connect Four vertical grid, tightly packed cubbies, round red blue or yellow discs, plastic game rack, tabletop board, wide protruding platforms, floating arcade tiles, sideways tumbling bell head, smooth spherical robot, spider mech, glossy 3D toy plastic, purple neon cyber grid, text, numbers, UI, health bars

---

### 3. `C-02` · 律钟继电塔（主控配电穹廊 · 冷暖对冲）

- **剪影锚点**：**宽底稳坐地面的阶梯式青瓷宝塔绝缘塔 + 巨大水平 T 型鎏金横臂** + 腰间 `3` 环红金收缩聚能环（彻底拉开与瘦长 `F7`、`F10` 的剪影差异！）。
- **招牌机制瞬间**：`eevo` 腾空用朱砂围巾抽断前景**唯一亮起的湛蓝支闸**（其余未激活蓝闸压暗成铜灰底座），粗铜母排流淌预告电弧联动炽橙电容炮与翠青泄压环。

**English Prompt** (179 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and clean architectural linework inside an arched cerulean glass vault pouring restrained golden daylight over pale stone pillars. Mid-left beneath an overhead brass grapple ring leaps a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, needle-thin dark charcoal limbs with brass ankle rings, whipping its tattered cinnabar-red cloth scarf with faint brass weave to sever one vividly blazing cobalt-blue breaker switch in crisp white sparks. Dominating center stands a heavy wide-bottomed stepped celadon-porcelain pagoda insulator tower planted solidly on the floor, crowned by a massive horizontal T-shaped gilded-brass crossarm drooping two slender white-porcelain pendulum arms, while three concentric contracting crimson-gold charge rings tighten around its waist. Thick exposed copper busbars carry pulsing cobalt-and-gold current previews linking the tower across the gallery to muted dimmed bronze-grey inactive breakers, fiery-orange capacitor cannon pylons mid-tier, and low jade-teal pressure-relief ring pylons along the outer floor.

**Avoid / Negative**:
> narrow needle spire, floating tower, playing cards, trading card game, floating spellbook, parchment scrolls, quill pen, inkwell, sheep, tabletop mat, glowing arcane runes, cluttered purple sci-fi lasers, squat spider robot, glossy 3D plastic render, text, letters, numbers, UI, health bars

---

### 4. `F11` · 应力督工压铆箱（主配重平衡检修井 · 纯暖金工业）

- **剪影锚点**：被缩小到**铸铁配重巨块 `1/3` 高**的朱漆黄铜方盒矮腿督工 + **惊飞半空的宽 U 檐黄铜工头帽**；上方为**一排 `14` 块正在半倒波浪连锁的厚黄铜包橡木铰接撑梁**！
- **招牌机制瞬间**：聚焦利落 3 拍同帧——**左底断红栓松缆 → 中段 `eevo` 敲响黄铜道岔钟铃泛青白波纹 → 顶桥右半倒金色火星波浪联动巨型斜纹铸铁配重块直线压向抱头飞帽的迷你督工**！

**English Prompt** (194 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and architectural linework in warm sunlit ochre steel trusses, honey brass, and rising white steam. A tall counterweight shaft maps one crystal-clear gravity chain: a severed red-painted floor bolt on the left slackens a vertical brass pull cable leading up to an overhead row of fourteen thick riveted brass-and-oak hinged trip-blocks cascading right half-tipped mid-wave with sequential golden sparks. Mid-span hangs a glowing brass track-switch chime bell, struck directly by a clearly legible small foreground figure (~1/3 the boss's height, keeping heroic readability), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings, emitting concentric teal sonic ripples. Directly beneath pneumatic assist cylinders plunge massive bevelled slate-iron counterweight slabs painted with amber chevrons. Cowering below at only one-third the height of the iron slabs skids the boxy vermilion-lacquer riveted-brass overseer mech in frantic panic, unmarked plain amber-yellow triangle emblem on its chest, its wide U-brimmed brass foreman cap popping upward off its head.

**Avoid / Negative**:
> upright standing domino tiles, white ivory dominoes with black pips, flat unbroken horizontal beam, vertical wooden toy blocks, gravity-defying wall-climbing blocks, stenciled letters, painted digits, "4t", Chinese characters, glossy 3D plastic, neon cyberpunk, isometric view, UI, health bars, speech bubbles

---

### 5. `A6` · 超导检修缆蜈（高压输电检修腔 · 纯冷钢蓝）

- **剪影锚点**：**无腿装甲工业动力缆机**（彻底去虫化！），**扁宽黄铜双鳄鱼焊钳头 + 倒角哑黑方块护套 + 大间距亮琥珀白瓷圆柱熔断扣**，在右半屏作巨大 `U` 形折返。
- **招牌机制瞬间**：纯冷钢蓝失重舱内，`eevo` 在左中撑起熔金重钟壳扫出弯弧轨迹，**驱动扁宽焊钳头在右半屏直接 `U` 形掉头咬碎自己腰间发光白瓷琥珀扣**！

**English Prompt** (185 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and architectural linework in strictly cold steel-blue concave hull ribs, cool slate shadows, frosted white skylight shafts, drifting pale mist, and floating diamond-shaped turquoise crystals. Mid-left near copper mooring bollards braces a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings, flaring a bright molten-gold bell parry shell that casts a bold curved golden directional arc rightward. Filling the right half in a wide sweeping U-turn curves a massive legless segmented armored industrial power-cable machine built from chamfered matte-black square sheath blocks interrupted at wide regular intervals by glowing amber-and-white-porcelain cylindrical fuse clasps, ending in a blunt brass plug tail. Guided along the golden arc, its flat wide brass twin-jaw welding-clamp head bends straight backward to bite and shatter its own glowing amber-white porcelain waist clasp in crisp ceramic shards and white-hot sparks.

**Avoid / Negative**:
> centipede, legs, insect feet, round spherical bead strings, cloisonné pearls, classic arcade snake, sea serpent, electric moray eel, dragon, caterpillar, worm, twin split monsters, warm yellow sunbeams, green vines, pixelated blocks, magenta cyberpunk wires, glossy 3D plastic, text, numbers, UI, health bars

---

### 6. `F7` · 司镜棱翁（中轴星核共振舱 · 纯冷深靛星空）

- **剪影锚点**：**失重斜倾展开宽翅的浑天仪飞蛾机偶**（彻底拉开与 `C-02` 宝塔及 `F10` 长腿鹭的距离！）——琥珀聚光放大镜躯干 + 双反向慢旋黄铜浑天环 + 宽展琉璃折射翅。
- **招牌机制瞬间**：纯冷深靛星空舱内（零暖阳、零藤蔓！），`eevo` **彻底横飞**，金色棱光束**先击中右下 `45°` 铜镜壁发生折返，再斜穿 `2` 颗非共线八面体晶核**直灌飞蛾胸口琥珀聚光镜！

**English Prompt** (190 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp architectural linework and luminous matte gouache in strictly cold deep celestial indigo, icy cerulean starlight portholes showing curved outer ark rings, cool mist, and crisp rainbow glass caustics. Inside a permanent weightless octagonal optical chamber framed by polished 45-degree chamfered copper corner mirrors, twin wall hand-wheel pressure valves, and slim anchor bollards, glides mid-left horizontally a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop pointed straight along its aim vector, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave trailing behind, needle-thin dark charcoal limbs with brass ankle rings. Hovering slanted upper-right waits a broad celestial armillary moth automaton with wide splayed translucent glass-and-brass refraction wings, antique-bronze segmented thorax housing a glowing amber condenser magnifying lens, and two counter-rotating brass armillary rings. From the bell shoots one razor-sharp golden prism beam hitting a chamfered copper wall mirror first, then rebounding diagonally through two offset at different heights suspended faceted porcelain-gold octahedral crystal prisms straight into the moth's amber lens.

**Avoid / Negative**:
> tall vertical elder spire, humanoid wizard, green felt billiards table, snooker table, pool table, pockets, holes, cue stick, numbered colored balls, striped balls, black eight ball, warm yellow sunbeams, green vines, glossy 3D plastic, chaotic laser rave, neon magenta, flat top-down view, text, numbers, UI, health bars

---

### 7. `C-04` · 渊核母茧（核心磁束封环舱 · 纯冷高明度青白）

- **剪影锚点**：悬在空旷冷青白穹舱中央的**铆铜内肋裂壳瓷白母茧球**（明确带金属内骨防误画成纯植物花苞！），周围飘散 `6` 颗锯齿炭黑渣电团。
- **招牌机制瞬间**：纯冷青白穹光舱内（零暖阳、零藤蔓！），`eevo` **失重侧滑并敲响瓷钟落下最后一颗黄铜锚钉**，收紧一条亮金闭合单环铜缆，勒紧母茧与渣团迸发冷青白内爆电光！

**English Prompt** (185 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp architectural linework and high-key airy matte gouache in strictly cold pale blue-white dome light, deep Prussian-blue space visible through arched bulkheads, slender silver-brass containment hoops, and cool sparkling motes. Gliding gracefully mid-left along a curved arc floats a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop aimed forward, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave streaming softly, needle-thin dark charcoal limbs with brass ankle rings, chiming its bell head in pale teal rings to drop the final bright brass anchor pin midair. Suspended weightlessly at center hovers a monumental spherical industrial porcelain cocoon whose cracked ceramic shell plates peel slightly open to reveal riveted bronze internal structural ribs glowing softly amber inside, trailing six jagged dark-charcoal metallic slag clumps drifting nearby. Taut glowing golden copper cable links five floating brass pins into one clean closed single loop cinching the cocoon and trapped slag clumps as cyan-white sparks implode inward.

**Avoid / Negative**:
> botanical flower bud, organic lotus blossom, leaves, vines, warm yellow sunbeams, Go board, wooden goban grid, flat top-down board, black and white circular stone pieces, turtle, tortoise, koi fish, bamboo pond, hammer, figure-eight knotted wire tangle, glossy 3D plastic render, text, numbers, UI, health bars

---

### 8. `W-5` · 总调配压铸闸卫（`3×2` 舰爪调配舱 · 紧框满幅）

- **剪影锚点**：紧贴钢框占满 **`90%` 画幅** 的 `3×2` 直体工业模块舱墙（5 舱 + 1 暗空滑槽）+ **仅从空槽后窗窥见的舰身巨爪** + **氧化古铜灰与风化青铜绿**低矮履带双竖盾坦克（不再与 `F11` 朱红撞色！）。
- **招牌机制瞬间**：空槽后窗外巨爪正推入暖琥珀电容舱连通青白鼓风舱，狂风与高压电弧交会横穿气密门洞劈碎闸卫蓝钢锚甲！`eevo` 撑开瓷钟伞盖乘风掠槽。

**English Prompt** (202 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and disciplined architectural linework. Heavy dark steel bulkhead framing tightly packs a monumental three-by-two modular grid of straight-walled rectangular ark compartments filling ninety percent of the frame: five occupied industrial bays plus one dark empty slide slot bordered by subtle amber slide-rail arrows featuring a glazed rear observation window where a colossal exterior gantry claw arm peeks partially in sliding the adjacent bay. The distinct bays contrast a pale cyan-white blower bay roaring white wind streams from turbine louvers, a deep steel-slate vacuum bay lined with brass climbing rungs, two warm-amber capacitor bays crackling copper coils, and an ivory-porcelain maintenance bay with an orange bumper panel. Riding the fierce horizontal gale mid-frame under its flared bell canopy drifts a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings. Inside stands a low boxy oxidized gunmetal-bronze and weathered teal-copper tracked gatekeeper tank carrying dual vertical blast shields, cracking dark blue-steel armor under roaring wind and golden-blue arcs.

**Avoid / Negative**:
> wooden Klotski sliding puzzle tray, Huarong Dao plastic frame, red vermilion toy block, bright painted primary colors, postman hat, envelopes, flat top-down puzzle screen, giant full-frame exterior ship claw, spider mech, glossy 3D plastic render, skewed isometric view, text, Chinese characters, numbers, UI, health bars

---

### 9. `F10` · 潜压测漏鹭（船底潜压舱 · 纯冷湿青灰）

- **剪影锚点**：超瘦高 **3 根针细黄铜关节测距腿 + 倾斜圆形瓷白听诊器大罩头 + 暗红橡胶锤头喙**；甲板为**双层剖视钢板 + 铆钉黄铜圆顶泄压帽（3 亮金实帽 vs 2 哑灰雾假帽！）**。
- **招牌机制瞬间**：纯冷湿青灰龙骨舱内（零暖阳、零藤蔓！），`eevo` **稳站在钢甲板上**敲响瓷钟放出**青金同心声呐涟漪**穿透剖层，照亮**橙金地下暗管脉线**串联三颗冒汽黄铜实帽！

**English Prompt** (207 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and architectural linework in strictly damp cold sea-teal and deep charcoal-slate riveted keel steel, pale overhead porthole bounce, continuous steel support pillars rising to brass catwalk gratings, and matte-orange angled rebound bumpers along both end walls. A double-layer damaged cutaway steel deck floor exposes two recessed dark-iron underground steam pipe conduits beneath five domed riveted brass pressure-relief caps: two dormant matte-grey dummy caps stay dark while three active caps hiss sharp white vapor jets. Standing solidly mid-left on the riveted steel plates chimes a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings, radiating concentric teal-and-gold sonar ripples straight downward through the cutaway deck to illuminate glowing orange-gold sub-deck pipe conduits linking the three active caps. Towering above right steps a lanky tri-legged brass acoustic-inspection heron on three ultra-thin articulated brass caliper legs tapering to needle feet, tilted wide circular ivory-porcelain stethoscope dish head, blunt dark-crimson rubber mallet beak, and glowing rear valve tail lamp.

**Avoid / Negative**:
> Minesweeper grid, numbered square tiles, digits 1 to 8, red triangular flags, pixel blocks, checkerboard floor, organic blisters, flesh, veins, crab, lobster claws, spider robot, warm yellow sunbeams, green vines, purple neon glow, glossy 3D plastic render, top-down view, text, letters, numbers, UI, health bars

---

### 10. `A3` · 司辰轮廊车（双环径向配重枢纽舱 · 冷白×熔金双环）

- **剪影锚点**：一屏宏大对称的**同心双金环剖面**（内环 `4` 段敞开镂空弧桥 + 大豁口）+ 正中亮水青透明玻璃井 + **放大抢眼的精巧黄铜飞轮单轮车**与连向 `◉` 充电坞的**琥珀导线**！
- **招牌机制瞬间**：轮廊车沿着琥珀导线飞驰冲向充电坞；`eevo` **撑开熔金重钟弹反壳横飞冲出内环大豁口**（无骑士盾！）迎面埋伏截停！

**English Prompt** (213 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and clean architectural linework with sunlit airy cool-white and pale-slate vaulted sky windows, soft mist, and gleaming molten-gold rails. Filling the wide frame stand two monumental concentric ship rings linked by slender radial truss spokes: the massive fixed outer ring hosts three glowing circular brass charging docks and compact side climbing footholds, while the inner ring splits cleanly into four airy open-truss curved steel bridge arcs separated by huge gaping open voids. Dead center shines a luminous translucent cylindrical glass axle shaft glowing pale aquamarine. Darting horizontally straight out of an lower-right open inner gap right ahead of the racing railcar toward the outer rail flies a clearly legible small foreground figure (~1/6 the inner ring's diameter), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings, its silhouette wrapped inside a flaring molten-gold bell parry shell ready to intercept. Prominent along the lower outer curve races a bold oversized brass-and-ivory radial flywheel railcar trailing golden sparks around a spinning spoked amber gyro wheel, linked ahead by a bright glowing amber conduit wire to the nearest charging dock.

**Avoid / Negative**:
> knight shield, handheld buckler, top-down stone labyrinth maze, twisting closed corridors, Pac-Man walls, checkered race flags, scoreboard, lap timer, tiny unreadable railcar, hovercraft, bulky spider mech, glossy 3D plastic toy render, neon magenta synthwave, text, numbers, UI, health bars

---

### 11. `C-03` · 衡冠龙门机（外环精密龙门校准坞 · 暮金压暗背板）

- **剪影锚点**：**矮宽稳固钳死在地面圆形轨道圆盘上的炮台式监工本体 + 头顶实体黄铜游标卡尺环**（告别高瘦锥体与 `C-02`/`F7` 撞脸！），衬于压暗深灰背板凸显**仅 `2` 色鲜明预瞄光带**。
- **招牌机制瞬间**：`eevo` 敲响悬浮小铜铃触发青波纹；暗红横轨撞车与冰青 `±45°` 斜翼锯偶呈利落 **`X` 形十字交叉**同时轰向圆盘炮台监工！

**English Prompt** (204 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and razor-clean architectural linework. Warm late-afternoon sunset streams softly through arched calibration gallery windows onto muted safety-yellow overhead gantry trusses, pale ivory steel ribs, and a deliberately dimmed deep-slate backdrop for foreground clarity. Three circular brass docking sockets sit embedded along solid flat steel floor rails. Mid-left beside a small suspended brass track-switch chime bell hovers a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, tattered cinnabar-red cloth scarf with faint brass weave, needle-thin dark charcoal limbs with brass ankle rings, radiating warm pale ivory-gold ringing ripples. Clamped firmly onto the central rail disc crouches a low wide riveted-ivory and antique-brass turret overseer wearing a scalloped ceramic apron shield and crowned by a physical hinged brass vernier caliper ring. Strictly two crisp translucent trajectory ribbon colors slice the air: a stout horizontal rail-ram carriage hurtling along a muted crimson-red track line, and an angled twin-blade scissor-saw drone rebounding cleanly off the upper beam along a luminous ice-cyan diagonal line, converging in a sharp X-cross onto the turret overseer.

**Avoid / Negative**:
> floating hologram crosshair, digital reticle HUD, tall slender cone spire, black and white checkered floor, chessboard grid, wooden chess pieces, carved rook bishop knight queen king, red velvet royal cape, top-down 8x5 board, rainbow laser spaghetti, glossy 3D plastic render, text, letters, numbers, UI, health bars

---

### 12. `C-01` · 曜枢分选炉（中环增压分选舱 · 融合 `C-05` · 纯暖蜜琥珀）

- **剪影锚点**：低趴雄浑的**卧式黄铜离心鼓炉** + **胸前 `3` 个高度错落的重型铆钉黄铜管状进料口**（彻底炸掉老虎机 3 并排滚轮窗！）+ 脊顶瓷白聚能炮 + **两侧高耸可滑合白瓷重压壁**。
- **招牌机制瞬间**：错落管口已有 `2` 口微光漏斗嵌满**厚重带槽黄铜星齿轮芯**；`eevo` 腾空甩动朱砂围巾截胡飞向第 `3` 口的同款星齿轮芯（空中另飘橙琥珀三角楔锭与钢帽青六角电容芯），两侧白瓷重压壁合拢迸出**厚玉金火星**！

**English Prompt** (202 words):
> 16:9 2.5D Metroidvania gameplay-angle concept painting, strict flat 90-degree front-on orthographic side-view cutaway, pure parallel horizontal and vertical lines, unwarped flat orthographic camera plane, crisp matte gouache and architectural linework in warm honey-amber industrial glow beneath ivory porcelain air-guide arches, golden diagonal sunbeams, dust motes, and light steam wisps. Mid-left leaping dynamically arcs a clearly legible small foreground figure (~1/6 the boss's height), cracked ivory-porcelain fluted bell head with top brass suspension loop, suspended dark-gold pendulum eye inside, needle-thin dark charcoal limbs with brass ankle rings, whipping its tattered cinnabar-red cloth scarf with faint brass weave to deflect one flying chunky fluted brass star-gear core cleanly toward an open funnel rim. Seated low on riveted iron skids spans a monumental horizontal drum-shaped antique-brass sorting furnace crowned by a swiveling porcelain-white condenser cannon; built asymmetrically across its broad iron belly protrude three staggered heavy riveted brass tubular furnace intake ports with faintly glowing flared funnel rims—two occupied by matching fluted brass star-gear cores, one open mid-left facing the leaping automaton. Drifting boldly nearby float industrial fuel cells: three-sided amber prism wedge ingots and steel-capped teal hexagonal condenser cells. Towering on left and right floor rails rush two colossal vertical sliding white-ceramic crushing press walls bursting with flying sparks and warm jade-gold shatter flares.

**Avoid / Negative**:
> slot machine reels, three aligned vertical glass windows, glowing fruit icons, playing cards, poker chips, green felt casino table, dealer visor hat, white gloves, hearts spades diamonds clubs suits, joker, mahjong tiles, rectangular ivory game tiles, dice, Vegas neon lights, glossy 3D plastic render, text, Chinese characters, numbers, UI, health bars

---

## 12 张纯黑剪影 + 冷暖色温差异自检表（v2）

| 编号 | Boss 简称 | 唯一外轮廓几何原型 | 核心辨识零件 | 色温分区 & 主色 | 绝不撞脸自检 |
| :---: | --- | --- | --- | --- | --- |
| **1** | **`F12` 修船机甲** | 倒梯形重甲 + **顶悬双巨爪** | 双肩 U 形亮橙钢提把 + 绞车索巨爪 + 双槽 | 冷暖对冲 · 石板蓝×橙提把×钴/琥珀槽 | 唯一“顶垂双巨爪 + 人形宽肩机” |
| **2** | **`F9` 铁枢柜匠** | 倒悬钟摆锅炉 + **`18°` 斜方轨** | 每壁 2 宽距凹龛歪箱 + 不对称大钳 | 暖金×电弧 · 古铜金×炉橙×青白电 | 唯一“挂方轨倒悬 + 倾转大圆盘” |
| **3** | **`C-02` 律钟继电塔** | **宽底宝塔 + 大 T 型横臂** | 阶梯青瓷厚底座 + 3 道红金聚能环 | 冷暖对冲 · 天青穹顶×青瓷×蓝/橙/青桩 | 唯一“宽底稳坐宝塔 + T 字横臂” |
| **4** | **`F11` 应力督工** | **1/3 迷你方盒 + 波浪铰接排** | 掀飞 U 檐工头帽 + 14 块半倒撑梁波浪 | 纯暖金 · 赭黄×蜜金×灰铁斜纹巨块 | 唯一“巨块压迷你盒 + 连锁撑梁” |
| **5** | **`A6` 超导检修缆蜈** | **无腿折角 `U` 形粗方缆** | 扁宽双鳄鱼焊钳头 + 哑黑方护套 + 瓷扣 | 纯冷 · 钢蓝舱肋×哑黑×亮琥珀瓷扣 | 唯一“无腿方块 U 弯咬自己瓷扣” |
| **6** | **`F7` 司镜棱翁** | **斜倾宽翅浑天仪飞蛾** | 放大镜胸核 + 双浑天环 + 宽琉璃翅 | 纯冷 · 深靛星空×铜镜×彩虹折射 | 唯一“失重斜翅飞蛾 + 折返光束” |
| **7** | **`C-04` 渊核母茧** | **铆铜内肋裂壳球茧** | 瓷壳开瓣露青铜内骨 + 6 渣团 + 金单环 | 纯冷 · 高明度青白×普鲁士蓝×金缆 | 唯一“失重铜骨瓷球 + 金环勒束” |
| **8** | **`W-5` 压铸闸卫** | **紧框 `3×2` 剖面 + 低履带坦克** | 空槽后窗窥巨爪 + 灰铜青绿双竖盾 | 冷暖对冲 · 钢框×风白/深钢/琥珀舱 | 唯一“满幅多格异色仓套坦克” |
| **9** | **`F10` 潜压测漏鹭** | **超瘦高三脚涉禽** | 3 细测距腿 + 听诊圆盘头 + 3 实 2 假铆帽 | 纯冷 · 湿青灰龙骨×橘垫×橙金暗管 | 唯一“三细长腿鸟 + 双层剖甲板” |
| **10** | **`A3` 司辰轮廊车** | **全屏同心双巨环** | 镂空 4 弧大豁口 + 放大飞轮车 + 琥珀导线 | 冷暖对冲 · 冷白×熔金双环×水青井 | 唯一“双环巨轮吞吐放大飞轮车” |
| **11** | **`C-03` 衡冠龙门机** | **圆盘矮宽炮台 + 双异轨副机** | 实体黄铜游标卡尺环 + `X` 交叉红青光带 | 纯暖金压暗 · 暮金拱窗×警示黄×深灰 | 唯一“轨道圆盘炮台 + 双色 X 轨迹” |
| **12** | **`C-01` 曜枢分选炉** | **卧式鼓炉 + 错落管口 + 双高壁** | 3 错落铆钉黄铜管口 + 工业三芯 + 双夹壁 | 纯暖金 · 蜜琥珀×瓷白×玉金火星 | 唯一“卧炉错落管口 + 左右双夹板” |

---

## 出图管线自检与 Critic R2 复核焦点（3 大残余风险）

1. **`C-01` 错落管口与工业燃料芯去老虎机复检**：须确认三只黄铜管口确实在炉腹上**高低错落突出**而非被自动拉齐成 3 格平行窗口，且三种工业件（三角楔锭 / 钢帽六角芯 / 槽纹星齿轮）无卡牌花色或水果既视感。
2. **冷区 4 张（`F7`/`C-04`/`A6`/`F10`）防偷回暖黄斜阳与藤蔓**：如挂载了 `biome-jade-greenhouse.jpg` 作图生图参考，绿植与暖阳极易污染纯冷 4 张；**纯冷 4 张建议改挂 `biome-ice-vault.jpg`（仅取光影质感，不取冰锥）与 `ship-master-claw-ark.jpg` 作底图参考**。
3. **正交平视与 `eevo` 前中段比例锁定**：若单图仍出现 3/4 斜角或 `eevo` 过小糊成一团白点，请适当降低场景远景复杂度并优先用 `eevo-final-turnaround.jpg` 做主体一致性约束（参考权重建议 `0.45–0.65`），复核 `F9` 顶正立瓷钟、`C-04` 铜骨内肋、`F11` 督工 `1/3` 身高反差与 `F10` `3 实 2 假` 黄铜帽对比。
