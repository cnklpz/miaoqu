<div align="center">

<img src="app/assets/images/icon/app_icon.png" width="112" alt="逗猫神器图标">

# 逗猫神器

给猫玩的安卓平板游戏。平板平放在地上，屏幕上跑出老鼠、游鱼、激光点，猫自己就能扑着玩。

[![下载 APK](https://img.shields.io/github/v/release/cnklpz/miaoqu?label=%E4%B8%8B%E8%BD%BD%20APK&color=111111)](https://github.com/cnklpz/miaoqu/releases/latest)
![Android 7.0+](https://img.shields.io/badge/Android-7.0%2B-111111)
![Flutter](https://img.shields.io/badge/Flutter-3.47-111111)
![License MIT](https://img.shields.io/badge/License-MIT-111111)

<img src="docs/images/demo.gif" width="760" alt="游戏演示">

</div>

## 8 种猎物

| | 玩法 | 行为 |
|---|---|---|
| 🐭 | 老鼠 | 贴边快跑、急停、钻洞探头，拍中三次算抓到 |
| 🐟 | 游鱼 | 池塘里的鱼群，拍水起涟漪，鱼会惊散 |
| 🔵 | 激光点 | 冲刺、抖动、拖尾，默认用猫更敏感的蓝色；每轮结束掉一块零食 |
| 🐞 | 虫子 | 瓢虫和甲虫爬行，受惊会短飞 |
| 🦋 | 蝴蝶 | 飘飞后停落扇翅，停落时才抓得到 |
| 🐦 | 小鸟 | 飞入落地、跳跃啄食，猫靠近就飞走 |
| 🪶 | 逗猫棒 | 弹簧绳上的羽毛，绳子是真实物理模拟 |
| 🧶 | 毛线球 | 真实滚动和反弹，拍一下就飞出去 |

还有**随机轮播**：每隔一段时间自动换一种，猫不容易腻。

<img src="docs/images/modes_real.png" alt="8 种玩法实机画面（写实）">

### 两套画风

设置里一键切换**写实**和**手绘**，猎物、背景和首页封面一起换。

<img src="docs/images/modes_sketch.png" alt="8 种玩法实机画面（手绘）">

## 为猫设计的细节

- **按真实尺寸绘制**：猎物大小按厘米换算，手机和平板上看起来一样大（老鼠约 4.5 cm）。
- **猫退不出去**：游戏中要长按左上角的锁 2 秒才能退出，猫怎么乱拍都没用。也可在设置里改成单击。
- **自适应速度**：猫抓得越多，猎物越机灵；总抓不到就放慢一点。
- **会结束的游戏**：每局 3–15 分钟，时间到猎物自己离场，提醒你给猫一点零食。
- **主人遥控**：老鼠、激光点、逗猫棒可以按住屏幕拖着走，快速点击仍算猫的拍击。
- **防误触**：一次按压只算一次拍击；界面避开刘海和系统手势区。

## 主人界面

浅色黑白界面，平板横屏用双栏布局，手机竖屏自动换成单栏。

<table>
<tr>
<td><img src="docs/images/tablet_home.png" alt="平板首页"></td>
<td><img src="docs/images/tablet_stats.png" alt="统计"></td>
</tr>
<tr>
<td><img src="docs/images/tablet_settings.png" alt="设置"></td>
<td><img src="docs/images/tablet_start_sheet.png" alt="开局面板"></td>
</tr>
</table>

- **多只猫**：每只猫单独记录游戏时长、拍击、抓到、命中率，看它最爱玩哪个。
- **统计**：近 7 天 / 30 天柱状图，按玩法分布。
- **设置**：速度、数量、大小、音效音量、振动、爪印、拖尾、激光颜色、单局时长、轮播间隔、画风。

## 下载安装

到 [Releases](https://github.com/cnklpz/miaoqu/releases/latest) 下载 APK：

| 文件 | 适用 |
|---|---|
| `miaoqu-<版本>-arm64.apk` | 绝大多数手机和平板（推荐） |
| `miaoqu-<版本>-armv7.apk` | 较老的 32 位设备 |
| `miaoqu-<版本>-universal.apk` | 不确定时用这个，体积较大 |

App 内「设置 → 其他 → 版本与更新」会从 GitHub Releases 检查新版本，下载后校验 SHA-256 再安装。

**使用建议**：亮度调高、屏幕贴钢化膜；可在系统设置里开启「屏幕固定」，防止猫爪划出应用；每局 5–10 分钟，结束后给猫一点零食。

## 自己构建

需要 Flutter 3.47+、Android SDK 36。

```bash
cd app
flutter pub get
flutter test

# GitHub 渠道（带应用内更新）
flutter build apk --release --flavor github --split-per-abi

# 应用商店渠道（无自更新，不含"安装未知应用"权限）
flutter build appbundle --release --flavor store --dart-define=CHANNEL=store
```

没有 `android/key.properties` 时用 debug 签名构建，可以直接安装测试。

## 项目结构

```
app/                Flutter 工程
  lib/core/         设置、统计、素材加载、音效、更新检查
  lib/game/         游戏引擎（Ticker + CustomPainter）和 8 个玩法
  lib/ui/           主人界面
  assets/images/         写实素材
  assets/images_sketch/  手绘素材
  test/             玩法模拟、界面流程、截图测试
asset-scripts/      生成全部图片和音效的 Python 脚本
video/              宣传视频的旁白脚本和合成脚本
docs/PRIVACY.md     隐私政策
```

全部图片和音效都由 `asset-scripts/` 里的脚本程序化生成，没有使用第三方素材。

## 隐私

不收集任何个人信息，没有广告和统计 SDK。猫的名字和游戏记录只存在本机。详见 [隐私政策](docs/PRIVACY.md)。

## 许可

[MIT](LICENSE)
