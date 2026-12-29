class_name Lang
## The words on the screen, in English and in Traditional Chinese. English is the key; what has no translation stays English.

static var zh := OS.get_locale_language() == "zh"

const ZH := {
	# weapons
	"Small bomb": "小炸彈", "Big bomb": "大炸彈", "Bunker buster": "鑽地彈", "Cluster bomb": "集束炸彈", "Air raid": "地毯式轟炸",
	"Fire bomb": "燃燒彈", "Missile": "導引飛彈", "Dynamite": "定時炸藥",
	"A neat hole in the road.": "馬路上炸一個小洞。", "Takes the front off a building.": "炸掉大樓的一面。",
	"Digs down to the metro.": "一路炸穿到捷運。", "Opens in the air and scatters a dozen small ones.": "在空中打開，灑下十幾顆小炸彈。",
	"A bomber drops a row of six along the way you look.": "轟炸機飛過，沿著你看的方向丟一排六顆。",
	"Little damage, a lot of fire.": "破壞不大，但是到處起火。", "Flies in low and hits the wall you point at.": "低空飛來，直接打中你指的那面牆。",
	"Place as many as you like, then press F.": "想放幾個就放幾個，再按 F 一起引爆。",
	"Weapons": "武器", "Events": "事件",
	"100 rats": "百隻老鼠", "100 aliens": "百隻異形", "Money rain": "天降鈔票", "Fireworks": "煙火大會", "Meteor shower": "流星雨",
	"They come out of the sewer. The city tries cats, then a piper.": "從下水道湧出來。市府先放貓，再請吹笛人。",
	"Something falls from the sky, and it is not alone. More than one lands if you like.": "有東西從天上掉下來，而且不只一隻。可以連放好幾波。",
	"A plane drops bank notes. Watch what people do.": "天上灑下鈔票，看看大家會怎麼做。",
	"A big show. People stop and look up.": "一場大型煙火，路人會停下來看。",
	"Burning rocks all over the district.": "燃燒的石頭砸滿整個街區。",
	"Play as the kid": "主角", "From the driver's seat": "駕駛座視角", "From behind": "車後視角", "Skylark flying car": "雲雀號飛天車", "W S fly   A D turn   Space up   Shift down   C view   E get out on the ground": "W S 前進後退　A D 轉彎　空白鍵 上升　Shift 下降　C 切換視角　E 落地後下車",
	"Too high to get out: Shift takes you down": "太高了不能下車，按 Shift 降落", "Hold the right button: look around": "按住滑鼠右鍵 看四周",
	"Left button: water balloon   F whoopee cushion   C dance   Q hello": "滑鼠左鍵 丟水球　F 放屁坐墊　C 跳舞　Q 揮手",
	"Splash! Got one": "啪！水球命中", "Whoopee cushion": "放屁坐墊", "Everybody dances": "大家一起跳舞", "Made them jump": "嚇一大跳", "Pigeon chase": "追鴿子", "Belly flop": "肚皮跳水", "Who dug that hole?": "這洞是誰挖的？",
	"Across the lawn": "開車壓草皮", "Flying start": "車子飛起來了", "Splashed a monster": "水球丟怪獸", "A wet cow": "溼答答的動物", "Free car wash": "免費洗車", "Low over the street": "貼著馬路飛",
	"Good as gold": "乖寶寶", "Little rascal": "小淘氣", "Cheeky monkey": "搗蛋鬼", "Prank master": "惡作劇高手", "Trouble on two legs": "頭號麻煩人物", "King of mischief": "調皮大王",
	"Moo Moo Milk": "哞哞牛奶", "Skylark: skip the jam": "雲雀號：塞車再見", "Banana Air: peel and go": "香蕉航空：剝了就飛", "Sleepy Sloth Pillows": "樹懶牌枕頭", "Dino Donuts: roar for more": "恐龍甜甜圈", "Tonight: the big water fight": "今晚：水球大戰", "Volcano Curry": "火山咖哩", "Socks for octopuses": "章魚襪子專賣", "Get in": "上車", "Turn it over": "翻正", "Car": "汽車", "Jeep": "休旅車", "Van": "廂型車", "Mail van": "郵務車", "Parcel van": "快遞車", "Money van": "運鈔車", "Dustcart": "垃圾車", "Bus": "公車", "Big lorry": "大貨車", "Motorbike": "重機車", "Scooter": "機車", "Bicycle": "腳踏車", "Electric bike": "電動腳踏車", "Fire engine": "消防車", "Police car": "警車", "Ambulance": "救護車", "Tractor": "曳引機", "Combine harvester": "聯合收割機", "Digger": "挖土機", "Bulldozer": "推土機", "Road roller": "壓路機", "Ouch! The doctor has put a plaster on it. Off you go": "好痛！醫生幫你貼好 OK 繃了，繼續玩吧", "The helicopter has pulled you out of the deep hole": "直升機把你從深坑裡吊上來了", "The car is sinking. Swim!": "車子要沉了，快游泳！", "There is no room for it here": "這裡放不下，換個空一點的地方", "Left button: work": "滑鼠左鍵 工作", "W S drive   A D steer   Space handbrake   Q horn   C view   E get out": "W S 前進後退　A D 轉彎　空白鍵 甩尾煞車　Q 喇叭　C 切換視角　E 下車", "W A S D walk   Shift run   Space jump   E get in   G call a vehicle   Z X which one   P back to the sky": "W A S D 走路　Shift 跑步　空白鍵 跳　E 上車　G 叫車　Z X 換車種　P 回到天上",
	"Bakery": "麵包店", "Cafe": "咖啡館", "Books": "書店", "Noodles": "麵館", "Flowers": "花店", "Pharmacy": "藥局", "Toys": "玩具店", "Supermarket": "超市",
	"Airport tunnel": "海底隧道", "Market and sea park": "市場 海上樂園", "North tunnel": "北隧道",
	"Pizza": "披薩", "Deli": "熟食店", "Burgers": "漢堡店",
	"Bubble tea": "珍珠奶茶", "Pet shop": "寵物店", "Barber": "理髮店", "Arcade": "電玩城", "City hall": "市政府", "Post office": "郵局", "Library": "圖書館", "Primary school": "國小", "Bank": "銀行",
	# buttons
	"Day / night": "白天／晚上", "Clock": "時鐘", "Slow motion": "慢動作", "Under the street": "看地底下", "Look inside": "看大樓裡面",
	"News camera": "新聞直升機鏡頭", "Go to the scene": "去看災情", "Start over": "重新開始", "Sound": "聲音", "Shake": "鏡頭晃動", "Hide": "隱藏介面",
	"BLOW IT UP": "引爆", "Click a building to look inside": "點一棟大樓看裡面",
	# the city
	"night": "夜晚", "early morning": "清晨", "morning rush": "早上尖峰", "quiet morning": "悠閒的早上", "morning": "上午", "lunch time": "中午",
	"afternoon": "下午", "evening rush": "傍晚尖峰", "evening": "晚上", "the city sleeps": "城市睡著了",
	"Mon": "週一", "Tue": "週二", "Wed": "週三", "Thu": "週四", "Fri": "週五", "Sat": "週六", "Sun": "週日",
	"asleep": "睡覺", "at home": "在家", "at work": "上班", "on the way": "在路上", "clock stopped": "時鐘停住",
	# emergency
	"All quiet": "一切正常", "Accident": "事故", "Emergency": "緊急狀況", "Major disaster": "重大災害", "Army called in": "軍隊出動", "State of emergency": "全城戒嚴",
	"Fire engines": "消防車", "Ambulances": "救護車", "Police": "警車", "Army": "軍隊", "Press": "記者", "Works": "工程隊",
	"Fires": "起火", "Hurt": "待救", "Rescued": "已救出", "In hospital": "住院中", "Well again": "已康復", "Under repair": "修復中", "Repaired": "已修好",
	"FIRE STATION": "消防局", "POLICE": "警察局", "HOSPITAL": "醫院", "PUBLIC WORKS": "工務局", "NEWS": "電視台", "LIVE": "直播",
	# headlines
	"BREAKING": "快訊",
	"Lava-back titan": "熔岩背巨獸", "Crystal-back titan": "晶脊巨獸", "Street-swallower worm": "吞街巨蟲",
	"Seismographs go wild: something is moving under the city": "地震儀瘋狂跳動：有東西在城市底下移動",
	"A giant beast has come out of the ground at %s!": "%s有巨獸從地底爬出來！", "The beast gives up at %s!": "巨獸在%s投降了！",
	"People at %s report a growl from deep below": "%s居民表示聽到地底深處傳來低吼",
	"Tanks are rolling into the city": "戰車部隊開進市區", "Attack helicopters are in the air": "攻擊直升機升空", "Fighter jets have been scrambled": "戰鬥機緊急起飛",
	"A destroyer opens fire from the sea": "驅逐艦從海上開火", "Last resort: heavy bomb in ten seconds. Take cover!": "最後手段：重型炸彈十秒後投下，立刻找掩護！",
	"Clean-up crews collect the cast-off shell at %s": "清潔隊抵達%s，回收巨獸脫落的甲殼", "The last piece of shell is on its way to the museum. The clean-up is complete": "最後一片甲殼送往博物館展覽，清理完成",
	"The beast has had enough: it digs itself back in at %s": "巨獸受夠了：在%s鑽回地底睡覺去了", "The beast has had enough: it leaps over the roofs of %s into the sea": "巨獸受夠了：從%s一躍跳過屋頂，跳進大海游走了",
	"The worm has had enough: it tunnels away from %s, out to sea": "巨蟲受夠了：從%s的地底一路鑽向大海",
	"Rats": "鼠群", "Alien swarm": "異形大軍", "There is no room for any more of them!": "街上已經擠滿了！",
	"The last rats are back in their holes. The city can breathe again": "最後一批老鼠躲回地洞，市民鬆了一口氣",
	"The last aliens float home in their bubbles. The city is saved": "最後一批異形坐著泡泡飄回太空，城市得救了",
	"Rats! A hundred of them pour out of the sewer at %s": "老鼠！%s的下水道湧出大批老鼠", "The city lets the cats out": "市府放出捕鼠貓隊",
	"A piper offers his help: his van leads the rats to the sea for a swim": "吹笛人來幫忙：音樂車帶老鼠去海邊游泳",
	"Unknown object enters the atmosphere": "不明物體進入大氣層", "Creatures from space swarm through %s!": "外星生物湧進%s！",
	"Meteor shower! Get away from the windows": "流星雨來襲！請遠離窗戶", "It is raining money at %s": "%s天降鈔票", "Fireworks tonight at %s": "%s施放煙火",
	"Lava under %s!": "%s地底挖到岩漿！",
	"Explosion near %s": "%s附近發生爆炸", "Fire crews are on their way to %s": "消防隊正趕往%s", "First crews have reached %s": "第一批救援抵達%s",
	"Fire still burning at %s": "%s的火還在燒", "Fire is out at %s": "%s的火勢已撲滅", "%d people rescued at %s": "已在%2$s救出 %1$d 人",
	"Streets closed around %s": "%s周邊道路封閉", "Army moves in at %s": "軍隊進駐%s", "Works crews start repairs at %s": "工程隊開始搶修%s",
	"%s is open again": "%s恢復通行", "A building is being rebuilt at %s": "%s的大樓開始重建", "Air defence shot down a bomb over %s": "防空部隊在%s上空擊落炸彈",
	"The city is under heavy attack. Stay indoors": "全城遭受猛烈攻擊，請留在室內", "A rescue vehicle was hit at %s": "一輛救援車輛在%s被炸",
	"A rescue helicopter is on its way to %s": "救援直升機趕往%s，準備吊掛救人", "Everybody is safe at %s": "%s所有人都平安", "%d people have left hospital, fit as a fiddle": "已有 %d 人康復出院",
	"A half-built house was hit at %s: the builders start again": "%s蓋到一半的房子被炸了，工程隊重新來過", "Power is back at %s": "%s恢復供電", "A helicopter is down near %s": "直升機在%s附近墜毀", "Trains are running again": "鐵路恢復通車",
	"Central": "市中心", "Downtown": "商業區", "Old Town": "老街區", "Northside": "北區", "Southside": "南區", "Eastside": "東區", "Westside": "西區", "the Pier": "海上樂園", "the airport": "機場", "the countryside": "郊外", "the zoo": "動物園", "the aquarium": "海洋館", "the outlet village": "露天 outlet", "OCEAN WORLD": "海洋世界", "ISLAND OUTLET": "海島 outlet", "FOOD COURT": "美食街",
	"BOUNCY SHOES": "彈跳球鞋", "TOY ROCKET": "玩具火箭", "LITTLE CLOUD": "小雲朵童裝", "HILL AND TRAIL": "山徑戶外", "SUNNY HATS": "陽光帽子店", "BAG BARN": "包包穀倉", "PAN AND SPOON": "鍋碗瓢盆", "GUMDROP CANDY": "軟糖糖果屋", "the farms": "農場",
	"CITY ZOO": "城市動物園", "Elephants": "大象", "Giraffes and zebras": "長頸鹿和斑馬", "Lions": "獅子", "Hippos": "河馬", "Penguins": "企鵝", "Monkeys": "猴子", "Pandas": "貓熊", "Petting zoo": "可愛動物區", "Flamingos": "紅鶴",
}

static func t(s: String) -> String:
	return ZH.get(s, s) if zh else s

## The same with values filled in. Chinese may want them in another order: %1$d, %2$s.
static func f(s: String, v: Array) -> String:
	var o := t(s)
	if "$" in o:
		for i in v.size():
			o = o.replace("%%%d$d" % (i + 1), str(v[i])).replace("%%%d$s" % (i + 1), str(v[i]))
		return o
	return o % v

## Which part of town this is.
static func place(p: Vector3) -> String:
	if Park.within(p.x, p.z):
		return t("the Pier")
	if Land.AQUA.grow(8.0).has_point(Vector2(p.x, p.z)):
		return t("the aquarium")
	if Land.airport(p.x, p.z) < 10.0:
		return t("the airport")
	if Outlet.AREA.grow(4.0).has_point(Vector2(p.x, p.z)):
		return t("the outlet village")
	if Zoo.AREA.has_point(Vector2(p.x, p.z)):
		return t("the zoo")
	if Land.FARMS.has_point(Vector2(p.x, p.z)):
		return t("the farms")
	if maxf(absf(p.x), absf(p.z)) > City.EDGE + 40.0:
		return t("the countryside")
	if maxf(absf(p.x), absf(p.z)) < 50.0:
		return t("Central")
	if Vector2(p.x, p.z).distance_to(City.DOWNTOWN) < 75.0:
		return t("Downtown")
	if p.x < -City.BLOCK * 2.0 and absf(p.z) < City.BLOCK * 2.0:
		return t("Old Town")
	if absf(p.z) > absf(p.x):
		return t("Northside") if p.z < 0.0 else t("Southside")
	return t("Westside") if p.x < 0.0 else t("Eastside")
