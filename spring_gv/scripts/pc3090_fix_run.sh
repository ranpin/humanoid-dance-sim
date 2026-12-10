#!/bin/bash
# 3090: fix cp312 compiles (--no-build-isolation) then full-length spring GV+SAM3 run.
set -uo pipefail
die(){ echo "FATAL: $1"; exit 1; }
S=/workspace/workdir/src/projects/xbd3090
PY="$S/venv/bin/python"
export PIP_CONFIG_FILE=/dev/null
export PATH="$HOME/.local/bin:$S/venv/bin:$PATH"
export CUDA_HOME=/usr/local/cuda
export PATH="$CUDA_HOME/bin:$PATH"
export TORCH_CUDA_ARCH_LIST=8.6 MAX_JOBS=8
V2R="$S/spring-festival-dance-robot/video2robot"
PH="$V2R/third_party/PromptHMR"
HFWE="$S/hf_weights"
WORK="$S/work"

echo "############ FIX COMPILES (no-build-isolation, nvcc 12.1) ############"
cd "$S/detectron2" && uv pip install --python "$PY" -e . --no-build-isolation >"$WORK/d2b.log" 2>&1 && echo "COMPILE OK detectron2" || { tail -5 "$WORK/d2b.log"; die d2; }
DP="$PH/pipeline/droidcalib"
cd "$DP" && uv pip install --python "$PY" -e . --no-build-isolation >"$WORK/droidb.log" 2>&1 && echo "COMPILE OK droid" || { tail -5 "$WORK/droidb.log"; die droid; }
cd "$DP/thirdparty/lietorch" && uv pip install --python "$PY" -e . --no-build-isolation >"$WORK/lietorchb.log" 2>&1 && echo "COMPILE OK lietorch" || { tail -5 "$WORK/lietorchb.log"; die lietorch; }

echo "############ IMPORT CHECK ############"
"$PY" - <<'PYEOF' || die imports
for m in ["torch","detectron2","lietorch","droid_backends_intr","sam3","smplx","mujoco","mink","general_motion_retargeting","cv2"]:
    try: __import__(m); print("IMPORT OK:", m)
    except Exception as e: print("IMPORT FAIL:", m, repr(e)); raise
PYEOF

echo "############ FULL-LENGTH SPRING GV+SAM3 (540p30, static, no detrend) ############"
mkdir -p "$V2R/data/spring_gv"
ffmpeg -y -i "$HFWE/data/examples/dance_1.mp4" -vf "scale=-2:540,fps=30" -c:v libx264 -crf 18 -an "$V2R/data/spring_gv/original.mp4" || die prep
SAM3CKPT="$S/sam3.1_multiplex.pt"
[ -s "$SAM3CKPT" ] || die sam3ckpt
sed -i 's/^tracker: sam2/tracker: sam3/; s/^use_gv_orient: false/use_gv_orient: true/; s|^sam3_checkpoint_path: null|sam3_checkpoint_path: '"$SAM3CKPT"'|; s/^run_post_opt: true/run_post_opt: false/; s/^run_post_opt_cam: true/run_post_opt_cam: false/; s/^max_height: 896/max_height: 540/' "$PH/pipeline/config.yaml"
grep -E "^tracker:|^use_gv_orient:|^max_height:|^run_post_opt" "$PH/pipeline/config.yaml"
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True HF_ENDPOINT=https://hf-mirror.com HF_HUB_DISABLE_XET=1
cd "$V2R"
"$PY" scripts/extract_pose.py --project data/spring_gv --static-camera || die extract
"$PY" scripts/convert_to_robot.py --project data/spring_gv --all-tracks || die convert
mkdir -p "$WORK/output"; cd "$V2R/data/spring_gv"
cp -v robot_motion*.pkl smplx*.npz smplx_tracks.json original.mp4 "$WORK/output/" 2>/dev/null || true
ls -la "$WORK/output"
echo "############ PC3090 FULL GV DONE ############"