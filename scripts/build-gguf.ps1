$ErrorActionPreference = "Stop"

$ModelId = if ($env:MODEL_ID) { $env:MODEL_ID } else { "Qwen/Qwen3.5-4B" }
$MergedModelDir = $env:MERGED_MODEL_DIR
$OutputDir = if ($env:OUTPUT_DIR) { $env:OUTPUT_DIR } else { "models" }
$QuantTypes = if ($env:QUANT_TYPES) { $env:QUANT_TYPES -split "\s+" } else { @("F16", "Q8_0", "Q4_K_M") }
$RootDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $RootDir

python -m pip install --disable-pip-version-check -r requirements-export.txt
if ($LASTEXITCODE -ne 0) {
    throw "Could not install Python requirements."
}

if ($MergedModelDir) {
    $ModelSource = $MergedModelDir
} else {
    $ModelSource = Join-Path $OutputDir "source-model"
    $env:MODEL_ID = $ModelId
    $env:MODEL_SOURCE = $ModelSource
    @'
import os
from huggingface_hub import snapshot_download

snapshot_download(
    repo_id=os.environ["MODEL_ID"],
    local_dir=os.environ["MODEL_SOURCE"],
)
'@ | python -
    if ($LASTEXITCODE -ne 0) {
        throw "Hugging Face model download failed."
    }
}

if (-not (Test-Path -LiteralPath $ModelSource -PathType Container)) {
    throw "Model source not found: $ModelSource"
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

if (-not (Test-Path -LiteralPath "llama.cpp/.git" -PathType Container)) {
    if (Test-Path -LiteralPath "llama.cpp") {
        throw "llama.cpp exists but is not a git checkout."
    }
    git clone --depth 1 https://github.com/ggerganov/llama.cpp.git llama.cpp
    if ($LASTEXITCODE -ne 0) {
        throw "Could not clone llama.cpp."
    }
}

python llama.cpp/convert_hf_to_gguf.py $ModelSource `
    --outfile (Join-Path $OutputDir "model-f16.gguf") `
    --outtype f16
if ($LASTEXITCODE -ne 0) {
    throw "Hugging Face to GGUF conversion failed."
}

$Quantizer = Get-ChildItem -Path "llama.cpp/build/bin" -Filter "llama-quantize.exe" -Recurse -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $Quantizer) {
    cmake -S llama.cpp -B llama.cpp/build -DGGML_NATIVE=OFF
    if ($LASTEXITCODE -ne 0) {
        throw "CMake configuration failed. Install CMake and Visual Studio C++ Build Tools."
    }
    cmake --build llama.cpp/build --config Release --parallel
    if ($LASTEXITCODE -ne 0) {
        throw "llama.cpp build failed."
    }
    $Quantizer = Get-ChildItem -Path "llama.cpp/build/bin" -Filter "llama-quantize.exe" -Recurse |
        Select-Object -First 1 -ExpandProperty FullName
}

foreach ($Quant in $QuantTypes) {
    if ($Quant -eq "F16") {
        continue
    }
    $QuantizedPath = Join-Path $OutputDir "model-$($Quant.ToLowerInvariant()).gguf"
    & $Quantizer (Join-Path $OutputDir "model-f16.gguf") $QuantizedPath $Quant
    if ($LASTEXITCODE -ne 0) {
        throw "GGUF quantization failed for $Quant."
    }
}

Write-Host "GGUF exports:"
Get-ChildItem -Path $OutputDir -Filter "*.gguf" | Format-Table Name, Length
