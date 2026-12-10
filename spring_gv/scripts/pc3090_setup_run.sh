#!/bin/bash
# 3090 (24GB sm86) venv-based setup + spring full-length GV-orient + SAM3 run. No conda.
set -uo pipefail
die(){ echo "FATAL: $1"; exit 1; }
SCRATCH=/workspace/workdir/src/projects/xbd3090
mkdir -p "$SCRATCH" || die scratch
# NGC Docker image: /usr/pip.conf extra-index ngc DNS-dead hangs pip; ignore all pip config.
export PIP_CONFIG_FILE=/dev/null
export UV_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple
WORK="$SCRATCH/work"; mkdir -p "$WORK"
VENV="$SCRATCH/venv"
PY="$VENV/bin/python"; PIP="$VENV/bin/pip"
V2R="$SCRATCH/spring-festival-dance-robot/video2robot"
PH="$V2R/third_party/PromptHMR"
GMRD="$V2R/third_party/GMR"
HFWE="$SCRATCH/hf_weights"

echo "############ STEP 1: uv + py3.12 venv + torch2.7 cu126 ############"
export PATH="$HOME/.local/bin:$PATH"
command -v uv >/dev/null || curl -LsSf https://astral.sh/uv/install.sh | sh || die uv
export PATH="$HOME/.local/bin:$PATH"
[ -x "$PY" ] || uv venv "$VENV" --python 3.12 || die venv
uv pip install --python "$PY" torch==2.7.0 torchvision==0.22.0 --index-url https://download.pytorch.org/whl/cu126 || die torch
uv pip install --python "$PY" "setuptools<81" || die setuptools
"$PY" -c "import torch;print('torch',torch.__version__,'cuda',torch.cuda.is_available(),torch.cuda.get_device_name(0))" | tee "$WORK/env_report.txt"

echo "############ STEP 2: sam3 + hidden deps ############"
if [ ! -f "$SCRATCH/.sam3_done" ]; then
  uv pip install --python "$PY" "sam3[train,dev] @ git+https://github.com/facebookresearch/sam3.git" || die sam3
  uv pip install --python "$PY" einops psutil omegaconf pycocotools hydra-core fvcore scipy scikit-image \
    numba pandas python-rapidjson tensordict open_clip_torch triton ftfy regex matplotlib pillow opencv-python-headless || echo WARN deps
  uv pip install --python "$PY" --force-reinstall --no-deps torch==2.7.0 torchvision==0.22.0 --index-url https://download.pytorch.org/whl/cu126 || die torchpin
  touch "$SCRATCH/.sam3_done"
fi
"$PY" -c "import sam3;print('sam3 OK')" | tee -a "$WORK/env_report.txt" || die sam3import

echo "############ STEP 3: clone spring + PromptHMR deps + cp312 compiles ############"
cd "$SCRATCH"
[ -d spring-festival-dance-robot/.git ] || git clone https://github.com/ranpin/spring-festival-dance-robot.git || die clone
grep -q use_gv_orient "$PH/pipeline/config.yaml" || die "GV code missing"
if [ ! -f "$SCRATCH/.deps_done" ]; then
  uv pip install --python "$PY" -r "$PH/requirements.txt" || die PHreqs
  mkdir -p "$PH/python_libs"
  [ -d "$PH/python_libs/chumpy" ] || git clone https://github.com/Arthur151/chumpy "$PH/python_libs/chumpy" || echo WARN chumpy
  uv pip install --python "$PY" -e "$PH/python_libs/chumpy" --no-build-isolation || echo WARN chumpyinst
  uv pip install --python "$PY" mujoco mink loop-rate-limiters "imageio[ffmpeg]" rich || die gmrdeps
  uv pip install --python "$PY" -e "$V2R" || die v2r
  uv pip install --python "$PY" -e "$GMRD" || echo WARN gmr
  uv pip install --python "$PY" nvidia-cuda-nvcc-cu12==12.6.* || echo WARN nvcc
  touch "$SCRATCH/.deps_done"
fi
# cp312 compiles: detectron2 + droid_backends_intr + lietorch (DROID-SLAM thirdparty)
if [ ! -f "$SCRATCH/.compile_done" ]; then
  [ -d detectron2 ] || git clone -q https://github.com/facebookresearch/detectron2.git || echo WARN d2clone
  [ -d DROID-SLAM ] || git clone -q --recurse-submodules https://github.com/princeton-vl/DROID-SLAM.git || echo WARN droidclone
  DP="$PH/pipeline/droidcalib"
  [ -d "$DP/thirdparty" ] || cp -r "$SCRATCH/DROID-SLAM/thirdparty" "$DP/thirdparty" || echo WARN thirdparty
  export PATH="$VENV/bin:$PATH"
  NVCCBIN=$("$PY" -c "import nvidia.cuda_nvcc,os;print(os.path.join(os.path.dirname(nvidia.cuda_nvcc.__file__),'bin'))" 2>/dev/null)
  [ -n "$NVCCBIN" ] && export PATH="$NVCCBIN:$PATH"
  (cd detectron2 && uv pip install --python "$PY" -e . >"$WORK/d2.log" 2>&1 && echo "COMPILE OK detectron2" || echo "COMPILE FAIL detectron2") | tee -a "$WORK/env_report.txt"
  (cd "$DP" && uv pip install --python "$PY" -e . >"$WORK/droid.log" 2>&1 && echo "COMPILE OK droid" || echo "COMPILE FAIL droid") | tee -a "$WORK/env_report.txt"
  LT="$DP/thirdparty/lietorch"
  if [ -d "$LT" ]; then (cd "$LT" && uv pip install --python "$PY" -e . >"$WORK/lietorch.log" 2>&1 && echo "COMPILE OK lietorch" || echo "COMPILE FAIL lietorch") | tee -a "$WORK/env_report.txt"; fi
  touch "$SCRATCH/.compile_done"
fi

echo "############ STEP 4: weights (hf-mirror) + GVHMR files + sam3 ckpt ############"
if [ ! -d "$HFWE/data/pretrain" ]; then
  HF_ENDPOINT=https://hf-mirror.com HF_HUB_DISABLE_XET=1 "$PY" - <<PYEOF || die hfweights
import os
os.environ["HF_ENDPOINT"]="https://hf-mirror.com"; os.environ["HF_HUB_DISABLE_XET"]="1"
from huggingface_hub import snapshot_download, hf_hub_download
p=snapshot_download("Datawhale/spring-festival-wushu-robot-replication-model", local_dir="$HFWE", ignore_patterns=["data/annotations/*"])
print("weights",p)
d=hf_hub_download("vslamlab/droidslam","droid.pth",local_dir="$HFWE/droid"); print("droid",d)
PYEOF
fi
rm -rf "$PH/data"; ln -s "$HFWE/data" "$PH/data" || die symlink
cp "$HFWE/droid/droid.pth" "$PH/data/pretrain/droid.pth" || die droidpth
BMD="$PH/pipeline/gvhmr/hmr4d/utils/body_model"
for f in coco_aug_dict.pth smplx2smpl_sparse.pt smpl_coco17_J_regressor.pt smpl_neutral_J_regressor.pt smpl_3dpw14_J_regressor_sparse.pt smplx_verts437.pt; do
  [ -s "$BMD/$f" ] || wget -q -O "$BMD/$f" "https://github.com/zju3dv/GVHMR/raw/main/hmr4d/utils/body_model/$f" || echo "WARN $f"
done
[ -s "$BMD/coco_aug_dict.pth" ] || die coco_aug
SAM3CKPT="$SCRATCH/sam3.1_multiplex.pt"
[ -s "$SAM3CKPT" ] || { echo "SAM3_CKPT_MISSING env-only; scp ckpt then re-run"; exit 0; }

echo "############ STEP 5: spring full-length GV+SAM3 static run ############"
mkdir -p "$V2R/data/spring_gv"
cp "$HFWE/data/examples/dance_1.mp4" "$V2R/data/spring_gv/original.mp4" || die springvideo
sed -i 's/^tracker: sam2/tracker: sam3/; s/^use_gv_orient: false/use_gv_orient: true/; s|^sam3_checkpoint_path: null|sam3_checkpoint_path: '"$SAM3CKPT"'|; s/^run_post_opt: true/run_post_opt: false/; s/^run_post_opt_cam: true/run_post_opt_cam: false/' "$PH/pipeline/config.yaml"
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True HF_ENDPOINT=https://hf-mirror.com HF_HUB_DISABLE_XET=1
export PATH="$VENV/bin:$PATH"
bash -c "source $VENV/bin/activate && cd '$V2R' && python scripts/extract_pose.py --project data/spring_gv --static-camera" || die extract
bash -c "source $VENV/bin/activate && cd '$V2R' && python scripts/convert_to_robot.py --project data/spring_gv --all-tracks" || die convert
mkdir -p "$WORK/output"; cd "$V2R/data/spring_gv"
cp -v robot_motion*.pkl smplx*.npz smplx_tracks.json original.mp4 "$WORK/output/" 2>/dev/null || true
echo "############ PC3090 GV DONE ############"