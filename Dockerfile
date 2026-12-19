# PMBS (IROS 2022): Parallel MCTS with Batched rigid-body Simulations (Isaac Gym Preview 4)
# vs. serial MCTS, object retrieval from clutter, headless benchmark.
#
# Isaac Gym Preview 4 is not redistributable. Download it yourself from the official
# NVIDIA archive (https://developer.nvidia.com/isaac-gym/download, accept the licence),
# put IsaacGym_Preview_4_Package.tar.gz in a directory <isaacgym_dir>, and pass that
# directory as the named build context "isaacgym":
#
#   docker build --build-context isaacgym=<isaacgym_dir> -t osrr/arc-l__pmbs:demo .
#   docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all osrr/arc-l__pmbs:demo
#
# Demo (docker/run_demo.sh): runs serial MCTS (mcts_main.py, 2 envs) and PMBS
# (mcts_main_parallel_new.py, DEMO_ENVS envs, default 500) on DEMO_CASES test cases of
# test-cases/hard (default "01", "all" = 01..20), DEMO_TRIALS trials each (default 1), with a
# planning budget of DEMO_TIME seconds per action (default 30, as in mcts_run.sh), evaluates both
# with evaluate.py (through docker/evaluate_ndmin.py) and prints "[demo] RESULT: PASS|FAIL".
# DEMO_METHODS=serial,parallel selects the methods. Full benchmark (about 2 h on an RTX 3080 Laptop):
#   docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all -e DEMO_CASES=all osrr/arc-l__pmbs:demo
# Logs go to $DEMO_OUT (default: a fresh tempfile directory); mount a volume there to keep them.
# The trained DQN push/grasp network and grasp classifier are bundled in the repo (git LFS).
FROM nvidia/cuda:11.7.1-cudnn8-runtime-ubuntu20.04

ENV DEBIAN_FRONTEND=noninteractive \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics \
    PIP_NO_CACHE_DIR=1
RUN apt-get update && apt-get install -y --no-install-recommends \
        python3.8 python3.8-dev libpython3.8 python3-pip python3-tk ca-certificates g++ libgomp1 \
        libgl1 libglib2.0-0 libvulkan1 libxcursor1 libxrandr2 libxinerama1 libxi6 graphviz \
    && rm -rf /var/lib/apt/lists/* \
    && ln -sf /usr/bin/python3.8 /usr/bin/python

RUN python -m pip install --upgrade "pip<24" "setuptools<70" wheel \
    && python -m pip install torch==1.13.1+cu117 torchvision==0.14.1+cu117 --extra-index-url https://download.pytorch.org/whl/cu117 \
    && python -m pip install "numpy==1.23.5" opencv-python-headless==4.5.4.60 graphviz==0.19.1 termcolor colorama \
        "pandas<2" pybullet==3.2.4 pynvml scipy "matplotlib<3.8"

# Isaac Gym Preview 4 (from the named build context, see header)
COPY --from=isaacgym IsaacGym_Preview_4_Package.tar.gz /opt/
RUN tar xzf /opt/IsaacGym_Preview_4_Package.tar.gz -C /opt \
    && rm /opt/IsaacGym_Preview_4_Package.tar.gz \
    && python -m pip install --no-deps -e /opt/isaacgym/python \
    && python -m pip install "numpy==1.23.5" imageio ninja

# Vulkan ICD for the NVIDIA driver (the container toolkit mounts the libraries, not the ICD file);
# Isaac Gym camera sensors segfault without it. The EGL entry point works headless (no X server)
RUN mkdir -p /usr/share/vulkan/icd.d \
    && echo '{"file_format_version": "1.0.0", "ICD": {"library_path": "libEGL_nvidia.so.0", "api_version": "1.3"}}' \
        > /usr/share/vulkan/icd.d/nvidia_icd.json

# vision/resnet.py imports torchvision.models.utils (removed in torchvision 0.12+): add a shim
RUN echo "from torch.hub import load_state_dict_from_url  # noqa: F401" \
        > /usr/local/lib/python3.8/dist-packages/torchvision/models/utils.py

# Debian setuptools writes egg-links to a directory that is not on sys.path
ENV PYTHONPATH=/opt/isaacgym/python
COPY . /workspace/pmbs
WORKDIR /workspace/pmbs
RUN useradd -m -u 1000 demo && chown -R demo:demo /workspace/pmbs

USER demo
# pre-compile the gymtorch extension into the demo user's torch_extensions cache
RUN python -c "import isaacgym; from isaacgym import gymtorch"
CMD ["bash", "docker/run_demo.sh"]
