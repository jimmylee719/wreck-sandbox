#!/bin/zsh
# Record the release media for one game version (scripted, nobody plays):
#   short.mp4   1080x1920, 60 fps, 20 s: a giant takes the town apart
#   build.mp4   1080x1920, 60 fps, 20 s: a house goes up piece by piece, hung on a crane
#   wide.mp4    1920x1080, 60 fps, 30 s: bombs, giant, black hole (Steam trailer / YouTube)
#   shot_*.png  1920x1080 stills (Steam store page) · contact_*.png  one look at every film
#   release.json  version, commit, changelog entry, tests, what was broken, ffprobe
# The films are directed by tools/film.gd. They are not in git: a folder that has films already is never recorded over.
# Usage: zsh tools/record_release.sh 0.4.0 [folder]      (16 GB: not while the AI studio is working)
set -e
cd "${0:A:h}/.."
VER=${1:?usage: record_release.sh <version> [folder]}
G=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
OUT=${2:-$PWD/media/releases/$VER}
if [[ -n "$(find $OUT -name '*.mp4' 2>/dev/null)" ]]; then echo "$OUT has films already; nothing recorded"; exit 1; fi
mkdir -p $OUT
OUT=${OUT:A}
SHA=$(git rev-parse --short HEAD)
trap 'rm -f override.cfg $OUT/_*' EXIT
echo "== $OUT (commit $SHA)"

echo "== tests"
($G --headless --path . --script res://tests/test_structure.gd 2>&1 || true) | grep -E "^(PASS|FAIL)" > $OUT/tests.txt || true
cat $OUT/tests.txt

record() {  # name width height
  local name=$1 from long
  echo "== $name ($2x$3)"
  printf '[display]\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\nwindow/stretch/mode="canvas_items"\n' $2 $3 > override.cfg
  $G --path . --fixed-fps 60 --write-movie $OUT/_$name.avi --script res://tools/film.gd -- --clean --quit-after=99999 --film=$name > $OUT/_$name.txt 2>&1 || true
  rm -f override.cfg
  grep -E "SCRIPT ERROR|^built" $OUT/_$name.txt || true
  read _ from long <<< "$(grep '^CUT' $OUT/_$name.txt)"
  sed -n 's/^FILM //p' $OUT/_$name.txt > $OUT/stats_$name.json
  # game mix is quiet on purpose (the player sets the volume); videos go to platform loudness
  ffmpeg -loglevel error -y -ss $from -i $OUT/_$name.avi -t $long -c:v libx264 -preset medium -crf 17 -pix_fmt yuv420p \
    -af "loudnorm=I=-14:TP=-1.5:LRA=11" -ar 48000 -c:a aac -b:a 192k -movflags +faststart $OUT/$name.mp4
  rm -f $OUT/_$name.avi
}
record short 1080 1920
record build 1080 1920
record wide 1920 1080
for ts in 8 13 27; do ffmpeg -loglevel error -y -ss $ts -i $OUT/wide.mp4 -frames:v 1 $OUT/shot_${ts}s.png; done
ffmpeg -loglevel error -y -i $OUT/short.mp4 -vf "fps=1/2.2,scale=270:-1,tile=9x1" -frames:v 1 $OUT/contact_short.png
ffmpeg -loglevel error -y -i $OUT/build.mp4 -vf "fps=1/2.2,scale=270:-1,tile=9x1" -frames:v 1 $OUT/contact_build.png
ffmpeg -loglevel error -y -i $OUT/wide.mp4 -vf "fps=1/2.5,scale=480:-1,tile=4x3" -frames:v 1 $OUT/contact_wide.png
python3 - "$OUT" "$VER" "$SHA" <<'PY'
import json, re, subprocess, sys, os
out, ver, sha = sys.argv[1:]
def film(name):
    f = name + ".mp4"
    r = json.loads(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=codec_type,width,height,r_frame_rate:format=duration",
                                   "-of", "json", os.path.join(out, f)], capture_output=True, text=True).stdout)
    v = next(s for s in r["streams"] if s["codec_type"] == "video")
    return {"file": f, "width": v["width"], "height": v["height"], "fps": v["r_frame_rate"], "seconds": round(float(r["format"]["duration"]), 2),
            "audio": any(s["codec_type"] == "audio" for s in r["streams"]), "stats": json.load(open(os.path.join(out, f"stats_{name}.json")))}
m = re.search(r"^## " + re.escape(ver) + r".*?(?=^## |\Z)", open("CHANGELOG.md", encoding="utf-8").read(), re.S | re.M)
tests = open(os.path.join(out, "tests.txt")).read()
rel = {"game": "Wreck Sandbox", "version": ver, "commit": sha, "changelog": m.group(0).strip() if m else "",
       "tests": {"passed": tests.count("PASS"), "failed": tests.count("FAIL")},
       **{k: film(k) for k in ("short", "build", "wide")},
       "shots": sorted(f for f in os.listdir(out) if f.startswith("shot_"))}
json.dump(rel, open(os.path.join(out, "release.json"), "w"), ensure_ascii=False, indent=2)
print(json.dumps({k: rel[k] for k in ("version", "tests", "short", "build", "wide")}, ensure_ascii=False))
PY
ls -la $OUT
