"""按 script.json 生成每段旁白，并写出时长 durations.json（供录屏按旁白长度录制）。"""
import asyncio, json, subprocess, sys
from pathlib import Path
import edge_tts

here = Path(__file__).parent
script = json.loads((here / 'script.json').read_text(encoding='utf-8'))
VOICE = 'zh-CN-YunxiNeural'

async def main():
    out = {}
    for s in script:
        mp3 = here / 'tts' / f"{s['id']}.mp3"
        if not mp3.exists():
            await edge_tts.Communicate(s['text'].replace('「', '').replace('」', ''), VOICE, rate='+8%').save(str(mp3))
        dur = float(subprocess.check_output(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', str(mp3)]).decode().strip())
        out[s['id']] = round(dur, 3)
        print(s['id'], dur)
    (here / 'durations.json').write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding='utf-8')

asyncio.run(main())
