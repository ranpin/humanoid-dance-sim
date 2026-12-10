#!/bin/bash
# pc-3070 (RTX 3070 8GB) persistent setup + 60s xinbaodao extract/convert.
# Idempotent: skips env/weights if already present. Run via ssh ControlMaster.
set -uo pipefail
die(){ echo "FATAL: $1"; exit 1; }
SCRATCH=/data/tmp/chenrunbin/xbd_scratch
mkdir -p "$SCRATCH" || die "scratch"
WORK="$SCRATCH/work"; mkdir -p "$WORK"
CONDA=/data/tmp/chenrunbin/miniconda3
[ -x "$CONDA/bin/conda" ] || CONDA="$SCRATCH/miniconda3"
PY="$CONDA/envs/v2r/bin/python"
PIP="$CONDA/envs/v2r/bin/pip"
ACT="source $CONDA/etc/profile.d/conda.sh && conda activate v2r"
V2R="$SCRATCH/spring-festival-dance-robot/video2robot"
PH="$V2R/third_party/PromptHMR"
GMRD="$V2R/third_party/GMR"
HFWE="$SCRATCH/hf_weights"

echo "############ STEP 1: conda env v2r py3.11 + torch2.4 cu121 ############"
if [ ! -x "$CONDA/bin/conda" ]; then
  wget -q https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh -O "$SCRATCH/miniconda.sh" || die "miniconda dl"
  bash "$SCRATCH/miniconda.sh" -b -p "$CONDA" || die "miniconda install"
fi
"$CONDA/bin/conda" tos accept --override-channels --channel https://repo.anaconda.com/pkgs/main || true
"$CONDA/bin/conda" tos accept --override-channels --channel https://repo.anaconda.com/pkgs/r || true
if [ ! -x "$PY" ]; then
  "$CONDA/bin/conda" create -y -n v2r python=3.11.9 -c conda-forge --override-channels || die "conda create"
  "$PIP" install torch==2.4.0 torchvision==0.19.0 torchaudio==2.4.0 --index-url https://download.pytorch.org/whl/cu121 || die "torch"
  "$PIP" install --upgrade "setuptools<81" pip || die "setuptools"
  "$PIP" install torch-scatter -f https://data.pyg.org/whl/torch-2.4.0+cu121.html || echo "WARN torch-scatter"
  "$CONDA/bin/conda" install -y -n v2r -c conda-forge ffmpeg || echo "WARN conda ffmpeg"
fi
export PATH="$CONDA/envs/s3/bin:$CONDA/envs/v2r/bin:$PATH"

echo "############ STEP 2: clone spring repo ############"
cd "$SCRATCH"
[ -d "$SCRATCH/spring-festival-dance-robot/.git" ] || git clone https://github.com/ranpin/spring-festival-dance-robot.git || die "clone"
[ -d "$PH" ] || die "PromptHMR missing"
grep -q "keyframe_search" "$PH/pipeline/config.yaml" || die "detection fix missing"
grep -q "offload_state_to_cpu" "$PH/pipeline/tools.py" || die "offload fix missing"

echo "############ STEP 3: PromptHMR reqs + chumpy + xformers ############"
if [ ! -f "$SCRATCH/.deps_done" ]; then
  "$PIP" install -r "$PH/requirements.txt" || die "PH reqs"
  "$PIP" install opencv-python-headless || echo "WARN headless cv2"
  mkdir -p "$PH/python_libs"
  [ -d "$PH/python_libs/chumpy" ] || git clone https://github.com/Arthur151/chumpy "$PH/python_libs/chumpy" || echo "WARN chumpy clone"
  "$PIP" install -e "$PH/python_libs/chumpy" --no-build-isolation || echo "WARN chumpy"
  "$PIP" install -U xformers==0.0.27.post2 --index-url https://download.pytorch.org/whl/cu121 --no-deps || echo "WARN xformers"
  "$PIP" install mujoco mink loop-rate-limiters "imageio[ffmpeg]" rich || die "gmr deps"
  "$PIP" install -e "$V2R" || die "install v2r"
  "$PIP" install -e "$GMRD" || echo "WARN GMR editable"
  touch "$SCRATCH/.deps_done"
fi

echo "############ STEP 4: HF weights (hf-mirror) + droid.pth ############"
if [ ! -d "$HFWE/data/pretrain" ]; then
  "$PIP" install -U huggingface_hub || die "hf_hub"
  export HF_HUB_DISABLE_XET=1 HF_ENDPOINT=https://hf-mirror.com
  "$PY" - <<PYEOF || die "HF weights"
import os
os.environ["HF_HUB_DISABLE_XET"]="1"; os.environ["HF_ENDPOINT"]="https://hf-mirror.com"
from huggingface_hub import snapshot_download, hf_hub_download
p = snapshot_download(repo_id="Datawhale/spring-festival-wushu-robot-replication-model",
    local_dir="$HFWE", ignore_patterns=["data/annotations/*"])
print("HF weights ->", p)
d = hf_hub_download(repo_id="vslamlab/droidslam", filename="droid.pth", local_dir="$HFWE/droid")
print("droid.pth ->", d)
PYEOF
fi
rm -rf "$PH/data"; ln -s "$HFWE/data" "$PH/data" || die "symlink data"
cp "$HFWE/droid/droid.pth" "$PH/data/pretrain/droid.pth" || die "droid.pth"

echo "############ STEP 5: cp311 wheels + GVHMR body files ############"
if [ ! -f "$SCRATCH/.wheels_done" ]; then
  "$PIP" install "$HFWE/data/wheels/detectron2-0.8-cp311-cp311-linux_x86_64.whl" || die "detectron2"
  "$PIP" install "$HFWE/data/wheels/droid_backends_intr-0.3-cp311-cp311-linux_x86_64.whl" || die "droid_backends"
  "$PIP" install "$HFWE/data/wheels/lietorch-0.3-cp311-cp311-linux_x86_64.whl" || die "lietorch"
  "$PIP" install "$HFWE/data/wheels/sam2-1.5-cp311-cp311-linux_x86_64.whl" || die "sam2"
  touch "$SCRATCH/.wheels_done"
fi
BMD="$PH/pipeline/gvhmr/hmr4d/utils/body_model"
GVRAW="https://github.com/zju3dv/GVHMR/raw/main/hmr4d/utils/body_model"
for f in coco_aug_dict.pth smplx2smpl_sparse.pt smpl_coco17_J_regressor.pt smpl_neutral_J_regressor.pt smpl_3dpw14_J_regressor_sparse.pt smplx_verts437.pt; do
  [ -s "$BMD/$f" ] || wget -q -O "$BMD/$f" "$GVRAW/$f" || echo "WARN $f"
done
[ -s "$BMD/coco_aug_dict.pth" ] || die "coco_aug_dict.pth missing"

echo "############ STEP 6: smoke ############"
"$PY" - <<'PYEOF' | tee "$WORK/setup_report.txt"
import torch
print("torch", torch.__version__, "cuda", torch.cuda.is_available())
if torch.cuda.is_available():
    x=torch.randn(512,512,device="cuda"); y=x@x; torch.cuda.synchronize()
    print("cuda OK", torch.cuda.get_device_name(0))
for m in ["detectron2","lietorch","sam2","droid_backends_intr","mujoco","mink","smplx","general_motion_retargeting","cv2"]:
    try: __import__(m); print("IMPORT OK:", m)
    except Exception as e: print("IMPORT FAIL:", m, repr(e))
PYEOF

echo "############ STEP 7: spring source + extract STATIC GV (post_opt off) ############"
mkdir -p "$V2R/data/xbd_test"
ffmpeg -y -i "$HFWE/data/examples/dance_1.mp4" -t 20 -vf scale=-2:540 -c:v libx264 -crf 18 -an "$V2R/data/xbd_test/original.mp4" || die "springvideo20s"
sed -i 's/^run_post_opt: true/run_post_opt: false/; s/^use_gv_orient: false/use_gv_orient: true/; s/^run_post_opt_cam: true/run_post_opt_cam: false/; s/^max_height: 896/max_height: 540/' "$PH/pipeline/config.yaml"
# 8GB VRAM: vit_large depth model OOMs at 720p; vit_small fits and keeps 6-person detection.
sed -i 's/^depth_method: metric3d_vit_large/depth_method: metric3d_vit_small/' "$PH/pipeline/config.yaml"
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True
# box blocks huggingface.co; timm CLIP backbone for metric3d must come via mirror.
export HF_ENDPOINT=https://hf-mirror.com HF_HUB_DISABLE_XET=1
bash -c "$ACT && cd '$V2R' && python scripts/extract_pose.py --project data/xbd_test --static-camera" || die "extract_pose"

echo "############ STEP 8: convert (NO detrend: preserve real root movement) ############"
bash -c "$ACT && cd '$V2R' && python scripts/convert_to_robot.py --project data/xbd_test --all-tracks" || die "convert"

echo "############ STEP 9: collect ############"
mkdir -p "$WORK/output"
cd "$V2R/data/xbd_test"
cp -v robot_motion*.pkl smplx*.npz smplx_tracks.json original.mp4 "$WORK/output/" 2>/dev/null || true
ls -la "$WORK/output"
echo "############ PC3070 DONE ############"