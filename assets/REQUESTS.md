# 素材需求清單（這版需要、還沒有的）

規則：素材一律交 AI 工作室（`local-media-studio`）在本機生成，不用雲端生成、不下載別人的素材；
做好的每個檔都要在 `assets/PROVENANCE.md` 記「模型、授權、提示詞／來源」。程式能做的（模型、shader、程序化音效）直接做。
狀態：⬜ 還沒做 · 🟨 做了待驗收 · ✅ 已進遊戲

## 音效（0.2.0）
| 狀態 | 檔名（assets/sfx/） | 用途 | 規格 | 風格／描述 |
|---|---|---|---|---|
| ✅ | ball_hit_concrete_1..3 | 破壞球撞牆 | 單聲道 OGG、≤2 s | 鐵球撞混凝土，悶重＋碎裂 |
| ✅ | concrete_break_1..3 | 連結斷、柱子壓垮 | ≤2 s | 乾脆的混凝土碎裂 |
| ✅ | debris_fall_1..3 | 碎塊落地 | ≤3 s | 碎石在柏油路上彈跳 |
| ✅ | collapse_rumble_1..2 | 整層樓落地 | 5–7 s | 低沉轟隆、樓板層層壓下 |
| ✅ | explosion_1..2 | TNT | ≤3 s | 爆破拆除，短促有力 |
| ✅ | glass_shatter_1..2 | 牆（有窗）破 | ≤2 s | 窗玻璃碎裂 |
| ✅ | heavy_whoosh / cable_creak / ball_drop_ground / fuse_burning | 擺盪、鋼索、球落地、引信 | ≤3 s | — |
| ✅ | crane_diesel_idle（循環）、ambience_wind_loop（循環） | 吊車引擎、環境 | 無縫循環 6–12 s | 柴油引擎怠速／城市微風 |
| ⬜ | car_hit、car_alarm | 碎塊砸到停著的車 | ≤3 s | 金屬凹陷＋汽車警報 |
| ⬜ | ui_click、ui_confirm | 之後的選單 | ≤0.4 s | 柔和、圓潤（earshot `--set ui --theme soft`） |

## 音樂
| 狀態 | 檔名 | 用途 | 規格 | 風格 |
|---|---|---|---|---|
| ⬜ | music/sandbox_loop.ogg | 遊戲中背景音樂 | 90–120 s、可無縫循環、-18 LUFS | 輕快 lo-fi／chiptune，跟頻道 devlog 同調（ACE-Step，`gen-music-best.py`） |
| ⬜ | music/menu.ogg | 標題畫面 | 60 s 循環 | 同上、較安靜 |

## 貼圖／美術
| 狀態 | 檔名 | 用途 | 規格 | 風格 |
|---|---|---|---|---|
| ⬜ | textures/concrete_wall.png | 牆面細節（目前純頂點色） | 1024² 無縫 | 明亮低多邊形、乾淨白色粉刷，細微噪點 |
| ⬜ | textures/window_glass.png | 窗戶反光 | 512² | 淡藍玻璃、簡單反光斜線 |
| ⬜ | textures/rubble_detail.png | 碎塊斷面 | 512² 無縫 | 灰色粗糙混凝土斷面 |
| ⬜ | icon/app_icon.png | 遊戲圖示 | 1024²（另縮 256/128/64） | 黃色吊車＋破壞球，白底友善配色 |

## Steam 商店（上架前；尺寸以 Steamworks 後台當時的要求為準）
| 狀態 | 檔名（store/） | 用途 | 規格 |
|---|---|---|---|
| ⬜ | header_capsule.png | 商店頁頂端 | 920×430 |
| ⬜ | small_capsule.png | 清單縮圖 | 462×174 |
| ⬜ | main_capsule.png | 首頁輪播 | 1232×706 |
| ⬜ | vertical_capsule.png | 季節特賣直式 | 748×896 |
| ⬜ | library_capsule.png | 玩家收藏庫 | 600×900 |
| ⬜ | library_hero.png | 收藏庫大圖（無字） | 3840×1240 |
| ⬜ | library_logo.png | 收藏庫標誌（透明背景） | 1280×720 |
| 🟨 | screenshots | 商店截圖（至少 5 張） | 1920×1080，`record_release.sh` 每版產生 3 張 |
| 🟨 | trailer | 商店預告 | 1920×1080，`media/releases/<版本>/wide.mp4` |

主視覺風格（capsule 共用）：跟遊戲同一個畫面語言——藍色格線地面、白牆紅邊大樓正在倒、黃色吊車和黑色破壞球、煙塵、晴天。capsule 上的遊戲名字用字型疊上去（AI 生的字會錯），背景圖先用遊戲實機截圖＋AI 工作室重繪，比照 `local-media-studio` 的 `chinese-text.md`／`image-prompts.md` 做法。
