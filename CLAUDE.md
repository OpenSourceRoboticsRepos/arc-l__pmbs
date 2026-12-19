# CLAUDE.md

## What this is

PMBS (IROS 2022, Huang, Boularias, Yu): Parallel Monte Carlo tree search with Batched rigid-body
Simulations. A UR5e with a Robotiq 2F-85 must retrieve a blue target object from dense clutter by
pushing and grasping. A serial MCTS (`mcts_main.py`, one planning environment) and the parallel
PMBS (`mcts_main_parallel_new.py`, hundreds of Isaac Gym environments planning in a batch) are
benchmarked on 20 "hard" test cases (`test-cases/hard/test01..20.txt`).

## Build / run

- Needs NVIDIA Isaac Gym Preview 4 (Preview 3 also works), Python 3.8, torch, opencv, graphviz,
  pybullet (only for IK utilities), pynvml, pandas, termcolor, colorama.
- Benchmarks: `bash mcts_run.sh` (serial MCTS-30, 2 envs: env 0 is the "real" scene, env 1 plans)
  and `bash mcts_parallel_run.sh` (PMBS-30, 500 envs). Each call runs `--max_test_trials`
  (default 5) trials of one case and writes `logs_mcts/mcts-<date>-.../transitions/*.log.txt`.
- `python evaluate.py --log <folder of runs>` prints completion, grasp success, average number of
  actions and average planning time per case.
- Trained networks are bundled (git LFS): `snapshot-post-020000.reinforcement.pth` (DQN grasp/push
  net from arc-l/more) and `grasp_model-89.pth` (EfficientNet-b0 grasp classifier).
- Training (not needed for the benchmark): `collect_grasp_data.py` + `train_grasp.py` (grasp
  classifier), `train_maskrcnn.py` (segmentation, real robot only).

## Architecture

- `environment.py`: Isaac Gym scene (UR5e, gripper, objects from a test-case file), batched
  push/grasp primitives, camera rendering, save/restore of object states per environment.
- `mcts/` (serial) and `mcts_parallel_new/` (parallel) : nodes, push state, search
  (`best_action` / `best_action_parallel` with the virtual-visit UCT of Eq. 2).
- `mcts_utils.py` (`MCTSHelper`): action sampling, grasp Q from the DQN, grasp classifier.
- `action_utils.py`: pre-recorded push actions per object type; `constants.py`: thresholds,
  workspace, MCTS hyperparameters (discount 0.8, UCT 0.3, ...).

## Docker

`Dockerfile` (nvidia/cuda 11.7.1 runtime, Ubuntu 20.04, Python 3.8, torch 1.13.1+cu117). Isaac Gym is
not redistributable: download `IsaacGym_Preview_4_Package.tar.gz` from
https://developer.nvidia.com/isaac-gym/download into `<isaacgym_dir>` and build with
`docker build --build-context isaacgym=<isaacgym_dir> -t osrr/arc-l__pmbs:demo .`.
`docker/run_demo.sh` (default command) runs serial MCTS and PMBS on `DEMO_CASES` (default `01`,
`all` for 01..20), `DEMO_TRIALS` trials each, with `DEMO_TIME` s per action and `DEMO_ENVS` PMBS
environments, runs `evaluate.py` on both and prints `[demo] RESULT: PASS|FAIL`. Run with
`--gpus all -e NVIDIA_DRIVER_CAPABILITIES=all` (camera rendering uses Vulkan).
