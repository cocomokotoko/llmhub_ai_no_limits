#!/usr/bin/env bash
set -euo pipefail

MODEL_ID="${MODEL_ID:-Qwen/Qwen3.5-4B}"
MERGED_MODEL_DIR="${MERGED_MODEL_DIR:-}"
OUTPUT_DIR="${OUTPUT_DIR:-models}"
QUANT_TYPES="${QUANT_TYPES:-F16 Q8_0 Q4_K_M}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

python3 -m pip install --disable-pip-version-check -r requirements-export.txt

if [[ -n "$MERGED_MODEL_DIR" ]]; then
  MODEL_SOURCE="$MERGED_MODEL_DIR"
else
  MODEL_SOURCE="$OUTPUT_DIR/source-model"
  export MODEL_ID
  export MODEL_SOURCE
  python3 - <<'PY'
import os
from huggingface_hub import snapshot_download

model_id = os.environ["MODEL_ID"]
target = os.environ["MODEL_SOURCE"]
snapshot_download(
    repo_id=model_id,
    local_dir=target,
    local_dir_use_symlinks=False,
)
PY
fi

if [[ ! -d "$MODEL_SOURCE" ]]; then
  echo "Model source not found: $MODEL_SOURCE" >&2
  exit 1
fi

mkdir -p "$OUTPUT_DIR"

if [[ ! -d llama.cpp/.git ]]; then
  if [[ -e llama.cpp ]]; then
    echo "llama.cpp exists but is not a git checkout: llama.cpp" >&2
    exit 1
  fi
  git clone --depth 1 https://github.com/ggerganov/llama.cpp.git llama.cpp
fi

python3 llama.cpp/convert_hf_to_gguf.py "$MODEL_SOURCE" \
  --outfile "$OUTPUT_DIR/model-f16.gguf" \
  --outtype f16

if [[ ! -x llama.cpp/build/bin/llama-quantize ]]; then
  cmake -S llama.cpp -B llama.cpp/build -DGGML_NATIVE=OFF
  cmake --build llama.cpp/build --config Release -j"$(getconf _NPROCESSORS_ONLN)"
fi

for quant in $QUANT_TYPES; do
  if [[ "$quant" == "F16" ]]; then
    continue
  fi
  llama.cpp/build/bin/llama-quantize \
    "$OUTPUT_DIR/model-f16.gguf" \
    "$OUTPUT_DIR/model-${quant,,}.gguf" \
    "$quant"
done

echo "GGUF exports:"
ls -lh "$OUTPUT_DIR"/*.gguf
