#!/usr/bin/env bash
# VM 清理腳本。預設只預覽（dry-run），加 --apply 才會真的刪。
#
# 用法：
#   bash cleanup.sh --safe                       # 預覽三項安全清理
#   bash cleanup.sh --safe --apply               # 執行三項安全清理
#   bash cleanup.sh --image redis:7.2.4 --apply  # 刪指定 image（有容器或檔案引用會跳過）
#   bash cleanup.sh --git-gc /opt/projects/syno_web4.0 --apply
#
# 項目：
#   --build-cache    Docker build cache
#   --npm            npm 快取
#   --vscode         沒在跑的舊版 vscode-server
#   --safe           = --build-cache --npm --vscode
#   --image REF      刪除指定 image（可重複）；有容器（含已停止）或檔案引用就跳過
#   --git-gc PATH    對指定 repo 低優先序跑 git gc（可重複）
set -u
source "$(dirname "$0")/lib-refs.sh"
_ref_build_list  # 候選檔案清單只建一次

APPLY=0; DO_BUILD=0; DO_NPM=0; DO_VSCODE=0; IMAGES=(); REPOS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --build-cache) DO_BUILD=1 ;;
    --npm) DO_NPM=1 ;;
    --vscode) DO_VSCODE=1 ;;
    --safe) DO_BUILD=1; DO_NPM=1; DO_VSCODE=1 ;;
    --image) shift; IMAGES+=("${1:?--image 需要 repo:tag}") ;;
    --git-gc) shift; REPOS+=("${1:?--git-gc 需要路徑}") ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    *) echo "未知參數：$1（用 --help 看用法）"; exit 2 ;;
  esac
  shift
done

if [ $DO_BUILD -eq 0 ] && [ $DO_NPM -eq 0 ] && [ $DO_VSCODE -eq 0 ] && [ ${#IMAGES[@]} -eq 0 ] && [ ${#REPOS[@]} -eq 0 ]; then
  echo "沒有指定項目（用 --help 看用法）"; exit 2
fi

[ $APPLY -eq 1 ] && echo "模式：執行" || echo "模式：預覽（加 --apply 才會刪）"
disk() { df -h / | awk 'NR==2{print $3" used / "$4" free ("$5")"}'; }
echo "磁碟（前）：$(disk)"

# 刪除前的共同檢查：有沒有其他程式正在裝套件或 build
# 排除自己和祖先行程：呼叫這支腳本的 shell 命令列可能剛好含有這些字
self_pids=" "; p=$$
while [ "${p:-0}" -gt 1 ]; do self_pids="$self_pids$p "; p=$(ps -o ppid= -p "$p" | tr -d ' '); done
busy=$(ps -eo pid=,args= | awk -v self="$self_pids" '$0 ~ /(npm|pnpm|yarn) (install|ci|i |add)|docker build|docker compose build|buildkit|git (gc|repack|fetch|clone)/ && $0 !~ /awk/ && index(self, " "$1" ")==0')
if [ -n "$busy" ]; then
  echo; echo "⚠️ 偵測到正在安裝套件、build 或 git 操作的行程："; echo "$busy" | cut -c1-150
  if [ $APPLY -eq 1 ]; then echo "為避免打斷它們，這次不執行。等它們跑完再試。"; exit 1; fi
fi

run() { # run <說明> <指令...>
  if [ $APPLY -eq 1 ]; then echo "  執行：$1"; "${@:2}"; else echo "  會執行：$1"; fi
}

if [ $DO_BUILD -eq 1 ]; then
  echo; echo "== Docker build cache"
  docker system df --format '{{.Type}}\t{{.Size}}' | awk -F'\t' '$1=="Build Cache"{print "  目前："$2}'
  run "docker builder prune -af" sh -c 'docker builder prune -af | tail -1'
fi

if [ $DO_NPM -eq 1 ]; then
  echo; echo "== npm 快取"
  echo "  目前：$(du -sh ~/.npm 2>/dev/null | cut -f1)"
  run "npm cache clean --force" sh -c 'npm cache clean --force >/dev/null 2>&1; echo "  之後：$(du -sh ~/.npm 2>/dev/null | cut -f1)"'
fi

if [ $DO_VSCODE -eq 1 ]; then
  echo; echo "== 舊版 vscode-server"
  srv="$HOME/.vscode-server/cli/servers"
  # 用執行路徑判斷是否在跑；不用 pgrep -f（會比對到自己）
  running=$(ps -eo args= | grep -o 'cli/servers/Stable-[0-9a-f]\{40\}' | sort -u)
  for d in "$srv"/Stable-*; do
    [ -d "$d" ] || continue
    name=$(basename "$d"); base=${name%.staging}
    if echo "$running" | grep -qF "cli/servers/$base"; then
      echo "  保留（執行中）：$name"
    else
      run "刪除 $name（$(du -sh "$d" | cut -f1)）" rm -rf -- "$d"
    fi
  done
fi

if [ ${#IMAGES[@]} -gt 0 ]; then
  echo; echo "== Docker image"
  used_ids=$(docker ps -a --format '{{.Image}}' | sort -u | xargs -r docker image inspect --format '{{.Id}}' 2>/dev/null | sort -u)
  for ref in "${IMAGES[@]}"; do
    id=$(docker image inspect --format '{{.Id}}' "$ref" 2>/dev/null) || { echo "  不存在：$ref"; continue; }
    if echo "$used_ids" | grep -qxF "$id"; then
      echo "  跳過（有容器引用）：$ref"
    elif refs=$(image_refs "$ref"); [ -n "$refs" ]; then
      echo "  跳過（有檔案引用）：$ref"; echo "$refs" | sed 's/^/      /'
    else
      size=$(docker image inspect --format '{{.Size}}' "$ref" | awk '{printf "%.0fMB", $1/1e6}')
      run "docker rmi $ref（$size）" sh -c "docker rmi '$ref' >/dev/null && echo '  已刪除'"
    fi
  done
fi

for repo in "${REPOS[@]}"; do
  echo; echo "== git gc：$repo"
  if ! git -C "$repo" rev-parse --git-dir >/dev/null 2>&1; then echo "  不是 git repo，跳過"; continue; fi
  gd=$(git -C "$repo" rev-parse --absolute-git-dir)
  if ls "$gd"/*.lock >/dev/null 2>&1; then echo "  有 .lock 檔，可能有 git 正在跑，跳過"; continue; fi
  pack=$(du -sk "$gd/objects" | cut -f1); free=$(df -k --output=avail "$gd" | tail -1)
  echo "  .git/objects：$((pack/1024/1024))G，剩餘空間：$((free/1024/1024))G"
  if [ "$free" -lt "$pack" ]; then echo "  剩餘空間小於 pack 大小，gc 過程可能塞爆磁碟，跳過"; continue; fi
  run "git gc（低優先序，可能要十幾分鐘）" sh -c "cd '$repo' && nice -n 15 ionice -c3 git -c pack.threads=2 -c pack.windowMemory=256m gc --quiet && echo \"  之後：\$(du -sh '$gd' | cut -f1)\""
done

echo; echo "磁碟（後）：$(disk)"
