# humanoid-dance-sim

同一支春晚群舞视频（9 位舞者、39 秒），让 **9 台宇树 G1 机器人在物理仿真里「自己平衡着真跳」**：用别人练好的强化学习「策略」（运动控制大脑）在 MuJoCo 物理世界里零样本跟踪舞蹈动作，**9/9 全片完片零摔倒**。是 [humanoid-dance-replay](https://github.com/ranpin/humanoid-dance-replay)（运动学回放版）的物理版续作——同一份重定向产物，从「回放关节角」升级为「物理机器人真跳」。纯仿真 demo，无真机、无微调。

> 🎬 **在线 Demo**：<https://ranpin.github.io/humanoid-dance-sim/>
>
> 🔗 **运动学回放版**：[humanoid-dance-replay](https://github.com/ranpin/humanoid-dance-replay) —— 提线木偶式回放，好看但不可落地真机。

## 核心结果

| 评测 | 完片 | return（跟踪奖励）| 关节 MAE | 对齐 MPJPE |
|---|---|---|---|---|
| 全片 39.3s | 9/9 零摔倒 | 0.639–0.760 | 6.5–8.2° | 4.8–6.4cm |
| 高潮选段 8s | 9/9 | 0.553–0.764 | 5.8–8.4° | 4.6–7.3cm |

用**单目视频**重定向的动作（比 mocap 脏）零样本跟踪，正落在该策略 OOD 发布带附近——视频动作虽不如 mocap 干净，策略仍能稳定跟完不摔。指标含义与参照带见 [02-评测与结果](docs/02-评测与结果.md)。

## 文档导航

| 文档 | 内容 |
|---|---|
| [01-任务与方案](docs/01-任务与方案.md) | 任务、「策略/重定向/物理仿真」大白话、两个正交维度（参考源 × 执行方式）|
| [02-评测与结果](docs/02-评测与结果.md) | 指标怎么读、核心结果表、选段规则、sanity 参照 |
| [03-复现指南](docs/03-复现指南.md) | macOS 纯 CPU 全链：安装 → 转换 → 评测 → 选段 → 渲染合成 |
| [04-GV朝向实验](docs/04-GV朝向实验.md) | GV 稳定朝向延伸实验：对干净源负优化、好看版复现、3090 环境坑 |

## 目录结构

```
humanoid-dance-sim/
├── scripts/                      # 数据转换/评测/渲染/合成（用途一览见 scripts/README.md）
│   ├── convert_motion.py         # GMR pkl → SuperMimic joblib
│   ├── select_excerpt.py         # rollout 滑窗选段
│   ├── render_formation.py       # 9 机同场景齐舞渲染
│   └── make_label.py / composite_demo_videos.sh   # 标签条 + 合成
├── motions/spring/               # 9 名舞者重定向动作 + 共窗选段
├── eval/                         # 评测产物（evaluation.json / tracking_metrics.json）
├── spring_gv/                    # GV 朝向延伸实验
│   ├── scripts/                  # 部署/后处理脚本（canonical + 历史迭代，见其 README.md）
│   └── videos/                   # 对比视频（本地 gitignored）
└── docs/                         # 01-任务与方案 / 02-评测与结果 / 03-复现指南 / 04-GV朝向实验 + demo 页
```

## 进展与计划

- [x] 9/9 全片物理仿真零摔倒（return 0.64–0.76）
- [x] macOS 纯 CPU 评测复现 + 在线 demo 页
- [x] GV 朝向实验定论（对干净固定机位源负优化）
- [ ] 移动机位长视频漂移治理（猛男版）
- [ ] 转身朝向漂移治理：单目世界 yaw 在转身时逐人独立漂移/翻转致队伍朝向散乱（原理上限，8s 选段避开硬转身才整齐）
- [ ] 真机 G1 部署（需硬件）

## 致谢与来源

- SuperMimic：Liao, Abbeel, Sreenath（UC Berkeley），arXiv 2610.28480
- SuperMimic-MuJoCo 移植与 98k checkpoint：[panhainan2020/SuperMimic-MuJoCo](https://github.com/panhainan2020/SuperMimic-MuJoCo)
- GMR：[YanjieZe/GMR](https://github.com/YanjieZe/GMR)（ICRA 2026，arXiv 2510.02252）；PromptHMR 与 video2robot 管线：Datawhale every-embodied（经 humanoid-dance-replay vendored）
- 相关先行工作：[seerier/Humanoid-Motion](https://github.com/seerier/Humanoid-Motion)（视频 → GVHMR → GMR → SuperMimic/BeyondMimic 零样本跟踪）
- LAFAN1：Ubisoft La Forge（CC BY-NC-ND 4.0）；G1 重定向版取自 [lvhaidong/LAFAN1_Retargeting_Dataset](https://huggingface.co/datasets/lvhaidong/LAFAN1_Retargeting_Dataset)
- 输入视频：2025 春晚舞蹈片段（Datawhale 教程自带 dance_1.mp4）

## License

代码 MIT（LICENSE）；文档与页面 CC-BY-4.0。视频资产含 2025 春晚画面，版权归原版权方，仅作非商业技术演示。