#!/bin/zsh
# How fast is the game? The same bombs on the same district, three times; a new version may not lose more than 10 %.
#   zsh tools/bench.sh [game folder]      (Apple M6, 16 GB: about 92 fps on 2027-01-02)
cd "${1:-${0:A:h}/..}"
G=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
for i in 1 2 3; do
  $G --path . --disable-vsync --resolution 1600x900 -- --time=8.2 --cam=30,-32,330,0,0,0 --drop=60,60,1@3 --drop=0,40,1@5 --stats --quit-after=11 2>&1 | grep -oE "STATS avg [0-9.]+ ms \\([0-9]+ fps\\)|SCRIPT ERROR.*"
done
