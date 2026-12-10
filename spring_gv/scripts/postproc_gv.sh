#!/bin/bash
# Mac postproc: 3090 GMR pkl -> spring_to_npz -> BONES-SEED full_eval -> assemble
# -> render_formation (fixed-cam, bright, spread) -> hstack with real human original.
# Usage: postproc_gv.sh SRC_DIR OUT_MP4   (SRC_DIR holds robot_motion_track_*.pkl)
set -uo pipefail
die(){ echo "FATAL: $1"; exit 1; }
SRC="$(cd "$1" && pwd)"; OUT="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
RECON=/Users/ranpin/projects/supermimic-boneseed-recon
ASSETS="$RECON/boneseed_assets"
PY=/Users/ranpin/projects/xinbaodao-dance/.venv-render/bin/python
RENDER=/Users/ranpin/projects/humanoid-dance-sim/scripts/render_formation.py
HUMAN=/Users/ranpin/projects/humanoid-dance-replay/docs/human_dance.mp4
cd "$RECON" || die recon
mkdir -p ckpt

pkls=$(ls "$SRC"/robot_motion_track_*.pkl 2>/dev/null)
[ -n "$pkls" ] || die "no robot_motion_track_*.pkl in $SRC"
N=0
for pkl in $pkls; do
  idx=$(basename "$pkl" | sed -E 's/robot_motion_track_([0-9]+)\.pkl/\1/')
  name="spring_gv_track${idx}"
  echo "=== $name <- $pkl"
  "$PY" spring_to_npz.py --pkl "$pkl" --name "$name" --assets "$ASSETS" || die "npz $name"
  "$PY" full_eval.py --assets "$ASSETS" --motion "$name" --out "ckpt/bs_gv_track${idx}.npz" --clip-name "$name" || die "eval $name"
  N=$((N+1))
done
echo "=== assemble ($N tracks)"
"$PY" assemble_gv.py || die assemble
echo "=== render formation (fixed-cam bright, N=$N)"
"$PY" "$RENDER" ckpt/bs_gv_all.npz "$OUT" --fixed-cam --bright --num-robots "$N" || die render

# side-by-side: real human original (left) vs robot simulation (right), 30fps, equal height
TMP="${OUT%.mp4}_sbs.mp4"
ffmpeg -y -i "$HUMAN" -i "$OUT" -filter_complex \
  "[0:v]fps=30,scale=-2:540,setsar=1[l];[1:v]fps=30,scale=-2:540,setsar=1[r];[l][r]hstack=shortest=1[v]" \
  -map "[v]" -c:v libx264 -crf 18 -pix_fmt yuv420p -movflags +faststart "$TMP" || die composite
echo "=== DONE: $OUT (render) + $TMP (side-by-side)"
ls -la "$OUT" "$TMP"