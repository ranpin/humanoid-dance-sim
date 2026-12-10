# scripts · 脚本一览

物理仿真版的数据转换 / 评测 / 渲染 / 合成脚本。调用示例见 [../docs/03-复现指南.md](../docs/03-复现指南.md)。

| 脚本 | 用途 | 输入 → 输出 |
|---|---|---|
| `convert_motion.py` | GMR 重定向产物 → SuperMimic joblib 格式（纯字段映射，含形状/有限性/四元数范数断言）| `robot_motion_track_N.pkl` → `motions/spring/*.pkl` |
| `select_excerpt.py` | 从评测 rollout 滑窗选最佳 demo 选段（存活门 + 跟踪误差 × 舞蹈强度）| 9 条 `rollout.npz` → `excerpts_all9.json` / 共窗选段 |
| `render_formation.py` | 9 条物理 rollout 合成单场景齐舞渲染（固定机位 / 提亮 / 最小间距 / 分割取景自检）| `bs_full_all9.npz` → 齐舞 mp4 |
| `make_label.py` | 渲染中文标签条 PNG（Mac ffmpeg 无 drawtext，用 PIL 代替）| 文字 + 尺寸 → 标签条 PNG |
| `composite_demo_videos.sh` | ffmpeg 合成 hero / formation 两个 demo 视频（面板 + 标签条 vstack）| `eval/assets/*` → `docs/assets/demo_*.mp4` |

> 渲染/合成依赖 SuperMimic-MuJoCo 的 venv（含 mujoco / imageio_ffmpeg）；`render_formation.py` 的机器人 XML 指向 supermimic-boneseed-recon 的 `boneseed_assets/robot/g1.xml`。