#!/bin/zsh
# Record the release media for one game version (scripted, reproducible — no hand input):
#   media/releases/<version>/short.mp4   1080x1920, 60 fps, 19.5 s, loops (ends with a rewind to frame 0)
#   media/releases/<version>/wide.mp4    1920x1080, 60 fps, 30 s (Steam trailer / YouTube)
#   media/releases/<version>/shot_*.png  1920x1080 stills (Steam store page)
#   media/releases/<version>/release.json  version, commit, changelog entry, tests, demo stats, ffprobe
# Usage: zsh tools/record_release.sh 0.2.0      (don't run AI-studio generation at the same time: 16 GB)
set -e
cd "${0:A:h}/.."
VER=${1:?usage: record_release.sh <version>}
G=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
OUT=media/releases/$VER
mkdir -p $OUT
SHA=$(git rev-parse --short HEAD)
echo "== $OUT (commit $SHA)"

echo "== tests"
: > $OUT/tests.txt
for t in test_structure test_game; do
  $G --headless --path . --script res://tests/$t.gd 2>&1 | grep -E "PASS|FAIL" >> $OUT/tests.txt || true
done
cat $OUT/tests.txt

record() {  # name width height seconds extra-args...
  local name=$1 w=$2 h=$3 secs=$4; shift 4
  printf '[display]\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\nwindow/stretch/mode="canvas_items"\n' $w $h > override.cfg
  $G --path . --write-movie $PWD/$OUT/_$name.avi -- --demo-length=$secs --hud=links --stats-out=$PWD/$OUT/stats_$name.json "$@" 2>&1 | grep -E "frames at|SCRIPT ERROR" || true
  rm -f override.cfg
  if [[ $name == short ]]; then
    # loop check on the lossless recording (H.264 adds its own differences): first vs last frame, >40 dB = seamless
    ffmpeg -loglevel error -y -i $OUT/_$name.avi -frames:v 1 $OUT/_f0.png
    ffmpeg -loglevel error -y -sseof -0.02 -i $OUT/_$name.avi -frames:v 1 $OUT/_fl.png
    LOOP=$(ffmpeg -i $OUT/_f0.png -i $OUT/_fl.png -lavfi psnr -f null - 2>&1 | sed -n 's/.*average:\([0-9.inf]*\).*/\1/p')
    rm -f $OUT/_f0.png $OUT/_fl.png
  fi
  # game mix is quiet on purpose (the player sets the volume); videos go to platform loudness
  ffmpeg -loglevel error -y -i $OUT/_$name.avi -c:v libx264 -preset medium -crf 17 -pix_fmt yuv420p \
    -af "loudnorm=I=-14:TP=-1.5:LRA=11" -ar 48000 -c:a aac -b:a 192k -shortest -movflags +faststart $OUT/$name.mp4
  rm -f $OUT/_$name.avi
}
echo "== short (9:16)"; record short 1080 1920 19.5 --vertical
echo "== wide (16:9)";  record wide 1920 1080 30
for ts in 8 27.0 28.6; do ffmpeg -loglevel error -y -ss $ts -i $OUT/wide.mp4 -frames:v 1 $OUT/shot_${ts}s.png; done
ffmpeg -loglevel error -y -i $OUT/short.mp4 -vf "fps=1/2.2,scale=270:-1,tile=9x1" -frames:v 1 $OUT/contact_short.png
ffmpeg -loglevel error -y -i $OUT/wide.mp4 -vf "fps=1/3.4,scale=480:-1,tile=3x3" -frames:v 1 $OUT/contact_wide.png
python3 - "$OUT" "$VER" "$SHA" "$LOOP" <<'PY'
import json, re, subprocess, sys, os
out, ver, sha, loop = sys.argv[1:]
def probe(f):
    r = json.loads(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=codec_type,width,height,r_frame_rate,duration:format=duration",
                                   "-of", "json", os.path.join(out, f)], capture_output=True, text=True).stdout)
    v = next(s for s in r["streams"] if s["codec_type"] == "video")
    return {"width": v["width"], "height": v["height"], "fps": v["r_frame_rate"], "seconds": round(float(r["format"]["duration"]), 2),
            "video_seconds": round(float(v.get("duration", 0)), 2),
            "audio": any(s["codec_type"] == "audio" for s in r["streams"])}
cl = open("CHANGELOG.md", encoding="utf-8").read()
m = re.search(r"^## " + re.escape(ver) + r".*?(?=^## |\Z)", cl, re.S | re.M)
tests = open(os.path.join(out, "tests.txt")).read()
def load(p):
    try: return json.load(open(os.path.join(out, p)))
    except Exception: return None
rel = {"game": "Wreck Sandbox", "version": ver, "commit": sha,
       "changelog": m.group(0).strip() if m else "",
       "tests": {"passed": tests.count("PASS"), "failed": tests.count("FAIL")},
       "short": dict(probe("short.mp4"), file="short.mp4", loop_psnr_db=loop, stats=load("stats_short.json")),
       "wide": dict(probe("wide.mp4"), file="wide.mp4", stats=load("stats_wide.json")),
       "shots": sorted(f for f in os.listdir(out) if f.startswith("shot_")),
       "short_timeline": "0 s ball already swinging -> wall hits -> heavy balls ~8 s and ~10.7 s -> TNT 15 s -> blast 16.2 s -> building topples 16.5-18.9 s -> 0.6 s rewind back to frame 0"}
json.dump(rel, open(os.path.join(out, "release.json"), "w"), ensure_ascii=False, indent=2)
print(json.dumps({k: rel[k] for k in ("version", "tests")}, ensure_ascii=False))
for k in ("short", "wide"):
    print(k, {x: rel[k][x] for x in ("width", "height", "fps", "seconds", "audio")}, "loop_psnr_db=" + str(rel[k].get("loop_psnr_db", "-")))
PY
ls -la $OUT
