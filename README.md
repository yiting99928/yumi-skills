# yumi-skills

個人 Claude Code skills 整合包(marketplace + plugin)。

## 內容

### Plugin:`yumi-skills`(隨 repo 散布)

| Skill | 來源 | 授權 | 用途 |
|---|---|---|---|
| `nuxt` | [antfu/skills](https://github.com/antfu/skills) | MIT | Nuxt SSR、auto-imports、server routes |
| `vue` | antfu/skills | MIT | Vue 3 Composition API、reactivity |
| `vue-best-practices` | antfu/skills | MIT | Vue 3 + `<script setup>` + TS 最佳實踐 |
| `vue-router-best-practices` | antfu/skills | MIT | Vue Router 4 模式與導航守衛 |
| `vite` | antfu/skills | MIT | Vite 設定、plugin API、Vite 8 / Rolldown 遷移 |
| `pnpm` | antfu/skills | MIT | pnpm workspace 與依賴管理 |
| `web-design-guidelines` | antfu/skills | MIT | UI 無障礙 / 設計審查 |
| `skill-creator` | [anthropics/skills](https://github.com/anthropics/skills) | Apache 2.0 | 建立與優化 skill |
| `mcp-builder` | anthropics/skills | Apache 2.0 | 開發 MCP server |
| `webapp-testing` | anthropics/skills | Apache 2.0 | Playwright 本地網頁測試 |
| `grill-me` | [mattpocock/skills](https://github.com/mattpocock/skills) | MIT | `/grill-me` 入口:動手前連環訪談,把計畫盤到沒有隱含假設 |
| `grilling` | mattpocock/skills | MIT | 訪談主體(model-invoked,說「grill me」也會觸發) |
| `vm-cleanup` | 自製 | — | 盤點並清理開發 VM 的磁碟與記憶體(Docker、vscode-server、快取、git gc) |

### 腳本安裝(授權不可再散布,現抓官方 repo)

`docx` / `xlsx` / `pptx` / `pdf` — Word、Excel、PowerPoint、PDF 文件處理。

## 在新機器上安裝

1. 在 Claude Code 輸入 `/plugin` → **Marketplaces** → **Add**,貼上這個 repo 的
   GitHub URL(或本機 clone 路徑),按 Add。
2. 切到 **Plugins** 分頁,安裝 `yumi-skills@yumi-skills`。
3. 安裝文件類 skills:

   ```bash
   ./scripts/install-anthropic-doc-skills.sh
   ```

4. 開新 session,輸入 `/` 應可看到 `yumi-skills:nuxt` 等 skills。

## 更新

- 更新本 repo 的 skills 後 push;其他機器在 `/plugin` 的 marketplace 按重新整理即可。
- 上游有更新時,重新從 antfu/skills、anthropics/skills、mattpocock/skills 複製對應資料夾進來。

## 授權

- antfu/skills 來源:MIT,全文見 [LICENSES/antfu-skills-MIT.md](LICENSES/antfu-skills-MIT.md)
- mattpocock/skills 來源(grill-me / grilling):MIT,全文見 [LICENSES/mattpocock-skills-MIT.md](LICENSES/mattpocock-skills-MIT.md)
- anthropics/skills 來源(skill-creator / mcp-builder / webapp-testing):Apache 2.0,
  各 skill 資料夾內附 `LICENSE.txt`
- 文件類 skills(docx/xlsx/pptx/pdf)為 Anthropic 限制性授權,不隨本 repo 散布
