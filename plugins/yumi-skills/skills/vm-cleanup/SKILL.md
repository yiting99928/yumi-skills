---
name: vm-cleanup
description: 用腳本盤點並清理開發 VM 的磁碟與記憶體（Docker image／cache、舊版 vscode-server、npm 快取、git gc、殘留的 dev server 與瀏覽器）。使用者說「清理 VM」「磁碟滿了」「空間不夠」「記憶體不夠」「swap 滿了」「要不要跟 IT 申請記憶體」，或安裝新專案前後發現磁碟吃緊時使用。
---

# VM 清理

開發 VM 會被 Docker image、舊版 vscode-server、套件快取和忘了關的 dev server 慢慢塞滿。這個 skill 用兩支腳本處理：

- `scripts/audit.sh`：唯讀盤點，不刪任何東西。
- `scripts/cleanup.sh`：照指定項目清理。預設只預覽，加 `--apply` 才會刪；刪之前會自動檢查是否在使用中。
- `scripts/lib-refs.sh`：兩支腳本共用的「引用位置」查詢，見下方〈引用檢查〉。

腳本路徑相對於本 skill 目錄。

## 流程

1. **盤點**：跑 `bash scripts/audit.sh`。
2. **問有沒有其他 session 在跑**：正在 `npm install`、`docker build` 或 `git` 操作時清快取會拖慢或打斷它。使用者說有，就等對方跑完再清。`cleanup.sh --apply` 偵測到這類行程也會自己停下。
3. **列確認表格給使用者勾**：依盤點結果填下方的表格，每一列都要寫大小、理由和**引用位置**，只列真的能清的項目。`audit.sh` 標 🔗 的項目有引用，預設保留，表格裡寫出引用的檔案與行號。
4. **預覽**：照使用者勾的項目組 `cleanup.sh` 指令，先不加 `--apply` 跑一次，把預覽結果給使用者看。
5. **執行**：使用者確認後加 `--apply` 重跑，回報前後的磁碟用量。

`audit.sh` 列出、但腳本不處理的項目（忘了關的 dev server、瀏覽器、孤兒終端機），一樣放進表格；使用者勾了，再依 Gotchas 用 PID 個別結束。

## 確認表格

```markdown
| # | 項目 | 大小 | 級別 | 理由 | 引用位置 | 清？ |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Docker build cache | 0.5G | 安全 | 只是快取 | — | ✅ |
| 2 | npm 快取 | 2.9G | 安全 | 只是快取，需要時重抓 | — | ✅ |
| 3 | vscode-server `Stable-661626d` | 690M | 安全 | 沒有行程在跑 | — | ✅ |
| 4 | image `redis:7.2.4` | 116M | 要確認 | 沒有容器引用，2 年前 | 查無 | ❓ |
| 5 | image `php-builder:8.4.12` | 691M | 保留 | 容器還在跑舊版，下次重建會用到 | `bee_drive/.docker/docker-compose.yml:29` | ⛔ |
| 6 | syno_web4.0 `git gc` | 13G → 約 11G | 要確認 | 19 個 pack，要跑十幾分鐘 | — | ❓ |
| 7 | web-docs-portal Vite（PID 1438967） | 0.1G 記憶體 | 要確認 | 父行程是 init，開了 3 天 | — | ❓ |
```

「安全」預設 ✅，「要確認」預設 ❓ 讓使用者決定，有引用的標 ⛔ 保留並寫出位置，「不建議動」不列進表格，只在表格下方用一句話帶過。

## 引用檢查

「沒有容器引用」不等於「沒在用」。`lib-refs.sh` 會查這些地方：

| 範圍 | 內容 |
| --- | --- |
| 專案設定檔 | `$PROJECT_ROOTS`（預設 `/opt/projects`）下的 Dockerfile、compose、Helm values、CI（`.gitlab-ci.yml`、`.gitlab/ci/*.yml`）、`.sh`、`.env`、Makefile、`.toml`、`.json` |
| 家目錄工具 | `~/.local/share`（不含 pnpm store）、`~/bin`、`~/.local/bin` |
| 排程 | `crontab` |
| Docker | 是不是其他 image 的基底（刪了不省空間，下次 build 還要重抓） |

- image 會同時搜完整名稱和去掉 registry 的名稱，例如 `mis_utils/php-fpm:8.4.12-k8s`（Helm values 常這樣寫）。
- 快取目錄搜的是 `.cache/<名稱>` 路徑，例如 `~/.cache/ms-playwright` 被 mermaid-render 引用。
- `.md` 文件只是提到，不算引用；`node_modules`、`vendor`、`.git` 等不搜。
- 要再確認某個項目，可以手動查：`source scripts/lib-refs.sh; image_refs <repo:tag>` 或 `ref_locations <字串>`。
- 腳本查不到的引用：別台機器、GitLab runner 以外的 CI、其他使用者的設定。使用者提到「某某會用到」時以使用者為準。

## 清理項目與指令

| 級別 | 項目 | `cleanup.sh` 參數 | 注意 |
| --- | --- | --- | --- |
| 安全 | Docker build cache | `--build-cache` | 只是快取 |
| 安全 | npm 快取 | `--npm` | 正在用的部分清不掉，屬正常 |
| 安全 | 沒在跑的舊版 vscode-server | `--vscode` | 腳本用執行路徑判斷，在跑的會保留 |
| 安全 | 以上三項 | `--safe` | |
| 要確認 | 沒有容器引用的 Docker image | `--image repo:tag`（可重複，要寫 `audit.sh` 列出的完整名稱） | 有容器引用（含已停止）或檔案引用會自動跳過，並印出引用位置 |
| 要確認 | 大型 repo 的 `.git` | `--git-gc PATH`（可重複） | 低優先序跑，要十幾分鐘；剩餘空間小於 pack 大小、或有 `.lock` 檔時會自動跳過 |
| 要確認 | 忘了關的 dev server／瀏覽器 | 腳本不處理 | 用 PID `kill`，見 Gotchas |
| 不建議動 | `~/.local/share/pnpm` | — | 各專案 `node_modules` 連到這裡，清了要全部重裝 |
| 不建議動 | `pkill -f .vscode-server` | — | 會斷掉所有 VS Code 遠端連線，包含正在跑的 Claude session |

範例：

```bash
bash scripts/cleanup.sh --safe --image redis:7.2.4          # 預覽
bash scripts/cleanup.sh --safe --image redis:7.2.4 --apply  # 執行
bash scripts/cleanup.sh --git-gc /opt/projects/syno_web4.0 --apply # 放背景跑
```

## 判斷記憶體夠不夠

看 `free -h` 的 **available** 和 PSI，不要看 swap：

- available 長時間低於 2G，或 `/proc/pressure/memory` 的 `some avg300` 大於 10，才算吃緊。
- swap 用滿通常是閒置的 nginx／php-fpm worker 被換出去，不影響速度。
- 吃緊時先關多餘的 VS Code 遠端視窗和 dev server；仍不夠才向 IT 申請加記憶體。

## Gotchas

- `pgrep -f` / `pkill -f` 會比對到自己這支指令：pattern 字串出現在 bash 命令列裡，指令會把自己判成「在跑」或把自己砍掉。改用 `ps -eo args= | grep -o '<固定路徑片段>'` 判斷，用 PID `kill`。
- vscode-server 是否在用，要看行程的執行路徑 `cli/servers/Stable-<hash>`；`lru.json` 只是最近用過的清單，不代表正在跑。
- 互動式 bash（VS Code 終端機留下的 `--init-file` 孤兒）會忽略 `SIGTERM`，要用 `kill -HUP <pid>`。
- `agent-browser close` 只關頁面，不一定會收掉 Chrome 行程，關完要再查一次。
- 被中斷的清理指令可能已經做了一部分，繼續前先唯讀檢查實際狀態。
- compose 改了 image 版本但容器還沒重建時，新版 image 沒有容器引用、卻是下次 `docker compose up` 要用的；靠檔案引用檢查才抓得到。
