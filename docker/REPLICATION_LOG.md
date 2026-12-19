---
venue: IROS
year: 2022
repo: arc-l__pmbs
url: https://github.com/arc-l/pmbs
commit: bce0871
paper: Parallel Monte Carlo Tree Search with Batched Rigid-body Simulations for Speeding up Long-Horizon Episodic Robot Planning
languages: Python
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/run_demo.sh, docker/evaluate_ndmin.py
base_image: nvidia/cuda:11.7.1-cudnn8-runtime-ubuntu20.04
gpu_required: "yes"
data: "bundled (20 test cases, trained DQN and grasp classifier via git LFS); downloaded Isaac Gym Preview 4 (official NVIDIA archive, click-through licence, no login), 201 MB"
demo: serial MCTS vs. PMBS (batched Isaac Gym simulations) on the paper's 20 hard object-retrieval-from-clutter cases, scored with the repo's evaluate.py
run_command: "docker build --build-context isaacgym=<isaacgym_dir> -t osrr/arc-l__pmbs:demo . && docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all -e DEMO_CASES=all osrr/arc-l__pmbs:demo"
result: success
result_detail: "20 hard cases x 1 trial, RTX 3080 Laptop: PMBS-30 (500 envs) 4.10 actions, 24.6 s planning, 100% completion vs MCTS-30 6.55 actions, 156.7 s, 90% (paper Fig. 9: 4.05/32 s vs 7.63/195 s), 6.4x speedup (paper 6.1x at 30 s); PMBS-15 4.30 actions, 23.5 s (paper 4.24/28 s); the headline 30x (PMBS-15 vs MCTS-480) not run"
fixes: Isaac Gym via a named build context (not redistributable); Vulkan ICD json pointing at libEGL_nvidia.so.0 added (camera sensors segfaulted without an ICD; libGLX_nvidia fails headless); torchvision.models.utils shim (removed in torchvision 0.12+); evaluate.py run through a wrapper forcing np.loadtxt ndmin (crashes with one trial per case); --no-deps install of isaacgym, PYTHONPATH, gymtorch pre-compiled for the non-root user
image_size: 8.9 GB
build_minutes: 15
work_minutes: 85
date: "2026-12-19"
---

## Summary

PMBS builds and runs headless in Docker with Isaac Gym Preview 4, using the trained networks bundled in
the repository. No training was needed. I ran the paper's benchmark (`mcts_run.sh` / `mcts_parallel_run.sh`
settings: 30 s planning budget per action, 2 envs for serial MCTS, 500 envs for PMBS) on all 20 hard test
cases, with 1 trial per case instead of 5, plus PMBS with a 15 s budget. The results match the paper's
Fig. 9 closely:

- PMBS solves all 20 cases with fewer actions.
- Serial MCTS hits the 16-action cap on 2 cases.
- PMBS needs about 6.4x less planning time at the same budget (6.1x in the paper).

The headline "over 30x" figure compares PMBS-15 with MCTS-480 (855 s per case). That would take about
4.75 GPU-hours for serial MCTS alone, so it was not rerun. The PMBS-15 side of that comparison was
reproduced (23.5 s vs the paper's 28 s).

## Repository

- `mcts_main.py` + `mcts/`: serial MCTS. Env 0 is the "real" scene; env 1 is the planning simulator.
- `mcts_main_parallel_new.py` + `mcts_parallel_new/`: PMBS with batched selection, expansion and simulation
  over N-1 Isaac Gym environments.
- `environment.py`: UR5e + Robotiq 2F-85 scene, push and grasp primitives, top-down camera.
- `mcts_utils.py`: action sampling, grasp Q from the DQN (`snapshot-post-020000.reinforcement.pth`, from
  arc-l/more) and the EfficientNet-b0 grasp classifier (`grasp_model-89.pth`). Both are tracked with git LFS.
- `evaluate.py`: completion, grasp success, average number of actions, average planning time.
- Training scripts (`train_grasp.py`, `train_maskrcnn.py`) are not needed for the benchmark. The Mask R-CNN
  is only used on the real robot.

## Steps

1. **Isaac Gym.** `https://developer.nvidia.com/isaac-gym-preview-4` still redirects, without any login, to
   the official tarball (201,141,673 bytes, sha256 `c51d77ac…fdb8f`, the same file as in the IROS 2024
   aCodeDog replication). The Dockerfile takes it from a named build context and does not redistribute it.
2. **Dockerfile.** I used the same stack as the earlier Isaac Gym replication on this machine: CUDA 11.7.1
   runtime on Ubuntu 20.04, Python 3.8, torch 1.13.1+cu117 and torchvision 0.14.1, numpy 1.23.5, plus the
   README's extras (opencv 4.5.4.60 headless, graphviz 0.19.1, pybullet 3.2.4, pynvml, pandas<2) and
   `python3-tk` (`mcts_parallel_new` does `from tkinter import N`). The first build took about 12 minutes.
3. **`ModuleNotFoundError: No module named 'torchvision.models.utils'`** (`vision/resnet.py`). That module
   was removed in torchvision 0.12+. Fix: a one-line shim in the image re-exporting
   `torch.hub.load_state_dict_from_url`.
4. **Segfault (exit 139) right after `GPU Pipeline: enabled`.** A minimal `gym.create_sim(0, 0, ...)` also
   segfaults, so the cause is the graphics device. The container had no Vulkan ICD file: the NVIDIA
   container toolkit mounts the driver libraries but not `nvidia_icd.json`. An ICD pointing at
   `libGLX_nvidia.so.0` gives `ERROR_INCOMPATIBLE_DRIVER` in `vulkaninfo` (no X server). Pointing it at
   `libEGL_nvidia.so.0` works headless. Fix: write that ICD json in the image. The earlier aCodeDog
   replication did not hit this because it renders no cameras.
5. **`evaluate.py` crash with one trial per case.** `TypeError: len() of unsized object`: `np.loadtxt`
   returns a 0-d array for a planning-time log with one line, and executed-action logs with one row would be
   1-D. Fix: `docker/evaluate_ndmin.py` runs the unchanged `evaluate.py` with `runpy`, after making
   `np.loadtxt` default to `ndmin=1` (`ndmin=2` for executed-action logs).
6. **Smoke test.** Case 01 with a 5 s budget: both methods solve it in 4 actions, and the pipeline runs end
   to end in about 1 minute. PMBS with 500 envs peaks at about 4.5 GB VRAM, so no reduction of the
   environment count was needed. RAM use was small.
7. **Benchmark.** All 20 hard cases, 1 trial each (the scripts default to 5), run as three containers in
   sequence: PMBS-30 (21 min), MCTS-30 (61 min) and PMBS-15 (21 min). That is 1.7 GPU-hours in total.
   Every case exited 0 and every stage printed `[demo] RESULT: PASS`.

## Result

evaluate.py summaries (planning time = total planning time per case; actions include the final grasp):

| method | completion | grasp success | avg. actions | avg. planning time | paper (Fig. 9) |
|---|---|---|---|---|---|
| PMBS-30 (500 envs) | 1.00 | 1.00 | 4.10 | 24.6 s | 4.05 actions, 32 s |
| MCTS-30 (serial) | 0.90 | nan (1.00 over 18 cases) | 6.55 | 156.7 s | 7.63 actions, 195 s |
| PMBS-15 (500 envs) | 1.00 | 1.00 | 4.30 | 23.5 s | 4.24 actions, 28 s |

Per-case number of actions:
- PMBS-30: `[3,7,4,6,4,5,3,4,3,3,4,5,7,3,3,3,3,4,3,5]`
- MCTS-30: `[5,16,4,16,3,9,5,11,3,7,3,8,9,9,3,3,3,4,4,6]`
- PMBS-15: `[3,6,4,9,4,5,3,3,3,3,4,5,7,5,3,3,3,6,3,4]`

Serial MCTS used 533 s and 543 s of planning on cases 02 and 04, where it hit the 16-action cap.

```
[demo] cases: 01 02 ... 20  | time budget: 30s | trials/case: 1 | PMBS envs: 500 | methods: parallel
[demo] parallel: case 01 exit 0 (90 log lines)
...
completion 1.0
grasp success: 1.0
ave num of action: 4.1
ave time: 24.601...
[demo] RESULT: PASS
```

- **Speedup at equal budget:** 156.7 / 24.6 = 6.4x, against 195 / 32 = 6.1x in the paper. PMBS also used
  37% fewer actions (paper: 47% at 30 s).
- **Grasp success `nan` for MCTS-30.** On cases 02 and 04, serial MCTS executed 16 pushes and never
  attempted a grasp. `evaluate.py` computes 0/0 = nan for those cases and then averages including the nan.
  Over the 18 cases with a grasp, every grasp succeeded (18/18).
- **30x claim.** The paper's 30x compares PMBS-15 (28 s, 4.24 actions) with MCTS-480 (855 s, 4.67 actions).
  The PMBS-15 side was reproduced: 23.5 s, 4.30 actions. MCTS-480 was not run: about 14 min per case, so
  about 4.75 h for 20 cases. The 30x figure itself is therefore not checked, but the trend it relies on is
  reproduced: PMBS planning time barely changes between the 15 s and 30 s budgets, while serial MCTS is far
  slower and worse at 30 s.

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/arc-l__pmbs.git
cd arc-l__pmbs
git lfs pull   # the two .pth networks
# download IsaacGym_Preview_4_Package.tar.gz from https://developer.nvidia.com/isaac-gym/download
# (accept the licence) into <isaacgym_dir>
docker build --build-context isaacgym=<isaacgym_dir> -t osrr/arc-l__pmbs:demo .
# quick demo: case 01, both methods (about 5 min)
docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all osrr/arc-l__pmbs:demo
# full benchmark, one method per run, logs kept in <out>
docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all -e DEMO_CASES=all -e DEMO_METHODS=parallel \
    -e DEMO_TIME=30 -e DEMO_OUT=/out -v <out>:/out osrr/arc-l__pmbs:demo
```

The options are `DEMO_TRIALS` (paper: 5), `DEMO_ENVS` (repo script: 500; paper: 1000) and
`DEMO_METHODS=serial,parallel`.

## Limitations / notes

- 1 trial per case instead of the paper's 5. Serial MCTS has high variance (the README says so), so its
  numbers are a single sample per case.
- 500 PMBS environments, as in `mcts_parallel_run.sh`; the paper's Table I uses 1000. VRAM was not the
  limit: about 4.5 GB of 16 GB.
- Hardware: RTX 3080 Laptop GPU and a 16-thread laptop CPU, compared with the paper's RTX 2080 Ti / A4000.
  Absolute planning times are lower than the paper's for both methods.
- MCTS-480 (the 30x data point) and the 60 s budget of Table I were not run, to stay within the GPU-time box.
- GPU required: Isaac Gym's GPU PhysX pipeline and camera sensors through Vulkan. Run with
  `--gpus all -e NVIDIA_DRIVER_CAPABILITIES=all`. No CPU-only path was tried.
- Upstream issues worth reporting:
  - `evaluate.py` fails with a single trial per case and reports nan grasp success when a case ends
    without a grasp.
  - `vision/resnet.py` needs torchvision < 0.12.
- The real-robot experiments (Mask R-CNN segmentation, UR5e) are out of scope.
