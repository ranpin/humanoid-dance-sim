# 春晚全长 GV 朝向实验（2026-12-10）

## 目的
用 3090（24GB）跑 SAM3 multiplex + GVHMR 稳定世界朝向，出「不冻根、不锁 yaw、保留真实转身」的春晚全长物理仿真，与真人原片对比。

## 结论（先说要点）
1. **GV 朝向对干净固定机位源是负优化**。同视频同重定向同评测口径：默认朝向（本仓基线）return **0.639–0.760**；GV 覆盖后 return 跌到 **0.25–0.49**。GV 是为治**移动机位**（猛男版）的单目 yaw 漂移设计的；春晚固定机位默认朝向本就准，强行覆盖反而喂给策略更差的参考。
2. **不冻根放大单目位移漂移**：纯不冻根队形散开（相对质心 r_max 8.75m → 相机拉远 10m → 机器人细小散乱）；默认朝向干净参考天然紧凑（r_max 2.63m）。
3. **SAM3 multiplex 架构墙**：逐帧重检测约 370MB/帧 + 前后两遍传播，24GB 约 125 帧 OOM，分块会话也救不回（需 A100/H100）。春晚固定机位再入收益小，用 SAM2 分块 + GV 跑通全长 9 轨零摔倒。
4. **转身方向乱是单目世界 yaw 的固有歧义**（转身时前后翻转/漂移），默认朝向与 GV 都未根治——方法上限。

## 两个正交维度（参考源 × 执行方式）
- **参考源**：mocap（精确）/ 固定机位单目（较干净）/ 移动机位单目（漂移大）。
- **执行方式**：运动学回放（提线木偶，忠实但不可落地）/ 物理仿真（RL 策略自己平衡跟踪，真实但会变形）。
- 原春晚复刻（spring-festival-dance-robot）好看 = 固定机位 + 运动学 viser 回放（无物理层）。本仓物理版基线好看 = 固定机位干净参考 + 策略跟踪好（0.64–0.76）。本次 GV 实验差 = 误用 GV + 不冻根漂移 + 渲染光照暗，三者叠加。

## 交付件（spring_gv/videos/，本地 gitignored）
- `spring_default_good_sbs.mp4` — **好看版**：默认朝向基线 rollout + 提亮渲染，左全长真人/右 9 台 G1，39.3s，零摔倒。
- `spring_gv_stab_sbs.mp4` — GV + 不冻根 + detrend 锚网格稳定化队形版（保 GV 转身）。
- `spring_gv_full_render_sbs.mp4` — GV + 纯不冻根真实漂移版（诚实边界对照）。
- `spring_full_nofreeze_fixedcam.mp4` — 早期 yawlock+rootfree 臂。

## 复现
- 脚本在 `spring_gv/scripts/`（3090 部署 `pc3090_*.sh`、Mac 后处理 `postproc_gv.sh`）。
- 稳定化/合成工具 `stabilize_formation.py`、`assemble_gv.py` 在 supermimic-boneseed-recon（操作其 ckpt/）。
- 好看版直接复用基线 rollout `ckpt/bs_full_track*.npz`（默认朝向）→ `assemble_full.py` → `render_formation.py --fixed-cam --bright`。
- 渲染改进：俯角 -12→-20°（少黑天空）、环境光 0.2→0.55 + 头灯 ambient 0.8 + 地板压暗（修背对相机时的黑背）。

## 3090 环境坑（一次性，详见记忆）
CUDA 扩展须 `--no-build-isolation` + 系统 nvcc12.1；cu13 孤儿残留覆盖 cudnn 致驱动 535 NOT_INITIALIZED；**smplx git-HEAD 冒充 0.1.28 release**（num_betas=16 + 不可变 TensorOutput）连环错，装回 PyPI 正式版一次性解决；管线 resume 须 stage-gated（原 final-cache 早退会跳过剩余阶段）；scp .py 后须删 stale pyc。