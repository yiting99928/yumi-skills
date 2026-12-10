#!/usr/bin/env bash
# VM 磁碟與記憶體盤點（唯讀，不刪任何東西）
# 用法：bash audit.sh
set -u
source "$(dirname "$0")/lib-refs.sh"
_ref_build_list  # 候選檔案清單只建一次

hr() { printf '\n=== %s ===\n' "$1"; }

hr "磁碟"
df -h / | tail -1

hr "記憶體"
free -h | sed -n '1,3p'
if [ -r /proc/pressure/memory ]; then
  echo "PSI（some avg300 > 10 才算吃緊）："
  sed -n '1p' /proc/pressure/memory
fi

hr "Docker 用量"
docker system df 2>/dev/null

hr "沒有任何容器引用的 image（含已停止的容器）＋ 檔案引用位置"
used_ids=$(docker ps -a --format '{{.Image}}' | sort -u | xargs -r docker image inspect --format '{{.Id}}' 2>/dev/null | sort -u)
docker images --format '{{.ID}}\t{{.Repository}}:{{.Tag}}\t{{.Size}}\t{{.CreatedSince}}' | while IFS=$'\t' read -r id ref size age; do
  full=$(docker image inspect --format '{{.Id}}' "$id" 2>/dev/null)
  echo "$used_ids" | grep -qxF "$full" && continue
  refs=$( [ "$ref" = "<none>:<none>" ] || image_refs "$ref")
  if [ -n "$refs" ]; then
    printf '🔗 %-58s %8s  %s  ← 有引用，保留\n' "$ref" "$size" "$age"
    echo "$refs" | sed 's/^/     /'
  else
    printf '   %-58s %8s  %s  （查無引用）\n' "$ref" "$size" "$age"
  fi
done

hr "vscode-server 版本（★ = 有行程在跑，不能刪）"
srv="$HOME/.vscode-server/cli/servers"
running=$(ps -eo args= | grep -o 'cli/servers/Stable-[0-9a-f]\{40\}' | sort -u)
if [ -d "$srv" ]; then
  for d in "$srv"/Stable-*; do
    [ -d "$d" ] || continue
    name=$(basename "$d"); base=${name%.staging}
    mark=" "; echo "$running" | grep -qF "cli/servers/$base" && mark="★"
    printf '%s %6s  %s\n' "$mark" "$(du -sh "$d" 2>/dev/null | cut -f1)" "$name"
  done
fi

hr "家目錄快取 ＋ 工具引用位置"
du -xsh ~/.npm ~/.cache/* ~/.local/share/pnpm 2>/dev/null | sort -h -r | head -10 | while IFS=$'\t' read -r size path; do
  name=$(basename "$path")
  case "$name" in .npm|pnpm) refs="" ;; *) refs=$(ref_locations ".cache/$name" | head -3) ;; esac
  if [ -n "$refs" ]; then printf '🔗 %6s  %s  ← 有工具引用\n' "$size" "$path"; echo "$refs" | sed 's/^/     /'
  else printf '   %6s  %s\n' "$size" "$path"; fi
done

hr "/opt/projects 各專案（含 .git）"
for p in /opt/projects/*/; do
  [ -d "$p/.git" ] || continue
  printf '%6s  .git %6s  %s\n' "$(du -xsh "$p" 2>/dev/null | cut -f1)" "$(du -xsh "$p/.git" 2>/dev/null | cut -f1)" "$p"
done | sort -h -r | head -10

hr "容器記憶體"
docker stats --no-stream --format '{{.Name}}\t{{.MemUsage}}' 2>/dev/null | sort -t$'\t' -k2 -h -r | head -10

hr "最吃記憶體的行程（RSS MB）"
ps -eo rss=,etime=,pid=,args= --sort=-rss | head -12 | awk '{printf "%6.0f  %12s  %7s  ", $1/1024, $2, $3; $1=$2=$3=""; print substr($0,4,110)}'

hr "可能被遺忘的常駐程式（父行程是 init）"
ps -eo pid=,ppid=,etime=,args= | awk '$2==1' | grep -E 'chrome|vite|pnpm dev|npm run dev|nuxt|--init-file' | grep -v -E 'crashpad|grep' | cut -c1-150

echo
echo "盤點完成。清理前請先確認沒有其他 session 正在 build 或安裝套件。"
