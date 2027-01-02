# 給 Claude：Wreck Sandbox

Godot 4.8（Jolt 物理）破壞沙盒遊戲，目標上 Steam。使用者不是工程師：繁體中文、白話、先講結論。

- **2026-12-24 起是獨立專案**：不再是 YouTube 頻道的素材，也沒有每日自動排程；做什麼、先做哪個，由使用者在這裡決定。
- **方向（使用者 2026-12-24 定）**：一座很大的島、真的在運作的城市（行人、行車、鐵路、機場，地下有地鐵、水管、土壤和樹根），玩家扮演各種災難（核彈、巨獸等）。物理要真實又誇張。照 `ROADMAP.md` 做：先把一個路口從地面到地底做到好玩，再放大；每一步給使用者玩過才做下一步。城市運轉（電、車、人、鐵路、機場）先做完，核彈、巨獸等大災難排在後面（使用者 2026-12-24 定）。要順暢、像真的城市、建築多樣，有郊區、山、河、海上樂園；人和車照作息模擬，不是隨機亂走；災難要能互相引發。建築、車站、地下管線要照真實工法和設備搭，不能像骨牌或隨便拼的；誇張可以，但動起來要流暢。外星霸主等角色一律原創，不用別人的 IP。細節在 ROADMAP。
- **已定的喜好**：主題是破壞；畫面走積木風（低多邊形、平面上色，2026-12-24 選定，目標圖 `media/crossing/target_A_blocky.jpg`），不做寫實材質；夏威夷風人造島、有高樓；吊車鐵球擺動不自然、物件穿模這類看起來假的東西一律當 bug 先修。
- **給小朋友玩（使用者 2026-12-26 定）**：可以誇張、可以暴力，但不能有死亡、見血、屍體。人被炸飛就送醫、出院，掉進洞由直升機吊上來；怪獸、異形、老鼠逃走或鑽回地底，每種收場要有變化。新做的災難和角色都照這條；`tests/test_kind.gd` 會檢查。
- **工程和破壞一樣重要（使用者 2026-12-26 定，小朋友喜歡工程）**：重機、修路、蓋房子都要精細、照真實順序，蓋到一半也能炸。新做的建築要能用 `assembly.gd` 一件件蓋起來。
- **物理用同一套材質規則**：新做的會動的東西一律 `Matter.make(body, "材質")`（`scripts/matter.gd`），被炸用 `Matter.push`，不要自己寫重量和力道；落地和浮沉由 `forces.gd` 處理。
- **公開 repo**：github.com/jimmylee719/wreck-sandbox（MIT）。信箱、頻道 ID、影片 ID、Cloud 專案 ID、`/Users/` 路徑永遠不進 repo；commit 前 `git grep` 檢查。commit 作者信箱用 GitHub noreply（已設在這個 repo 的 git config）。
- **不複製 GPL／AGPL 程式碼**；建模、材質、場景用 GDScript 程式產生。需要 AI 生成的素材（音效、音樂、貼圖）一律交本機 AI 工作室（技能 `local-media-studio`），記進 `assets/PROVENANCE.md`；不用雲端生成、不下載別人的素材。
- **每次出版本**照 README「每次更新的發佈流程」：CHANGELOG 一段 → `config/version` → commit → tag → `zsh tools/record_release.sh <版本>` → 驗收 `media/releases/<版本>/` → `git push && git push --tags`。錄完抽幾格看有沒有穿模、浮空、動作不合物理。
- 效能：`zsh tools/bench.sh` 跑一次，fps 不能比上一版掉超過 10%。
- 測試：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_structure.gd`（其他 `tests/test_*.gd` 同樣，要分段的加 `-- --part=1`），全部 PASS 才 commit。
- 不能刪 `media/releases/` 的 mp4：不在 git 裡，只有這台有；`~/AI_Project/shorts-pilot` 的舊開發日誌片型也還指到它們。
- 16GB Mac：錄影、跑 bench 前先確認 AI 工作室沒在生成（`curl -s http://127.0.0.1:8791/api/status` 的 `running` 是空的）。
