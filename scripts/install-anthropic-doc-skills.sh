#!/usr/bin/env bash
# Anthropic 官方文件類 skills (docx / xlsx / pptx / pdf) 的授權不允許再散布,
# 因此不打包進本 repo,改由此腳本在安裝時從官方 repo 現抓。
set -euo pipefail

SKILLS=(docx xlsx pptx pdf)
DEST="${HOME}/.claude/skills"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Cloning anthropics/skills (shallow)..."
git clone --depth 1 https://github.com/anthropics/skills.git "$TMP/skills"

mkdir -p "$DEST"
for s in "${SKILLS[@]}"; do
  rm -rf "${DEST:?}/${s}"
  cp -r "$TMP/skills/skills/$s" "$DEST/"
  echo "Installed: $s"
done

echo "Done. Skills installed to $DEST (新開的 Claude Code session 才會載入)"
