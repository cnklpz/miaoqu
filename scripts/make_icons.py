"""从 Codex 素材生成 Android 启动器图标（传统 + 自适应）。"""
import sys
from pathlib import Path
from PIL import Image

root = Path(sys.argv[1])
res = root / 'app/android/app/src/main/res'
icon = Image.open(root / 'assets/images/icon/app_icon.png').convert('RGBA')
fg = Image.open(root / 'assets/images/icon/app_icon_fg.png').convert('RGBA')
dens = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
for d, k in dens.items():
    out = res / f'mipmap-{d}'
    out.mkdir(parents=True, exist_ok=True)
    icon.resize((int(48 * k), int(48 * k)), Image.LANCZOS).save(out / 'ic_launcher.png')
    fg.resize((int(108 * k), int(108 * k)), Image.LANCZOS).save(out / 'ic_launcher_foreground.png')
# 背景色取图标角落附近的颜色
r, g, b, _ = icon.getpixel((int(icon.width * 0.12), int(icon.height * 0.5)))
color = f'#{r:02X}{g:02X}{b:02X}'
(res / 'values').mkdir(exist_ok=True)
(res / 'values/ic_launcher_background.xml').write_text(
    f'<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">{color}</color>\n</resources>\n', encoding='utf-8')
(res / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(res / 'mipmap-anydpi-v26/ic_launcher.xml').write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@color/ic_launcher_background"/>\n'
    '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
    '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n'
    '</adaptive-icon>\n', encoding='utf-8')
print('background', color)
