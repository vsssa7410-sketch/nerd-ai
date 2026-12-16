#!/usr/bin/env bash
set -euo pipefail

# Qwen3-0.6B (Apache-2.0) — компактный многоязычный мозг NERD AI.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/NERDAI/Resources/Qwen3-0.6B-Q4_K_M.gguf"
URL="https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf?download=true"

if [ -f "$DEST" ] && [ "$(wc -c < "$DEST" | tr -d ' ')" -gt 300000000 ]; then
  echo "Model already present: $DEST"
  exit 0
fi

mkdir -p "$(dirname "$DEST")"
echo "Downloading Qwen3-0.6B-Q4_K_M.gguf (~397 MB)..."
curl -L --fail --retry 3 --retry-delay 5 -o "$DEST.part" "$URL"
mv "$DEST.part" "$DEST"
echo "Saved to $DEST"
