# 喵趣（cat-teaser）代码评审报告

- **评审范围**：`PLAN.md`、`assets/manifest.json`、`app/pubspec.yaml`、Android 配置、`app/lib/` 全部源码、`app/test/` 全部测试、`out/preview/` 与 `out/ui/` 渲染截图
- **辅助验证**：在 `app/` 目录运行 `flutter analyze`（无告警）与 `flutter test`（15/15 通过）；同时核对了本地依赖 `audioplayers 6.8.1` 与 `audioplayers_android 5.3.0` 源码。
- **方案覆盖概览**：`PLAN.md` 中的 8 种玩法、随机轮播、主人遥控、多猫档案、本地统计、平板/手机双布局、矢量后备与加载页均已实现；但在状态机收口、计时统计、音频池内存释放、Android 生命周期、物理尺寸边界及部分 UI 布局上存在多项可稳定复现的缺陷。

## 发现汇总

| 严重程度 | 数量 | 摘要 |
|---|---:|---|
| 严重 | 6 | `AudioPool` lowLatency 播放器泄漏；「再玩 5 分钟」与休息阶段计时/统计损坏；小鸟离场状态机死锁；虫子飞行/离场永久绕圈卡死；缺少生命周期管理导致后台继续外放循环音；物理尺寸边界倒置导致游鱼聚团、老鼠卡死、毛线球闪烁 |
| 中 | 7 | 旋转屏幕未缩放目标点（蝴蝶可永久卡屏内）；遥控与猫拍击混淆且污染统计；无受击冷却导致命中率 >100% 及老鼠凭空消失；防误触长按按钮拖出不取消/多指串扰/重复 `pop()`；游鱼自适应难度失效与激光休息时掉不可抓零食；每帧重建 `ImageShader`/高频 `setVolume` IPC/每帧重建倒计时；主人界面手机文字截断、平板设置错位与长猫名/横屏溢出 |
| 轻 | 3 | 触摸半径无上限；全屏挖孔屏与左右安全区未适配；资源释放/重试重复叠加/测试截图未命中等细节 |
| 存疑 | 4 | 真机掌压抑制、全面屏底边手势退出、120Hz 帧率相关插值手感、`cm = 63.0` 真实物理 dpi 误差 |

---

## 一、严重问题

### [严重-1] `audioplayers` 6.x `AudioPool` 使用 `PlayerMode.lowLatency` 但丢弃释放回调，每次播放永久泄漏播放器

- **位置**：`app/lib/core/audio.dart:46-50, 82-84`
- **问题描述**：
  `SoundBank.load()` 用 `AudioPool.createFromAsset(..., maxPlayers: 3, playerMode: PlayerMode.lowLatency)` 创建音效池，而 `SoundBank.play()` 调用：
  ```dart
  pool.start(volume: (settings.volume * gain).clamp(0.0, 1.0)).catchError((_) => () async {});
  ```
  直接丢弃了返回的 `StopFunction`。
  核对 `audioplayers-6.8.1/lib/src/audio_pool.dart:109-139` 源码可见：`AudioPool` 在 `playerMode == PlayerMode.lowLatency` 时**刻意跳过** `player.onPlayerComplete.listen((_) => stop())`（因为 Android `SoundPool` 不提供播放完成回调），并在文档明确注明 *"You must dispose the audio player yourself if using PlayerMode.lowLatency."*。
- **具体触发场景**：
  在 Android 真机进入任意玩法，每次触发 `squeak`、`splash`、`bounce`、`bell`、`rustle`、`catch` 等音效时：
  1. 预热的唯一一个 `AudioPlayer` 从 `availablePlayers` 移入 `currentPlayers` 且**永不归还**；
  2. 之后每次播放都发现 `availablePlayers` 为空，于是新建一个 Dart `AudioPlayer` + 原生 `WrappedPlayer` + `SoundPoolPlayer`，重新执行 5+ 次跨平台 MethodChannel 调用（`setPlayerMode` / `setSource` / `setReleaseMode` / `setVolume` / `resume`）并永久滞留在 `currentPlayers` 与插件全局 `players` Map 中；
  3. 猫玩 10 分钟产生数百次音效，就会持续泄漏数百个 Dart 与 Android 原生播放器对象，且完全丧失低延迟与池化意义。
- **建议修法**：
  短音效改用显式固定大小的低延迟 `AudioPlayer` 环形队列（如每个变体预建 2 个 `PlayerMode.lowLatency` + `ReleaseMode.stop` 的 `AudioPlayer`，播放时轮转复用 `stop()` + `setVolume()` + `resume()`），或在 `AudioPool` 中改用 `PlayerMode.mediaPlayer`（若仍用 `lowLatency` 池，则根据 `assets/manifest.json` 的已知音频时长在 `Timer` 到期后调用返回的 `StopFunction` 归还播放器，并在退出时清理定时器）。

---

### [严重-2] 「再玩 5 分钟」与休息阶段计时/统计逻辑错误：丢记录、少记时长、3 分钟局续时不足、挂机时长混入统计

- **位置**：`app/lib/game/game_screen.dart:121-131, 166-176, 178-192`；`app/lib/core/stats.dart:170-171`
- **问题描述**：
  1. **休息界面持续计入游戏时长**：`_tick()` 第 121–122 行无条件执行 `_elapsed += realDt; _modeSeconds[m.id] += realDt;`，未判断 `!_resting`。
  2. **「再玩 5 分钟」倒退 `_elapsed` 导致多项错误**：`_continuePlaying()` 第 173 行写：
     ```dart
     _elapsed = max(0, widget.args.minutes * 60 - 5 * 60).toDouble();
     ```
     但单局上限 `limit = widget.args.minutes * 60` 保持不变，且 `_modeSeconds` 不会同步回退。
- **具体触发场景**：
  - **场景 A（丢整局统计 + 续时不足）**：主人选择 **3 分钟**开局，玩满 180 秒进入休息；点「再玩 5 分钟」后，`_elapsed` 被重置为 `max(0, 180 - 300) = 0`，实际只能再玩 **3 分钟**而非 5 分钟；更严重的是，若此时猫不感兴趣，主人 3 秒后点退出，`_record()` 上报 `seconds = 3`，被 `StatsStore.addRecord()` 第 171 行 `if (r.seconds < 5) return;` **直接丢弃**，前面整整 3 分钟的游玩时长、拍击、命中、抓到数据全部消失。
  - **场景 B（总时长少记且与分玩法时长矛盾）**：10 分钟局玩满后续玩 5 分钟（实际 15 分钟），`_elapsed` 被从 600 回退到 300 再走到 600，最终 `SessionRecord.seconds` 只记 **600 秒**，而 `_modeSeconds` 却记录了 **900+ 秒**。
  - **场景 C（休息挂机污染统计）**：5 分钟局结束后平板留在地上 15 分钟才被主人拾起退出，统计会记录为 **20 分钟**有效游戏。
- **建议修法**：
  将「真实累计游玩时长 `_playedSeconds`」与「下次进入休息的阈值 `_nextRestAt`」解耦：
  - 仅在 `!_resting` 时累加 `_playedSeconds += realDt` 和 `_modeSeconds[m.id] += realDt`；
  - 初始化 `_nextRestAt = widget.args.minutes * 60.0`（0 表示不限）；
  - 到时判断改为 `_nextRestAt > 0 && !_resting && _playedSeconds >= _nextRestAt`；
  - `_continuePlaying()` 只执行 `_nextRestAt = _playedSeconds + 5 * 60`，永不修改 `_playedSeconds`；`_record()` 始终记录 `_playedSeconds.round()`。

---

### [严重-3] 小鸟模式（`BirdMode`）`_BrS.flyAway` 状态机永久死锁：默认设置在平板和手机上均可触发

- **位置**：`app/lib/game/modes/bird_mode.dart:37, 59-65, 96-115`
- **问题描述**：
  `_flyAway()` 计算离场终点：
  ```dart
  b.to = b.pos + fromAngle(away, max(w.size.width, w.size.height) * 1.2);
  ```
  `update()` 中小鸟朝 `b.to` 直线飞行并在到达 `b.to` 后彻底停止（`min(dist, flySpeed * dt)` 使 `dist` 归零），但退出 `_BrS.flyAway` 转入 `_BrS.wait` 重生的唯一条件是：
  ```dart
  if (w.isOffscreen(b.pos, pad: size))
  ```
  而 `size = 7.5 * 63 * w.scale`（默认 `472.5 dp`，1.6 倍时 `756 dp`），当 `b.to` 未越过 `size` 外扩边界时，小鸟到达 `b.to` 后永久静止卡死，`anyFlying` 恒为 `true` 导致 `flutter_loop` 扑翅音永久持续。
- **具体触发场景**：
  - **1280×800 平板、默认 `preyScale = 1.0`**：小鸟降落在 `(240, 240)`（`randomPoint` 的合法落点），受惊沿 `away = 0.25 rad` 飞向右侧，`b.to = (1728.2, 620.0)`；而 `isOffscreen(pad: 472.5)` 要求 `x > 1280 + 472.5 = 1752.5` 或 `y > 800 + 472.5 = 1272.5`，小鸟停死在 `(1728.2, 620.0)` 永远不再回来。
  - **393×851 手机、默认 `preyScale = 1.0`**：小鸟在 `y = 200` 向下飞离，`b.to.dy = 200 + 851 * 1.2 = 1221.2 < 851 + 472.5 = 1323.5`，同样永久卡死。
  - **`preyScale = 1.6`（`size = 756 dp`）**：平板横屏从左半屏向右飞几乎必卡死。
- **建议修法**：
  `_flyAway()` 的飞行距离应设为 `sqrt(w.size.width * w.size.width + w.size.height * w.size.height) + size * 2`，确保无论起点和角度如何，`b.to` 必然位于 `isOffscreen(pad: size)` 之外；并在 `update()` 中补充到达兜底 `if (w.isOffscreen(b.pos, pad: size) || dist < 4)` 切入 `_BrS.wait`。

---

### [严重-4] 虫子模式（`BugMode`）飞行/离场转弯半径远大于到达阈值，可永久绕圈卡死在屏幕外且蜂鸣声永不停

- **位置**：`app/lib/game/modes/bug_mode.dart:40, 64-69, 105-122`
- **问题描述**：
  1. 虫子飞行速度 `flySpeed = 26 * 63 * speedMul`（`1.0x` 为 `1638 dp/s`，`1.5x` 为 `2457 dp/s`），但转向速率固定为 `8 rad/s`，最小转弯半径 `R = v / ω = 205–307 dp`；
  2. 到达判定仅检查 `if (dist < flySpeed * dt * 1.5)`（60Hz 下仅 `41–61 dp`，120Hz 平板下仅 **`20–31 dp`**）；
  3. `_flyAway()` 第 68 行将 `b.heading = a + pi`（屏幕边法线方向）而非指向 `b.flyTo`；且 `_BS.away` **没有** `w.isOffscreen` 判断也没有超时退出。
- **具体触发场景**：
  虫子在屏幕一角被抓后调用 `_flyAway()`，若随机选中的屏外点 `p` 与当前位置连线和 `a + pi` 存在较大夹角（或在飞行中屏幕旋转，`BugMode` 未缩放 `b.flyTo`），虫子飞过 `b.flyTo` 侧方后使目标落入最小转弯圆内，便会以 205–307 dp 半径在屏幕外永久盘旋，永远进不去 20–61 dp 的到达圈：场上虫子永久少一只，且 `anyFlying` 恒为 `true` 使 `buzz_loop` 嗡鸣声永不停止。
- **建议修法**：
  `_flyAway()` 用 `b.heading = atan2(p.dy - b.pos.dy, p.dx - b.pos.dx)`；`_BS.away` 改用 `w.isOffscreen(b.pos, pad: size * 1.5)` 判断完成；`_BS.fly` 提高转向速率或用时间/距离插值保证必达，并重写 `resized()` 缩放 `b.flyTo`。

---

### [严重-5] 未处理 Android 生命周期（`AppLifecycleState`）：切后台/锁屏后循环音效继续外放，且存在沉浸模式丢失与强杀丢统计风险

- **位置**：`app/lib/game/game_screen.dart:38, 65-73, 199-208`
- **问题描述**：
  `_GameScreenState` 未混入 `WidgetsBindingObserver`，`services.sound.stopLoops()` 与 `_record()` 仅在 `dispose()` 中调用，`SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)` 仅在 `initState()` 中调用一次。
- **具体触发场景**：
  1. 在虫子、蝴蝶或小鸟模式有猎物飞行时（`buzz_loop` / `flutter_loop` 由 `MediaPlayer` 播放），主人按 Home 键、切换应用、接来电或按电源键熄屏：`dispose()` 不会触发，**循环虫鸣/扑翅声在后台及锁屏状态下继续外放**；
  2. App 退后台后若被 Android 系统回收，不会执行 `dispose()`，本局统计数据完全丢失；
  3. 从后台或锁屏返回游戏页时，部分 Android 设备系统栏不会自动恢复隐藏。
- **建议修法**：
  在 `_GameScreenState` 混入 `WidgetsBindingObserver` 并重写 `didChangeAppLifecycleState`：
  - `inactive` / `paused` / `hidden` 时调用 `_ticker.stop()`、`services.sound.stopLoops()`、清空 `_pointers` 与遥控状态（并在 `paused` 时按需落盘或暂存进度）；
  - `resumed` 时重新调用 `SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)`，重置 `_last = Duration.zero` 并恢复 `_ticker.start()`。

---

### [严重-6] 物理尺寸边界未按屏幕尺寸钳制：游鱼在 1280×800 平板默认设置下全员聚团；老鼠与毛线球在手机竖屏调大尺寸后死锁或 60fps 瞬移闪烁

- **位置**：
  - `app/lib/game/modes/fish_mode.dart:37, 80-84`
  - `app/lib/game/modes/mouse_mode.dart:54, 101-115, 178-179, 208-209`
  - `app/lib/game/modes/yarn_mode.dart:33, 68-85`
  - `app/lib/game/modes/bug_mode.dart:38, 81-85`
- **问题描述与触发场景**：
  `world.dart:11` 固定 `cm = 63.0 dp`，但多处边界 `margin` 直接按猎物尺寸乘系数计算，未按屏幕宽/高上限钳制，导致左边界大于右边界（区间倒置）：
  1. **游鱼（1280×800 平板默认 `preyScale = 1.0` 必现）**：`len = 9.0 * 63 = 567 dp`，`margin = len * 0.9 = 510.3 dp`。平板横屏高 `800 dp` 时 `s.height - margin = 289.7 dp < 510.3 dp`，导致 `f.pos.dy < margin || f.pos.dy > s.height - margin` **对屏内任何位置恒为 `true`**！每帧所有鱼都被强制转向中心 `(w/2, h/2)` 挤成一团（`out/preview_land_sheet.png` 池塘渲染图已直观体现）。
  2. **老鼠（手机竖屏 `preyScale = 1.5–1.6` 永久死锁）**：393dp 手机、`preyScale = 1.6` 时 `bodyLen = 453.6 dp`，`_wanderTarget()` 的 `margin = 408.24 dp`，`side == 2/3` 产生 `target.dx = 408.24` 或 `-15.24`；但 `_move()` 把 `m.pos.dx` 钳制在 `[181.44, 211.56]`，离目标最小距离 `196.68 dp > 到达阈值 181.44 dp`，且 `_MS.run` 无超时，老鼠永远顶在屏中隐形墙上原地跑动卡死。
  3. **毛线球（手机竖屏 `preyScale >= 1.1` 60fps 瞬移闪烁）**：393dp 手机、`preyScale = 1.2` 时 `radius = 226.8 dp > 393 / 2`，`s.width - radius = 166.2 dp < radius`。`update()` 中 `if (dx < radius)` 与 `else if (dx > width - radius)` 交替命中，球每帧在 `x = 226.8` 和 `x = 166.2` 之间来回瞬移，拖出满屏锯齿线并连发弹跳音。
  4. **虫子（手机竖屏 `preyScale >= 1.1`）**：`m = size * 1.2 >= 199.6 dp > 393 / 2`，同样边界条件恒成立，所有虫子被吸向中心。
- **建议修法**：
  - 游鱼/虫子/老鼠的所有软硬边界 `margin` 统一钳制为 `min(rawMargin, min(w.size.width, w.size.height) * 0.25)`；
  - 老鼠 `_wanderTarget()` 返回前执行 `w.clampIn(pt, bodyLen * 0.45)` 并为 `_MS.run` 增加最大运行超时（如 6 秒）防止异常卡死；
  - 毛线球有效碰撞与渲染半径上限钳制到 `min(w.size.width, w.size.height) * 0.28`，当球直径接近或超过屏宽时避免左右墙互斥钳位。

---

## 二、中等问题

### [中-1] 屏幕旋转时多个玩法未重映射目标点/轨迹，蝴蝶旋转后可永久滞留屏内不可交互

- **位置**：
  - `app/lib/game/modes/butterfly_mode.dart:75-94`
  - `app/lib/game/modes/laser_mode.dart:18-23, 140-174`
  - `app/lib/game/modes/bird_mode.dart:14-16`
  - `app/lib/game/modes/bug_mode.dart:18`
  - `app/lib/game/modes/mouse_mode.dart:79-88`
  - `app/lib/game/modes/feather_mode.dart:52-60`
- **问题描述**：
  `ButterflyMode`、`LaserMode`、`BirdMode`、`BugMode` 均未重写 `resized(oldSize, newSize)`，旋转屏幕时只缩放了 `Body.pos`，目标点/轨道中心/拖尾仍保留旧尺寸坐标。此外 `MouseMode.resized` 和 `FeatherMode.resized` 未判断 `oldSize.width <= 0 || oldSize.height <= 0` 就直接做除法，极端布局下会算出 `NaN/Infinity`。
- **具体触发场景**：
  - **蝴蝶永久卡死**：1280×800 横屏默认 `preyScale = 1.0` 时，蝴蝶被抓后进入 `_FS.away` 并选了底部屏外点 `f.way.dy = 800 + 2 * 346.5 = 1493`。此时平板旋转为 800×1280 竖屏，`isOffscreen` 判定线变为 `1280 + 346.5 = 1626.5 > 1493`。蝴蝶飞到 `y = 1493` 后一直在屏幕下沿附近盘旋，永不离场重生、不可再拍中，且 `flutter_loop` 永不停。
  - **激光点/小鸟跳变**：冲刺、画圆或跳跃途中旋转屏幕，下一帧 `Offset.lerp(from, to, e)` 直接把猎物拉回未旋转前的旧坐标（甚至拉出新屏幕外）。
- **建议修法**：
  各模式重写 `resized()` 并先校验 `oldSize.width > 0 && oldSize.height > 0`；按比例缩放所有目标点/起止点/轨道中心；`ButterflyMode` 若处于 `_FS.away` 需重新调用 `offscreenPoint`；`LaserMode` 清空 `trail`。

---

### [中-2] 主人遥控与猫拍击区分设计有漏洞：主人落指污染统计、猫滑动反抢遥控权并打断主人控制

- **位置**：`app/lib/game/game_screen.dart:218-251`；`app/lib/game/modes/mouse_mode.dart:173, 281-285`
- **问题描述**：
  1. 开启「主人遥控」后，`_onDown` 立即调用 `w.notePaw()`、画爪印并触发 `m.paw()`（且前 0.25 秒内的移动还会触发最多 3 次 `m.paw(swipe: true)`），当 0.25 秒后该指针转为 `t.owner = true` 时，已计入的 `paws`/`hits` 不会撤销，既污染猫的统计与自适应难度，也会在落指瞬间先把猎物惊跑；
  2. 任何满足 `> 0.25s` 且拖动 `> 0.8cm` 的触点都会变成 `t.owner = true`；猫爪在屏幕上拖扫追猎物极易触发此条件，导致猫爪变成遥控器（停止判命中、反向拉走猎物），且猫爪抬起时 `_onUp` 无条件调用 `_mode?.ownerRelease()`，直接切断主人的遥控；
  3. 附带体验问题：`MouseMode` 仅支持 `mice.first` 响应遥控且不唤醒 `_MS.hiding` 中的 `mice.first`，该鼠躲洞期间拖动无响应。
- **建议修法**：
  引入单一 `int? _ownerPointerId` 管理遥控权：仅在 `_ownerPointerId == null` 时允许进入遥控（或结合屏幕边缘遥控条/小接触半径优先判定），释放时仅 `e.pointer == _ownerPointerId` 才调用 `ownerRelease()`；遥控模式下，对落指的 `notePaw()` 与爪印可延后或对已转为遥控的指针回退计数，且在 `MouseMode.ownerDrag` 时优先选取当前可见老鼠（或立即唤醒首只）。

---

### [中-3] 滑动与重叠拍击可单次计入多次 `hits`（命中率 >100% / 单爪瞬抓），且老鼠回洞途中受击会在地板中央凭空消失

- **位置**：
  - `app/lib/game/game_screen.dart:223, 242-245, 470`；`app/lib/core/stats.dart:81`
  - `app/lib/game/modes/mouse_mode.dart:117-121, 179-183, 244-259, 268-276`
  - `app/lib/game/modes/bug_mode.dart:180-198`
- **问题描述**：
  1. **命中率可超 100% 与单爪瞬抓**：一次按下仅计 1 次 `w.paws`，但滑动每 70ms 触发一次 `m.paw(..., swipe: true)` 却不计 `paws`；`MouseMode.paw` 无单鼠受击冷却，`BugMode.paw` 未排除 `_BS.stunned`（眩晕 0.35s 期间 `alt == 0` 仍判定可击中）。猫一爪滑过虫子或重叠的老鼠（如 `out/preview/mouse_port.png` 所示多鼠叠在一起），0.14 秒内即可连计 2–3 次 `w.hit()` 直接触发「抓到」，并让结算页与统计页显示超过 100% 的命中率（例如 150%、200%），同时迅速把自适应难度拉满到 1.70。
  2. **老鼠地板中央凭空消失**：`MouseMode` 中 `_goHome()` 设置 `m.goingHome = true`，但 `paw()` 不跳过 `goingHome` 的老鼠；若其在回洞途中被拍中（抓到后 `hitCount` 已归 0，此时变 1），调用 `_flee()` → 结束后调用 `_newRun()`，**两者均未清除 `m.goingHome = false`**。老鼠随后跑到屏幕中央的新目标点时，第 180 行 `if (m.goingHome)` 依然为真，直接切换为 `_MS.hiding`，在地板正中央瞬间消失。
- **建议修法**：
  为老鼠/虫子增加单实体受击冷却（如 0.3s，虫子 `_BS.stunned` 期间不重复吃伤害）；`MouseMode._flee()` 和 `_newRun()` 显式重置 `m.goingHome = false`（或在 `paw()` 跳过 `goingHome` 状态）；统计层面将单次拍击（含其滑动过程）记为最多 1 次「命中拍击」用于计算 `hitRate` 与自适应难度。

---

### [中-4] 防误触按钮 `_HoldButton` 存在拖出不取消、多指串扰、关闭长按双击退回桌面及提示文案矛盾

- **位置**：`app/lib/game/game_screen.dart:194-197, 263-267, 309-324, 377-456`
- **问题描述**：
  1. **拖出区域不取消**：`_HoldButton` 仅监听 `onPointerDown/Up/Cancel`，未在 `onPointerMove` 检查触点是否仍在按钮内。猫爪碰到左上角锁并拖向屏幕别处，只要 2 秒内未抬爪仍会触发退出；休息页 1 秒按钮同理，猫扒拉卡片容易误触「再玩 5 分钟」或「退出」。
  2. **多指串扰**：未跟踪 `e.pointer`，按住按钮期间另一触点落到按钮上并抬起，会直接把正在进行的长按 `reverse()` 取消。
  3. **重复 `pop()` 导致黑屏/退到桌面**：`_exit()` 无重入保护。由于退场过渡动画持续 300ms（`home_screen.dart:72`），在设置关闭「退出需长按 2 秒」（`hold: 1ms`）后，300ms 内连续点两下锁按钮会执行两次 `Navigator.of(context).pop()`，把 `HomeScreen` 一并弹出。
  4. **提示文案与设置矛盾**：关闭「退出需长按 2 秒」后，开局提示（323 行）、返回键提示（266 行）和短按锁提示（316 行）仍硬编码显示「长按锁 2 秒退出」。
- **建议修法**：
  `_HoldButton` 仅追踪首个 `_activePointer`，在 `onPointerMove` 检查 `localPosition` 离开按钮边界（可留 16dp 容差）即取消并 `reverse()`；`_GameScreenState` 加 `bool _exiting = false` 拦截重复 `_exit()`；根据 `services.settings.exitNeedsHold` 切换提示文案并在关闭长按时直接用单击触发。

---

### [中-5] 游鱼模式自适应难度完全失效；激光模式进入休息后反而掉落不可抓的零食

- **位置**：`app/lib/game/modes/fish_mode.dart:38, 46-47, 58, 98, 102`；`app/lib/game/modes/laser_mode.dart:164-174, 277-280`
- **问题描述**：
  1. `FishMode.start()` 在开局时一次性把 `cruiseSpeed * w.rand(0.7, 1.2)` 存进 `f.cruise`，此后 `update()` 与 `_respawn()` 全程只使用 `f.cruise`，再也不读取 `w.speedMul`（即 `w.difficulty`），导致自适应难度在游鱼模式下完全不生效。
  2. `LaserMode.beginRest()` 在单局时间到、`_resting = true`（触摸已被 `_onDown` 屏蔽）时调用 `_land()`，激光点淡出后竟响起铃铛、爆出星光并生成一个零食 `treat` 停在结算浮层背后 14 秒；猫看得到零食却根本无法拍到，违背 `PLAN.md` 防止激光挫败感的初衷。
- **建议修法**：
  `FishMode` 为每条鱼保存无量纲速度因子 `speedK`，每帧动态计算 `final cruise = cruiseSpeed * f.speedK`；`LaserMode.beginRest()` 直接淡出激光点并转入 `_LS.gone`，不再走 `_land()` 生成零食。

---

### [中-6] 游戏主循环每帧存在高频原生对象分配、跨平台 IPC 与无意义的 Widget 重建

- **位置**：
  - `app/lib/core/audio.dart:86-93`
  - `app/lib/game/world.dart:276-287, 290-314`
  - `app/lib/game/game_screen.dart:295-306`
  - `app/lib/core/assets.dart:43-50`；`app/lib/game/modes/fish_mode.dart:124, 148-159`；`app/lib/game/modes/laser_mode.dart:209-230`
- **问题描述**：
  1. **60–120fps 音频 MethodChannel 刷屏**：虫子/蝴蝶/小鸟每帧调用 `w.sound.setLoop(..., anyFlying)`，当循环音正在播放时，`audio.dart:91` 仍**每一帧**发起 `p.setVolume(...)` 原生通道调用，即使音量完全没变；
  2. **每帧新建原生 `ImageShader`**：`paintTiledBackground()` 每帧构造新的 `Matrix4`、原生句柄 `ImageShader` 与 `Paint`，未缓存也未释放；
  3. **倒计时 `Text` 每帧重建**：`ValueListenableBuilder` 监听每帧自增的 `_frame`，导致右上角仅每秒变一次的倒计时文本每秒被重建布局 60–120 次；
  4. **每帧高频绘制分配**：`ImageBank.frames()` 在 `paint()` 内每帧调用（`FishMode` 甚至放在每条鱼循环里，最多 6 次/帧）不断拼接字符串建新 `List`；`LaserMode` 每帧新建 15+ `Paint`、`FishMode._paintCaustics` 每帧新建 7 个 `Path`，且所有猎物阴影均实时执行 `MaskFilter.blur`（高分平板 GPU/软件模糊开销大）。
- **建议修法**：
  - `SoundBank.setLoop` 缓存 `_loopVol[name]`，仅在音量变化超过 `0.01` 时调用 `p.setVolume()`；
  - 按 `(img, tileSize)` 缓存平铺背景的 `Paint`/`ImageShader`；
  - 倒计时改为独立的 `ValueNotifier<int> _shownSec`，仅秒数变化时写入；
  - `ImageBank` 缓存 `frames()` 结果；各模式复用 `Paint`/`Path` 实例，阴影可用径向渐变替代实时 `MaskFilter.blur`。

---

### [中-7] 主人界面多处布局截断、对齐错位与溢出（手机/平板断点均已验证）

- **位置**：
  - `app/lib/ui/home_screen.dart:289-290, 330-361`（已由 `out/ui/phone_home.png` 实证）
  - `app/lib/ui/settings_screen.dart:209-217, 250`（已由 `out/ui/tablet_settings.png` 实证）
  - `app/lib/ui/home_screen.dart:191-202`
  - `app/lib/ui/home_screen.dart:34, 388-456`；`app/lib/game/game_screen.dart:478-503`
- **具体问题与触发场景**：
  1. **手机首页卡片描述第二行被截断腰斩**：`out/ui/phone_home.png` 中 8 张卡片均可见第二行文字只显示上半截。原因在于 393dp 宽手机两列卡片宽约 174.5dp，按 `childAspectRatio: 0.86` 总高 203dp，扣除 4:3 封面图（131dp）、上下内边距（20dp）与标题行（26dp）后，描述区仅剩约 **24dp**，不足以容纳两行 12.5sp 文字（约 34dp）；开启系统大字体时还会直接触发 `RenderFlex overflow`。
  2. **平板设置页 `_Row` 水平居中错位且 `maxWidth: 720` 失效**：`out/ui/tablet_settings.png` 中清晰可见：（a）`_GroupCard` 第 250 行 `Column` 缺少 `crossAxisAlignment: CrossAxisAlignment.stretch`，导致「速度」「激光颜色」「默认时长」等 `_Row` 整体居中，与左对齐的滑块/开关严重不齐；（b）第 213 行 `ConstrainedBox(maxWidth: 720)` 直接作为 `ListView` 子节点，被 `ListView` 的紧交叉轴约束覆盖而完全无效，卡片撑满整块右侧屏幕。
  3. **长猫名在宽屏侧栏必然触发 `RenderFlex overflow`**：猫名输入框允许最多 12 字（`widgets.dart:139`），但 `_SidePanel` 第 191–195 行 `Row([Text('今天 · ${st.currentCat.name}'), Spacer(), Text('近 7 天 ...')])` 未用 `Expanded` 约束标题，在 320dp 侧栏（卡片内宽仅 256dp）中猫名超过 6–7 个汉字即报右侧像素溢出；下方 4 列 `StatTile` 每列仅 64dp，若时长出现 `1 时 15 分` 也会严重挤压折行。
  4. **手机横屏弹窗/底部面板纵向溢出**：`StartSheet`（尤其含遥控开关的玩法）、首次提示 `AlertDialog` 和游戏结束 `_RestOverlay` 均未包裹 `SingleChildScrollView`，在手机横屏（高度 360–393dp）打开会触发底部溢出。
- **建议修法**：
  - 首页手机卡片改用 `mainAxisExtent` 或调小 `childAspectRatio`（如 `0.74–0.76`）并预留系统字体缩放空间；
  - `_GroupCard` 的 `Column` 加 `crossAxisAlignment: CrossAxisAlignment.stretch`；`SettingsScreen` 的 `ConstrainedBox` 外包 `Align(alignment: Alignment.topLeft)`；
  - `_SidePanel` 标题 `Text` 外包 `Expanded` 并加 `maxLines: 1, overflow: TextOverflow.ellipsis`，`StatTile` 数值加 `FittedBox(fit: BoxFit.scaleDown)`；
  - `StartSheet`、`_showTips` 内容和 `_RestOverlay` 内容均包裹 `SingleChildScrollView`。

---

## 三、轻微问题

### [轻-1] 触摸半径 `_radiusOf` 缺少上限钳制，大面积压屏可全屏命中

- **位置**：`app/lib/game/game_screen.dart:212-216`
- **问题描述与触发场景**：`max(r.isFinite ? r : 0, 0.55 * cm)` 没有上界。若猫整条前肢压在平板上或某些 Android 触控芯片上报超大 `radiusMajor`，一次接触即可横跨大范围同时命中多只猎物。
- **建议修法**：改为 `(r.isFinite ? r : 0.0).clamp(0.55 * cm, 2.2 * cm)`。

---

### [轻-2] 挖孔屏/刘海屏未配置 `shortEdges`，游戏内锁与倒计时未避让左右安全区

- **位置**：`app/android/app/src/main/res/values/styles.xml`、`app/android/app/src/main/res/values-night/styles.xml`、`app/lib/game/game_screen.dart:291-318`
- **问题描述与触发场景**：Android 9–14 挖孔/刘海设备横屏全屏运行时，未配置 `android:windowLayoutInDisplayCutoutMode=shortEdges` 会出现侧边黑条；且锁按钮 `left: 8`、倒计时 `right: 16` 仅偏移了 `MediaQuery.paddingOf(context).top` 而未加 `padding.left`/`padding.right`，横屏时可能与摄像头开孔或大圆角重叠。
- **建议修法**：在 `values-v28/styles.xml` 补充 `shortEdges`，并在 `GameScreen` 叠加左右 `MediaQuery.paddingOf(context)`。

---

### [轻-3] 若干资源释放、重试状态、细节实现与测试遗漏

- **位置与问题**：
  1. `app/lib/game/game_screen.dart:40, 200-208`：`ValueNotifier<int> _frame` 在 `dispose()` 中未调用 `_frame.dispose()`。
  2. `app/lib/core/assets.dart:61-63`：`ui.instantiateImageCodec` 返回的 `codec` 取帧后未调用 `codec.dispose()`。
  3. `app/lib/ui/widgets.dart:130-152`：`textInputDialog` 创建的 `TextEditingController` 未释放。
  4. `app/lib/core/stats.dart:100-117`、`app/lib/main.dart:67-69`：加载页异常点「重试」时，`stats.load()` 未先清空 `cats`/`records` 会把列表重复加载一遍；`LoadingScreen._load()` 的 `catch` 分支调用 `setState` 未判断 `mounted`。
  5. `app/lib/ui/stats_screen.dart:309`：柱状图 X 轴标签未做右边界钳制，30 天视图窄屏下最右侧「今天」文字会略微溢出画布右侧。
  6. `app/lib/game/modes/bird_mode.dart:64, 187`：对照 `PLAN.md` §2「被拍中时：扑翅飞走，啾啾叫」，当前仅播放 `rustle`，未在惊飞时触发 `chirp`。
  7. `app/lib/game/modes/yarn_mode.dart:140`：毛线拖尾未受 `settings.trails` 控制（虽设置页副标题写了「激光点的拖影」，但与 `PLAN.md` 的通用拖尾开关表述略有出入，可按产品意图统一）。
  8. `app/test/ui_screenshot_test.dart:82`：`tester.tap(find.text('老鼠').first)` 实际点中了宽屏侧栏「最爱玩法」里的纯文本而非玩法卡片，导致生成的 `out/ui/tablet_start_sheet.png` 并未弹出开局面板（与 `tablet_home.png` 相同），未能真正覆盖开局面板截图验收。
- **建议修法**：逐项补齐 `dispose()`、`clear()`、`mounted` 判断与 `clamp`；`ui_screenshot_test.dart` 改为定位 `find.byType(Card)` 内的玩法卡片或 `.last` 触发 `StartSheet`。

---

## 四、存疑（需 Android 真机验证）

1. **Android 平板固件级掌压抑制（Palm Rejection）**：
   部分带手写笔支持的 Android 平板（如 Galaxy Tab、小米平板等）会在检测到猫掌大面积接触时，由系统直接下发 `ACTION_CANCEL` 或过滤触点，导致 `Listener` 收不到连续事件或丢拍击。属于硬件/ROM 行为差异，需真机实测评估。
2. **Android 10+ 全面屏手势底边上滑退回桌面**：
   `immersiveSticky` + `PopScope(canPop: false)` 能拦截侧滑返回，但 Android 不允许普通应用禁用底边上滑回桌面手势；猫从屏幕下边缘猛拍并向上抓挠时仍可能唤出系统栏或切回桌面。是否需要在「开始前」提示里引导主人开启系统「应用固定（屏幕固定）」，建议真机让猫实测后决定。
3. **120Hz 高刷平板上的物理手感偏移**：
   `FishMode`、`BugMode`、`ButterflyMode`、`BirdMode`、`LaserMode` 多处使用固定系数 `lerpD(cur, target, 0.08..0.2)` 而非指数帧率无关形式 `1 - exp(-k * dt)`；`FeatherMode` 的 `damp = pow(0.12, dt)` 在 `sub = 2` 子步内应用了两次。在 120Hz 平板上加速、起降与阻尼速度均为 60Hz 的 2 倍，实际观感是否偏硬/过快需在 120Hz 真机确认。
4. **固定常量 `cm = 63.0` 与真实屏幕物理尺寸的偏差**：
   `PLAN.md` 提到按 `devicePixelRatio` 与估算 dpi 换算物理厘米，实际代码简化为固定常量 `63.0 dp/cm`。虽然 Android `dp` 标称 160 dp/inch，但不同平板厂商常对逻辑密度取整，可能带来 10%–25% 物理尺寸误差，需在目标平板上实测核对。
