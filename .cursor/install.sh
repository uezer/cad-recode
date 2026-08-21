#!/usr/bin/env bash
# Idempotent Cloud Agent setup for CAD-Recode (CPU-only).
#
# The repository's Dockerfile targets a CUDA machine (flash-attn, an Open3D
# source build). Cloud Agent VMs are CPU-only, so this script installs a
# CPU-compatible stack that runs demo.ipynb end to end. flash-attn is omitted
# because the demo only enables flash_attention_2 when a CUDA device is present.
set -euo pipefail

VENV="${CADRECODE_VENV:-$HOME/cadrecode-venv}"
NPROC="$(nproc)"

echo "==> Installing system packages"
export DEBIAN_FRONTEND=noninteractive
sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
  build-essential \
  git \
  wget \
  python3.12-dev \
  python3.12-venv \
  ninja-build \
  xvfb \
  x11-utils \
  libgl1 \
  libgl1-mesa-dri \
  libglu1-mesa \
  libegl1 \
  libosmesa6 \
  libgomp1 \
  libx11-6 \
  libxrender1 \
  libxext6

echo "==> Creating virtualenv at $VENV"
if [ ! -x "$VENV/bin/python" ]; then
  python3 -m venv "$VENV"
fi
# shellcheck disable=SC1091
source "$VENV/bin/activate"
python -m pip install --upgrade pip wheel setuptools

echo "==> Installing PyTorch (CPU)"
pip install torch==2.5.1 --index-url https://download.pytorch.org/whl/cpu

echo "==> Installing Python dependencies"
pip install \
  numpy==2.2.0 \
  transformers==4.47.1 \
  tokenizers==0.21.0 \
  huggingface-hub==0.27.0 \
  safetensors==0.4.5 \
  regex==2024.11.6 \
  einops==0.8.0 \
  accelerate \
  scipy==1.14.1 \
  scikit-image==0.25.0 \
  matplotlib==3.10.0 \
  trimesh==4.5.3 \
  cadquery-ocp==7.7.2 \
  casadi==3.6.7 \
  ezdxf==1.3.5 \
  manifold3d==3.0.0 \
  multimethod==1.12 \
  nlopt==2.9.0 \
  path==17.0.0 \
  typish==1.9.3 \
  open3d==0.19.0 \
  ipykernel==6.29.5 \
  ipywidgets==8.1.5 \
  jupyter_client==8.6.3 \
  nbconvert \
  nbclient \
  fvcore \
  iopath \
  ninja

echo "==> Installing CadQuery (pinned commit, no deps)"
pip install --no-deps \
  "git+https://github.com/CadQuery/cadquery.git@e99a15df3cf6a88b69101c405326305b5db8ed94"

echo "==> Installing PyTorch3D (CPU build)"
# Force GNU toolchain: the venv's default `c++` is clang, which cannot find the
# libstdc++ headers pulled in by torch's C++ extension build.
if ! python -c "import pytorch3d" >/dev/null 2>&1; then
  CC=gcc CXX=g++ FORCE_CUDA=0 MAX_JOBS="$NPROC" \
    pip install --no-build-isolation --no-deps \
    "git+https://github.com/facebookresearch/pytorch3d.git@06a76ef8ddd00b6c889768dfc990ae8cb07c6f2f"
else
  echo "    pytorch3d already installed, skipping build"
fi

echo "==> Registering Jupyter kernel"
python -m ipykernel install --user --name python3 --display-name python3

echo "==> Configuring headless rendering env in venv activate"
# Open3D's legacy Visualizer needs an X display plus Mesa software rendering to
# capture offscreen images on a CPU VM. Export the required variables whenever
# the venv is activated (guarded so it is only appended once).
if ! grep -q "CADRECODE_HEADLESS" "$VENV/bin/activate"; then
  cat >> "$VENV/bin/activate" <<'EOF'

# CADRECODE_HEADLESS: headless OpenGL rendering for demo.ipynb
export DISPLAY="${DISPLAY:-:99}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/xdg-runtime}"
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=llvmpipe
mkdir -p "$XDG_RUNTIME_DIR" 2>/dev/null || true
EOF
fi

echo "==> Pre-fetching model weights (best effort)"
# Warm the Hugging Face cache so the first demo run is fast. Tolerate failures
# (e.g. transient network issues) without breaking setup.
python - <<'PY' || echo "    model pre-fetch skipped (non-fatal)"
from huggingface_hub import snapshot_download
snapshot_download("Qwen/Qwen2-1.5B", allow_patterns=["*.json", "*.txt", "tokenizer*"])
snapshot_download("filapro/cad-recode-v1.5")
print("    model cache warmed")
PY

echo "==> Install complete"
