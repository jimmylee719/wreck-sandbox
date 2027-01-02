"""Copy generated SFX from the AI studio output into the game (res://assets/sfx) as OGG.

- trims leading silence, peak-normalises to -3 dBFS (Vorbis overshoots), 30 ms fade-out
- loops (*_loop / crane_diesel_idle) get a 0.4 s crossfade so they repeat seamlessly
- writes assets/PROVENANCE.md (what made each file, licence)
Run with: ~/.local/share/video-skills/venv/bin/python -I tools/sfx/import_sfx.py
"""
import json, os, subprocess, sys, tempfile, wave
import numpy as np

SRC = os.path.expanduser("~/Desktop/AI素材/sfx/wreck-sandbox")
GAME = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DST = os.path.join(GAME, "assets", "sfx")
SR = 44100
# game bank name -> (source file, maker, loop?, keep seconds)
PICK = json.load(open(os.path.join(os.path.dirname(__file__), "pick.json"), encoding="utf-8"))

def read(path):
    with tempfile.NamedTemporaryFile(suffix=".wav") as t:
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", path, "-ac", "1", "-ar", str(SR), "-c:a", "pcm_s16le", t.name], check=True)
        with wave.open(t.name) as w:
            return np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0

def write_ogg(x, path):
    x = np.clip(x, -1, 1)
    with tempfile.NamedTemporaryFile(suffix=".wav") as t:
        with wave.open(t.name, "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
            w.writeframes((x * 32767).astype(np.int16).tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", t.name, "-c:a", "libvorbis", "-q:a", "5", path], check=True)

os.makedirs(DST, exist_ok=True)
credits = ["# 素材來源（PROVENANCE）", "",
           "每個進遊戲的素材檔都記在這裡：誰做的、模型、授權、提示詞。這個檔由 `tools/sfx/import_sfx.py` 產生音效段；其他段手動維護。", "",
           "## 程式產生（沒有素材檔）", "",
           "| 內容 | 做法 | 授權 |", "|---|---|---|",
           "| 大樓、吊車、小鎮、車、樹、雲、TNT 的模型與顏色 | GDScript 程序化建模（`scripts/mesh_util.gd`、`structure.gd`、`crane.gd`、`town.gd`） | 本專案自有 |",
           "| 路口原型：可挖的地面、地鐵、水管、街道、遠景大樓、碎石煙塵 | GDScript 與 shader 程序化（`scripts/dig_terrain.gd`、`subway.gd`、`water_main.gd`、`blast_fx.gd`、`crossing.gd`、`soil／pool／facade.gdshader`） | 本專案自有 |",
           "| `media/crossing/target_A_blocky.jpg`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 1007） | Apache-2.0（模型）；輸出為本專案自有 |",
           "| `media/crossing/target_district.jpg`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 1011） | Apache-2.0（模型）；輸出為本專案自有 |",
           "| 地面格線 | shader（`scripts/ground.gdshader`） | 本專案自有 |",
           "| 煙塵、碎屑、爆炸光 | CPUParticles3D／程式 | 本專案自有 |", "",
           "## 音效（assets/sfx/）", "",
           "全部在本機生成，沒有使用第三方錄音。", "",
           "| 檔案 | 模型／工具 | 授權 | 提示詞或來源 |", "|---|---|---|---|"]
for name, spec in PICK.items():
    src = os.path.join(SRC, spec["file"])
    x = read(src)
    if spec.get("as_is"):
        pass   # already a seamless loop / finished sound
    elif spec.get("loop"):
        keep = int(spec.get("seconds", 6) * SR)
        at = int(spec.get("start", 0.3) * SR)
        x = x[at: at + keep] if len(x) > keep + at else x
        f = int(0.4 * SR)
        head, tail = x[:f], x[-f:]
        ramp = np.linspace(0, 1, f, dtype=np.float32)
        x = x[:-f].copy()
        x[:f] = head * ramp + tail * (1 - ramp)
    else:
        a = np.abs(x)
        start = int(np.argmax(a > 0.02 * a.max()))
        x = x[max(0, start - int(0.005 * SR)):]
        if spec.get("seconds"):
            x = x[: int(spec["seconds"] * SR)]
        n = min(len(x), int(0.03 * SR))
        x[-n:] *= np.linspace(1, 0, n, dtype=np.float32)
    if not spec.get("as_is"):
        x *= 10 ** (-3 / 20) / max(1e-6, np.abs(x).max())
    out = os.path.join(DST, name + ".ogg")
    write_ogg(x, out)
    credits.append(f"| {name}.ogg | {spec['maker']} | {spec['licence']} | {spec.get('prompt', spec['file'])} |")
    print(f"{name}.ogg  {len(x) / SR:.2f}s  <- {spec['file']}")
open(os.path.join(GAME, "assets", "PROVENANCE.md"), "w", encoding="utf-8").write("\n".join(credits) + "\n")
