# llmhub_ai_no_limits
An experimental project for building and exporting a 5B-class local language model to GGUF.

This repository does not contain model weights. It can download a source model from
Hugging Face and export it to FP16 and quantized GGUF files. The export script also
supports an optional LoRA fine-tuning adapter.

> This repository currently builds and fine-tunes models; it does not include an
> agent that can operate your computer. A model is not guaranteed to be safe.
> If computer-operation tools are added, the agent must ask for your confirmation
> before each action, explain what it will do, and wait for approval. Approval for
> one action must not authorize later actions. Keep tools scoped to a dedicated
> workspace; do not grant unrestricted access to personal, financial, or
> authentication data.

## Requirements

- Linux, macOS, or Windows 10/11
- Python 3.10-3.12
- `git`
- CMake and a C/C++ build toolchain (Visual Studio Build Tools with the C++ workload on Windows)
- Optional: NVIDIA GPU or Apple Silicon for faster fine-tuning

## Export a model

### Linux or macOS

```bash
./scripts/build-gguf.sh
```

### Windows PowerShell

Install Python, Git, CMake, and Visual Studio Build Tools with the C++ workload.
Then run from PowerShell in the repository:

```powershell
.\scripts\build-gguf.ps1
```

Set optional environment variables before running, for example:

```powershell
$env:MODEL_ID = "Qwen/Qwen3-4B"
$env:QUANT_TYPES = "F16 Q8_0 Q4_K_M"
.\scripts\build-gguf.ps1
```

The default source is `Qwen/Qwen3-4B`, a 4B-class model. Pass a 5B-class source
explicitly if you have a preferred licensed model:

```bash
MODEL_ID="your-org/your-5b-model" \
QUANT_TYPES="F16 Q8_0 Q4_K_M" \
./scripts/build-gguf.sh
```

Exports are written to `models/`.

Supported source formats are Hugging Face-compatible safetensors/Pytorch checkpoints.
GGUF is an inference format, not a way to remove or bypass model safety behavior.

## Optional LoRA training

Provide an instruction dataset in JSONL format with `messages` arrays:

```json
{"messages":[{"role":"user","content":"..."},{"role":"assistant","content":"..."}]}
```

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-export.txt

python3 scripts/finetune_lora.py \
  --base-model Qwen/Qwen3-4B \
  --train-file data/train.jsonl \
  --output-dir models/qwen3-4b-lora

MERGED_MODEL_DIR=models/qwen3-4b-lora/merged \
./scripts/build-gguf.sh
```

On Windows PowerShell, use:

```powershell
py -3 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements-export.txt

python scripts\finetune_lora.py `
  --base-model Qwen/Qwen3-4B `
  --train-file data\train.jsonl `
  --output-dir models\qwen3-4b-lora

$env:MERGED_MODEL_DIR = "models/qwen3-4b-lora/merged"
.\scripts\build-gguf.ps1
```
