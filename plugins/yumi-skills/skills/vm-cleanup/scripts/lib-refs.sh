# 查「誰引用了這個 image／目錄」的共用函式。由 audit.sh、cleanup.sh source 進來。
#
# 搜尋範圍：
#   - 專案設定檔：$PROJECT_ROOTS（預設 /opt/projects）底下的 Dockerfile、compose、
#     Helm values、CI、.sh、.env、Makefile、.toml、.json
#   - 家目錄工具：~/.local/share（不含 pnpm store）、~/bin、~/.local/bin
#   - crontab
# 不算引用：.md 文件（只是提到）、node_modules / vendor / .git 等依賴與建置產物。

PROJECT_ROOTS="${PROJECT_ROOTS:-/opt/projects}"
_REF_FILES=""

# 建一次候選檔案清單，之後每次查詢都重用
_ref_build_list() {
  [ -n "$_REF_FILES" ] && return
  _REF_FILES=$(mktemp)
  trap 'rm -f "$_REF_FILES"' EXIT
  # shellcheck disable=SC2086
  find $PROJECT_ROOTS \
    \( -name node_modules -o -name vendor -o -name .git -o -name .pnpm-store -o -name storage \
       -o -name public -o -name dist -o -name .nuxt -o -name .output -o -name .cache \) -prune -o \
    -type f \( -name 'Dockerfile*' -o -name '*.yml' -o -name '*.yaml' -o -name '*.sh' \
       -o -name '.env*' -o -name '*.env' -o -name 'Makefile' -o -name '*.toml' -o -name '*.json' \) \
    -size -2M -print 2>/dev/null >> "$_REF_FILES"
  find "$HOME/.local/share" -mindepth 1 -maxdepth 1 ! -name pnpm -print0 2>/dev/null \
    | xargs -0 -I{} find {} -type f -size -2M \( -name node_modules -prune -o -print \) 2>/dev/null >> "$_REF_FILES"
  find "$HOME/bin" "$HOME/.local/bin" -maxdepth 2 -type f -size -2M 2>/dev/null >> "$_REF_FILES"
}

# ref_locations <字串>... → 每行一個 "檔案:行號: 內容"；沒有引用則無輸出
# 傳多個字串時，任一個出現都算（例如完整名稱與去掉 registry 的名稱）
ref_locations() {
  _ref_build_list
  local args=() s
  for s in "$@"; do args+=(-e "$s"); done
  tr '\n' '\0' < "$_REF_FILES" | xargs -0 -r grep -InFH "${args[@]}" 2>/dev/null \
    | grep -v '^.*/yumi-skills/plugins/yumi-skills/skills/vm-cleanup/' \
    | cut -c1-180
  crontab -l 2>/dev/null | grep -nF "${args[@]}" | sed 's/^/crontab:/'
  return 0
}

# image_ref_strings <repo:tag> → 輸出要搜尋的字串
#   harbor.synology.com/mis_utils/php-fpm:8.4.12-k8s → 完整名稱 + mis_utils/php-fpm:8.4.12-k8s
#   （Helm values 常只寫 repository 不含 registry）
image_ref_strings() {
  local ref="$1" first="${1%%/*}"
  echo "$ref"
  if [ "$first" != "$ref" ] && { [[ "$first" == *.* ]] || [[ "$first" == *:* ]]; }; then
    echo "${ref#*/}"
  fi
}

# image_refs <repo:tag> → 引用位置（含「是其他 image 的基底」）
image_refs() {
  local ref="$1" strs=() s
  while IFS= read -r s; do strs+=("$s"); done < <(image_ref_strings "$ref")
  ref_locations "${strs[@]}"
  # 是不是其他 image 的基底（它的所有層是對方的前綴）：刪 tag 不會省空間，還會讓 build 重抓
  local layers child clayers fmt='{{range .RootFS.Layers}}{{.}} {{end}}'
  layers=$(docker image inspect --format "$fmt" "$ref" 2>/dev/null) || return
  for child in $(docker images --format '{{.Repository}}:{{.Tag}}' | grep -v '<none>' | grep -vxF "$ref"); do
    clayers=$(docker image inspect --format "$fmt" "$child" 2>/dev/null)
    [ "$clayers" != "$layers" ] && [ "${clayers#"$layers"}" != "$clayers" ] \
      && echo "docker:以它為基底的 image $child"
  done
  return 0
}
