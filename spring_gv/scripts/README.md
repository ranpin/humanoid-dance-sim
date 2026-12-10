# spring_gv/scripts · GV 朝向实验脚本一览

春晚全长 GV 朝向延伸实验（结论见 [../../docs/04-GV朝向实验.md](../../docs/04-GV朝向实验.md)）的部署与后处理脚本。

**canonical（实际用的两个）**：

| 脚本 | 用途 |
|---|---|
| `pc3090_runonly_sam2.sh` | 3090（24GB）全长提取：SAM2 分块追踪 + GV 朝向 + static-camera，extract → convert → 收集 |
| `postproc_gv.sh` | Mac 后处理：GMR pkl → spring_to_npz → BONES-SEED full_eval → assemble → render_formation → 左真人右仿真 hstack |

**历史调试迭代（已被 canonical 取代，留存备查）**：

| 脚本 | 说明 |
|---|---|
| `pc3090_setup_run.sh` | 3090 环境搭建初版（venv + SAM3 + cp312 编译）|
| `pc3090_fix_run.sh` | 修编译迭代（--no-build-isolation + Eigen 软链）|
| `pc3090_resume.sh` | 断点续跑迭代 |
| `pc3090_runonly.sh` | SAM3 仅运行迭代（后证实 SAM3 显存墙，改 SAM2）|
| `pc3070_spring_gv_run.sh` | 3070（8GB）尝试（已证实根本性 OOM 不可行）|

> 环境坑（cu13 残留 / smplx git-HEAD 冒充 release / stage-gated 续跑 / stale pyc）详见 docs/04 与记忆。稳定化/合成工具 `stabilize_formation.py`、`assemble_gv.py` 在 supermimic-boneseed-recon（操作其 ckpt/）。