#!/bin/sh
# Prepares the local Klein art pipeline: model files, the GGUF loader node and its Python library.
# Safe to re-run: files that already match their checksum are skipped.
set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
MODELS="${COMFYUI_MODELS_DIR:-$HOME/.local/share/comfyui/models}"
ART_HOME="${PHYTO_ART_HOME:-$HOME/.local/share/phyto-art}"
BASE="$ART_HOME/krea-base"
NODE_REPO="https://github.com/molbal/ComfyUI-GGUF.git"
NODE_COMMIT="da5f435cd9a9e54ad27eed417ed72b1f2543ef41"
GGUF_VERSION="0.19.0"

grep -v '^#' "$HERE/comfyui-models.tsv" | while IFS="$(printf '\t')" read -r name folder url sha bytes licence; do
    [ -n "$name" ] || continue
    target="$MODELS/$folder/$name"
    mkdir -p "$MODELS/$folder"
    if [ -f "$target" ] && [ "$(stat -c %s "$target")" = "$bytes" ] && echo "$sha  $target" | sha256sum -c --quiet - 2>/dev/null; then
        echo "$name: already present"
        continue
    fi
    echo "$name: downloading ($licence)"
    curl -fL --no-progress-meter --retry 3 --continue-at - -o "$target.part" "$url"
    echo "$sha  $target.part" | sha256sum -c --quiet -
    mv "$target.part" "$target"
done

mkdir -p "$BASE/custom_nodes" "$BASE/models" "$BASE/input" "$BASE/output"
if [ ! -d "$BASE/custom_nodes/ComfyUI-GGUF" ]; then
    git clone --quiet "$NODE_REPO" "$BASE/custom_nodes/ComfyUI-GGUF"
    git -C "$BASE/custom_nodes/ComfyUI-GGUF" checkout --quiet "$NODE_COMMIT"
fi

for folder in diffusion_models vae text_encoders; do
    mkdir -p "$BASE/models/$folder"
    for file in "$MODELS/$folder"/*; do
        [ -e "$file" ] && ln -sfn "$file" "$BASE/models/$folder/$(basename "$file")"
    done
done

if [ ! -d "$ART_HOME/pylibs/gguf" ]; then
    python3 -m pip install --quiet --target "$ART_HOME/pylibs" "gguf==$GGUF_VERSION"
fi
echo "Klein pipeline ready in $ART_HOME"
