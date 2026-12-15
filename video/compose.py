"""把录屏片段 + 旁白 + 字幕合成为宣传视频 out/miaoqu-promo.mp4。

每段时长 = max(旁白 + 0.7s, min(录屏长度, 旁白 + 3.5s), 2.4s)；录屏短了冻结最后一帧，长了截掉。
画面：1920x1080 浅灰底，App 画面居中偏上带圆角，下方黑色字幕。
"""
import json, subprocess, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

here = Path(__file__).parent
root = here.parent
work = here / 'build'
work.mkdir(exist_ok=True)
script = json.loads((here / 'script.json').read_text(encoding='utf-8'))
dur = json.loads((here / 'durations.json').read_text(encoding='utf-8'))

W, H, FPS = 1920, 1080, 30
BG = (247, 247, 247)
FONT_B = 'C:/Windows/Fonts/Dengb.ttf'
FONT = 'C:/Windows/Fonts/Deng.ttf'
ICON = root / 'app/assets/images/icon/app_icon.png'
APP_NAME = '逗猫神器'
REPO = 'github.com/cnklpz/miaoqu'

# 画面区域：App 录屏（平板 1280x800 比例）放在 1472x920 里
VIEW_W, VIEW_H, VIEW_Y = 1472, 920, 36
CAP_Y = VIEW_Y + VIEW_H + 18  # 字幕区顶


def ff(*args):
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', *args], check=True)


def probe(p):
    return float(subprocess.check_output(
        ['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', str(p)]).decode().strip())


def rounded_mask(w, h, r):
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), r, fill=255)
    return m


def caption_png(text, path):
    """透明底的字幕层（整屏大小，只在下方画字）。"""
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FONT_B, 46)
    tw = d.textlength(text, font=f)
    d.text(((W - tw) / 2, CAP_Y + 8), text, font=f, fill=(17, 17, 17, 255))
    im.save(path)


def frame_png(view_w, view_h, path):
    """底板：浅灰背景 + App 画面位置的细边框和阴影，App 画面之后叠在中间。"""
    im = Image.new('RGB', (W, H), BG)
    d = ImageDraw.Draw(im)
    x = (W - view_w) // 2
    # 柔和投影（纯色叠几层，不用渐变）
    for i, a in enumerate([10, 7, 4]):
        o = 4 + i * 4
        d.rounded_rectangle((x - o + 2, VIEW_Y - o + 8, x + view_w + o - 2, VIEW_Y + view_h + o + 8), 28 + o,
                            fill=tuple(max(0, c - a) for c in BG))
    d.rounded_rectangle((x - 2, VIEW_Y - 2, x + view_w + 1, VIEW_Y + view_h + 1), 26, fill=(214, 214, 214))
    im.save(path)
    mask = rounded_mask(view_w, view_h, 24)
    mask.save(path.with_name(path.stem + '_mask.png'))


def card_png(kind, path):
    im = Image.new('RGB', (W, H), BG)
    d = ImageDraw.Draw(im)
    icon = Image.open(ICON).convert('RGBA').resize((220, 220), Image.LANCZOS)
    im.paste(icon, ((W - 220) // 2, 250), rounded_mask(220, 220, 48))
    fb = ImageFont.truetype(FONT_B, 96)
    f = ImageFont.truetype(FONT, 40)
    def center(t, font, y, fill):
        d.text(((W - d.textlength(t, font=font)) / 2, y), t, font=font, fill=fill)
    center(APP_NAME, fb, 510, (17, 17, 17))
    if kind == 'title':
        center('给猫玩的平板游戏 · 8 种猎物 · 安卓', f, 650, (110, 110, 110))
    else:
        center('开源 · 免费 · 无广告', f, 650, (110, 110, 110))
        fm = ImageFont.truetype(FONT_B, 48)
        t = REPO
        tw = d.textlength(t, font=fm)
        d.rounded_rectangle(((W - tw) / 2 - 36, 740, (W + tw) / 2 + 36, 830), 45, fill=(17, 17, 17))
        d.text(((W - tw) / 2, 757), t, font=fm, fill=(255, 255, 255))
    im.save(path)


def build_segment(i, s):
    sid = s['id']
    narr = here / 'tts' / f'{sid}.mp3'
    seg_len = max(dur[sid] + 0.7, 2.4)
    out = work / f'{i:02d}_{sid}.mp4'
    cap = work / f'{sid}_cap.png'
    caption_png(s['text'].replace('「', '“').replace('」', '”'), cap)
    fade = f'fade=t=in:st=0:d=0.25,fade=t=out:st={seg_len - 0.25:.3f}:d=0.25'
    if s['kind'] == 'card':
        card = work / f'{sid}_card.png'
        card_png('title' if sid == 's01_title' else 'end', card)
        ff('-loop', '1', '-framerate', str(FPS), '-t', f'{seg_len:.3f}', '-i', str(card),
           '-i', str(narr),
           '-filter_complex', f'[0:v]{fade},format=yuv420p[v];[1:a]adelay=250|250,apad,atrim=0:{seg_len:.3f}[a]',
           '-map', '[v]', '-map', '[a]', '-r', str(FPS), '-c:v', 'libx264', '-crf', '17', '-preset', 'medium',
           '-c:a', 'aac', '-b:a', '160k', '-ar', '48000', '-ac', '2', str(out))
        return out

    clip = here / 'clips' / f'{sid}.mp4'
    clen = probe(clip)
    # 录屏比旁白长时多放一会儿（最多多 3.5 秒），让画面演示完整
    seg_len = max(dur[sid] + 0.7, min(clen, dur[sid] + 3.5), 2.4)
    fade = f'fade=t=in:st=0:d=0.25,fade=t=out:st={seg_len - 0.25:.3f}:d=0.25'
    # 竖屏手机片段按高度适配，横屏平板按宽度适配
    probe_wh = subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries',
                                        'stream=width,height', '-of', 'csv=p=0', str(clip)]).decode().strip().split(',')
    cw, ch = int(probe_wh[0]), int(probe_wh[1])
    if cw >= ch:
        vw, vh = VIEW_W, int(VIEW_W * ch / cw) // 2 * 2
    else:
        vh = VIEW_H
        vw = int(VIEW_H * cw / ch) // 2 * 2
    base = work / f'frame_{vw}x{vh}.png'
    if not base.exists():
        frame_png(vw, vh, base)
    mask = base.with_name(base.stem + '_mask.png')
    x = (W - vw) // 2
    pad = max(0.0, seg_len - clen)
    vchain = (f'[0:v]fps={FPS},scale={vw}:{vh}:flags=lanczos,tpad=stop_mode=clone:stop_duration={pad + 0.1:.3f},'
              f'trim=0:{seg_len:.3f},setpts=PTS-STARTPTS,format=rgba[c];'
              f'[c][3:v]alphamerge[cr];'
              f'[1:v][cr]overlay={x}:{VIEW_Y}[b];[b][2:v]overlay=0:0,{fade},format=yuv420p[v]')
    ff('-i', str(clip),
       '-loop', '1', '-framerate', str(FPS), '-t', f'{seg_len:.3f}', '-i', str(base),
       '-loop', '1', '-framerate', str(FPS), '-t', f'{seg_len:.3f}', '-i', str(cap),
       '-loop', '1', '-framerate', str(FPS), '-t', f'{seg_len:.3f}', '-i', str(mask),
       '-i', str(narr),
       '-filter_complex', vchain + f';[4:a]adelay=200|200,apad,atrim=0:{seg_len:.3f}[a]',
       '-map', '[v]', '-map', '[a]', '-r', str(FPS), '-c:v', 'libx264', '-crf', '17', '-preset', 'medium',
       '-c:a', 'aac', '-b:a', '160k', '-ar', '48000', '-ac', '2', str(out))
    return out


def main():
    only = set(sys.argv[1:])
    segs = []
    for i, s in enumerate(script):
        p = work / f"{i:02d}_{s['id']}.mp4"
        if not only or s['id'] in only or not p.exists():
            build_segment(i, s)
            print('built', s['id'])
        segs.append(p)
    lst = work / 'list.txt'
    lst.write_text(''.join(f"file '{p.as_posix()}'\n" for p in segs), encoding='utf-8')
    out = root / 'out' / 'miaoqu-promo.mp4'
    ff('-f', 'concat', '-safe', '0', '-i', str(lst), '-c', 'copy', '-movflags', '+faststart', str(out))
    print(out, f'{probe(out):.1f}s')


if __name__ == '__main__':
    main()
