# 給 Claude：Wreck Sandbox

Godot 4.7（Jolt 物理）破壞沙盒遊戲，「AI Builds a Game」頻道的遊戲，目標上 Steam。使用者不是工程師：繁體中文、白話、先講結論。

- **公開 repo**：github.com/jimmylee719/wreck-sandbox（MIT）。信箱、頻道 ID、影片 ID、Cloud 專案 ID、`/Users/` 路徑永遠不進 repo；commit 前 `git grep` 檢查。commit 作者信箱用 GitHub noreply（已設在這個 repo 的 git config）。
- **不複製 GPL／AGPL 程式碼**；建模、材質、場景用 GDScript 程式產生。需要 AI 生成的素材（音效、音樂、貼圖）一律交本機 AI 工作室（技能 `local-media-studio`），記進 `assets/PROVENANCE.md`；不用雲端生成、不下載別人的素材。
- **每次出版本**照 README「每次更新的發佈流程」：CHANGELOG 一段 → `config/version` → commit → tag → `zsh tools/record_release.sh <版本>` → 驗收 `media/releases/<版本>/` → `git push && git push --tags`。
- **每天 13:00 有自動排程**（shorts-pilot 的技能 `.claude/skills/game-daily`）會來做一個小功能、出版本、錄開發日誌。它只在這裡 `git status` 乾淨時動手，所以這裡做到一半的改動，告一段落就 commit，不然當天排程會跳過。
- 開發日誌片由 `~/AI_Project/shorts-pilot/resources/scenes.yaml` 的 `devlog_v*`（`footage:` 指到 `media/releases/<版本>/short.mp4`）產生；這裡不上傳影片。
- 測試：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_structure.gd`（`test_game.gd` 同樣），全部 PASS 才 commit。
- 16GB Mac：錄影、跑 bench 前先確認 AI 工作室沒在生成（`curl -s http://127.0.0.1:8791/api/status` 的 `running` 是空的）。
