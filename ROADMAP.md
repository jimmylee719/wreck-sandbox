# Roadmap

> 2026-12-24 改寫。舊的排法（先把島蓋完、每天加一小格）作廢，舊項目在 git 紀錄裡。

## 這是什麼遊戲

一座很大的島，上面是一座**真的在運作的城市**：行人、行車、鐵路、機場，地底下有地鐵、水管、土壤和樹根。
玩家扮演各種**災難**（炸彈、核彈、巨獸……）來破壞它。物理要真實，場面要誇張。

**爆點（第一個要證明的事）**：地面炸得開。馬路被炸出大坑，露出底下的土層、斷掉噴水的水管，和還在跑的地鐵。

## 做法

1. **先做小而完整的一塊，再放大。** 每一步都是使用者能親手玩的版本；玩過覺得對，才做下一步。
2. **最難、最沒把握的先試**：能炸開的地面 → 活的街道 → 整座會運轉的島 → 核彈等級的大場面 → 巨獸。試不成就換做法，不先鋪大地圖。
3. **城市分遠近**：看得到細節的地方才跑完整的碎裂物理，遠處用簡化版，災難靠近時再換成能碎的。
   依據：這台 Mac（M6）實測約 2,400 塊同時在動是 60 fps 的上限；9 棟同時鬆脫會卡約 0.12 秒。這個切換方式還沒驗證。
4. 看起來假的（穿模、浮空、不合物理）一律當 bug，先修再加新東西。
5. 建模、材質、場景用 GDScript 產生；需要 AI 生成的素材交本機 AI 工作室。

## 第 1 步：一個路口，從地面到地底

**現況（2026-12-24）**：C01–C04 有可玩的原型（`crossing.tscn`，開法見 README「城區原型」），等使用者玩過才打勾。畫面風格已定：**積木風**（使用者 2026-12-24 選，目標圖 `media/crossing/target_A_blocky.jpg`）。C05 目前只有「按空白鍵放慢」，還沒有重播。
還缺：東西掉進水裡會濺水，但不會浮。

- [ ] C01 炸得開的地面：一個路口，柏油 → 土壤 → 岩層；炸彈炸出真的坑，坑的大小跟威力有關，車和路燈會滑進去
- [ ] C02 路口底下的地鐵：一段隧道、一班來回跑的列車；隧道被炸穿就看得到，列車開到斷掉的軌道會出軌
- [ ] C03 地下水管：炸斷會噴水柱，水往坑裡積
- [ ] C04 路口四周 4–6 棟不同高度、能倒的樓；底下被掏空就會倒，倒下會砸壞隔壁
- [ ] C05 慢動作重播最精彩的一刻

**過關標準**：使用者玩過，覺得「炸開地面看到地鐵」夠爽；60 fps，爆炸那一下不明顯卡頓。

## 第 2 步：路口活起來

**現況（2026-12-24）**：C06–C09 都放進同一個 `crossing.tscn`，等使用者玩過才打勾。另外加了白天／晚上（N 鍵）。行人沒有血腥，被吹飛後會爬起來再跑。還沒有：停電後搶修復電、地鐵因停電停駛。

- [ ] C06 行車：照車道開、紅燈停、前面有坑或瓦礫會煞車或掉進去
- [ ] C07 行人：走人行道、過斑馬線，聽到爆炸會逃，會被氣浪吹飛（不做血腥，待使用者確認）
- [ ] C08 停電：電纜斷了，那一區的燈和紅綠燈一起熄
- [ ] C09 樹根與土壤：樹連著根和土一起被掀起來

## 第 3 步：放大成整座會運轉的島

使用者 2026-12-24 決定：城市運轉的部分先做，核彈等大災難往後排。

**現況（2026-12-24）**：C13 的第一版放進 `crossing.tscn`：約 690 公尺寬的島、8×8 街區、484 棟樓，遠近兩版切換可用，等使用者玩過才打勾。離「幾公里」還差約 4–5 倍寬，島上目前只有城區、公園和海灘。連續 8 顆最大的炸彈炸市中心，平均 86 fps、最慢一格 48 毫秒。

- [ ] C13 大地圖：城市一區一區載入，遠處簡化（現在的島只有約 124 公尺寬，要重做成幾公里等級；實際大小由效能決定）
- [ ] C14 鐵路與地鐵路網：車站、時刻表、旅客上下車
- [ ] C15 機場：起降、滑行、航廈
- [ ] C16 港口、住宅區、工業區、森林與山
- [ ] C17 全島的水、電、瓦斯網路：一個地方斷，會影響別的區

## 第 4 步：大災難

- [ ] C10 核彈：閃光 → 衝擊波一圈圈掃過，近的樓粉碎、遠的破窗 → 蕈狀雲（先擴到約 20–30 棟樓來試）
- [ ] C11 巨獸：從海裡上岸，走路踩穿馬路、掃倒大樓、抓起列車；腳步和重量要像真的
- [ ] C12 災難選單：選一種災難 → 破壞 → 看重播和損失金額 → 換一種再來
- [ ] C18 更多災難：隕石、地震、海嘯、龍捲風

## 第 5 步：上 Steam

- [ ] C19 選單、設定、存檔、手把、Windows 版測試
- [ ] C20 商店頁、預告片、試玩版

## 還沒決定

- 吊車與鐵球：先留著，之後當成其中一種破壞工具，或拿掉。
- 有沒有任務和分數，還是純粹自由破壞。

## 已經做好的（0.1.0–0.3.4）

`tools/record_release.sh` 和測試會讀下面這幾行，格式不要改。建造影片只認 `A` 開頭的項目；做 `C` 項目時它會重播 A08，下次出版本前要決定改掉或拿掉建造影片。

- [x] A01 Ground and roads — the grid floor, two crossing streets with yellow lines, sidewalks, zebra crossings and the lawn plot (v0.1.0)
- [x] A02 Glass tower — a 7-storey tower of 266 breakable blocks with 140 glass windows on the central plot (v0.3.0)
- [x] A03 Crawler crane — a yellow lattice crane on tracks with a wrecking ball on a steel rope (v0.1.0)
- [x] A04 Street trees and parked cars — 12 low-poly trees and 5 parked cars along the streets (v0.1.0)
- [x] A05 Background blocks — six plain apartment blocks around the edge (placeholders, replaced in A15) (v0.1.0)
- [x] A06 Ocean and coastline — the flat grid becomes an island: a ring of sand around the town and turquoise water with gentle waves out to the horizon (v0.3.2)
- [x] A07 Palm trees and beach — palms along the beach, sun umbrellas, a lifeguard tower and a wooden boardwalk (v0.3.3)
- [x] A08 Coastal road and street lamps — a road around the island's edge joining the streets, 56 lamp posts that light up when night falls (N key), traffic lights at the crossings (v0.3.4)

夜間還沒修的小毛病：飛濺的玻璃像亮紙片；破窗是平的黑橢圓；夜裡爆炸的光比火球晚約 0.4 秒才熄。
