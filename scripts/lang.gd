class_name Lang
## The words on the screen, in English and in Traditional Chinese. English is the key; what has no translation stays English.

static var zh := OS.get_locale_language() == "zh"

const ZH := {
	# giants (bestiary.gd) and things to throw
	"Pranks": "搞怪",
	"Monsters": "怪獸",
	"Volcano": "火山爆發",
	"The mountain wakes: lava, ash, and glowing stones that fly as far as the town.": "山裡的火山醒了：岩漿、火山灰，還有飛到城裡的火石。",
	"Bowling ball": "巨大保齡球",
	"Sixty tonnes, and it rolls the way you look.": "六十噸重，往你看的方向一路滾。",
	"Sun ray": "太空光束",
	"A ray from space walks along the street and cuts whatever it crosses.": "一道光從太空照下來，沿著街走，經過什麼就切什麼。",
	"Black hole": "黑洞彈",
	"Pulls in everything loose, whirls it round, and spits it out again.": "把鬆掉的東西全吸過去轉圈，再一口氣吐出來。",
	"Pebble": "小石子",
	"One window, at most.": "最多破一扇窗。",
	"Firecrackers": "鞭炮",
	"A lot of noise about nothing.": "很吵，但什麼都不會壞。",
	"Water balloon": "大水球",
	"Splash! Puts out fires as well.": "嘩啦！還能滅火。",
	"Bouncy balls": "彈力球",
	"Twenty-six of them, in all colours.": "二十六顆，什麼顏色都有。",
	"Cream pie": "奶油派",
	"Flies straight at what you point at.": "指哪裡就砸哪裡。",
	"Snow bomb": "下雪彈",
	"It snows on this one street. A snowman comes with it.": "只有這條街下雪，還附一個雪人。",
	"Giant pudding": "巨大布丁",
	"Falls, wobbles, smiles.": "掉下來，晃啊晃，還會笑。",
	"Squeaky hammer": "啾啾槌",
	"Everybody jumps, nothing breaks.": "大家都跳起來，什麼都不會壞。",
	"Big fan": "大電扇",
	"Blows away hats, bins and bicycles.": "吹走帽子、垃圾桶和腳踏車。",
	"Soap bubbles": "泡泡",
	"Some people go for a ride in them.": "有人會坐進泡泡飄起來。",
	"Reef King": "珊瑚王",
	"From the sea. A coral reef on two legs that spouts water.": "從海裡來。長了腳的珊瑚礁，會噴水柱。",
	"Lighthouse Crab": "燈塔巨蟹",
	"From the sea. Walks sideways, with a lighthouse on its back.": "從海裡來。橫著走，背上有一座燈塔。",
	"Ink Kraken": "墨汁章魚王",
	"From the sea. Eight arms and a lot of ink.": "從海裡來。八隻大腳和一大堆墨汁。",
	"Sky Manta": "飛天魟魚",
	"Leaps out of the sea and flies. The wind of its wings sweeps the streets.": "從海裡跳出來就飛走，翅膀的風掃過街道。",
	"Basalt Bear": "玄武岩熊",
	"The volcano erupts and throws it into the town.": "火山爆發，把牠噴進城裡。",
	"Walking Mountain": "會走路的山",
	"A hill at the edge of town stands up. When it stamps, everything jumps.": "城邊的小山站了起來，一跺腳大家都跳。",
	"Drill Mole": "鑽地鼴鼠",
	"From below. Dives under a house and comes up through it.": "從地底來。鑽到房子底下，再從裡面冒出來。",
	"From below. Four legs, and it spits burning rock.": "從地底來。四隻腳，會吐燒紅的石頭。",
	"From below. Its cousin, with a cold blue fire inside.": "從地底來。熔岩背的表親，肚子裡是藍色冷火。",
	"From below. In and out of the street, in great leaps.": "從地底來。在街上鑽進鑽出，一跳好遠。",
	"Thunder Trio": "雷雲三兄弟",
	"Out of a black cloud. Three heads: lightning, wind and hail.": "從烏雲裡來。三個頭：閃電、狂風和冰雹。",
	"Prism Star": "稜晶星主",
	"From space. An eye among crystals, with a violet ray.": "從太空來。水晶圍著一隻眼睛，會射紫色光線。",
	"Wind-up Rex": "發條暴龍",
	"By parcel post. A tin toy, far too big.": "包裹寄來的。一隻大過頭的鐵皮玩具。",
	"The sea is boiling off the coast: something huge is coming up": "岸邊的海水在翻滾：有個大傢伙要上來了",
	"The Reef King wades ashore at %s!": "珊瑚王從%s走上岸！",
	"The ground trembles all over the island": "整座島都在抖",
	"The volcano throws a giant bear of stone at %s!": "火山把一隻大石熊噴到%s！",
	"A hill at the edge of town has just moved": "城邊有座小山剛剛動了一下",
	"The hill at %s gets to its feet: it was a giant all along!": "%s的小山站起來了：原來牠一直是隻巨獸！",
	"The lighthouse off the coast is moving. Lighthouses do not move": "海上的燈塔在動。燈塔應該不會動吧",
	"A crab with a lighthouse on its back climbs ashore at %s!": "一隻背著燈塔的巨蟹從%s爬上岸！",
	"Ships report arms in the water. Very long ones": "船長回報：水裡有手，很長的手",
	"A giant kraken heaves itself ashore at %s!": "章魚王從%s爬上岸！",
	"A black cloud gathers over the town, and something in it is arguing": "城市上空聚了一大團烏雲，裡面好像有人在吵架",
	"A beast with three heads climbs down from a thundercloud at %s!": "三頭巨獸從烏雲裡爬下來，落在%s！",
	"A parcel as big as a house is falling from the sky. Nobody has ordered anything": "天上掉下一個像房子那麼大的包裹，沒有人訂東西啊",
	"Out of the parcel at %s comes a giant wind-up toy!": "%s的包裹打開了，走出一隻巨大的發條玩具！",
	"Something as wide as a football field is swimming towards the island": "有個像足球場那麼寬的東西游向島上",
	"A giant manta leaps out of the sea at %s and flies!": "巨大魟魚從%s跳出海面，飛起來了！",
	"An object from space is heading straight for the city": "太空來的東西正對著城市飛過來",
	"Crystals rise out of the crater at %s, and an eye opens between them!": "%s的大坑裡浮出水晶，中間睜開了一隻眼睛！",
	"The beast has had enough: it leaps from %s back into its warm volcano": "牠玩夠了：從%s一跳，跳回暖暖的火山裡",
	"The beast is tired: it lies down at %s and is a hill again": "牠累了：在%s躺下來，又變回一座小山",
	"The beast has had enough: its cloud picks it up at %s and drifts away": "牠玩夠了：烏雲到%s把牠接走，飄遠了",
	"The spring has run down at %s: balloons carry the big toy back to the toy shop": "發條在%s轉完了：一大串氣球把牠載回玩具店",
	"The manta has had enough: it glides from %s back into the sea": "魟魚玩夠了：從%s滑翔回海裡",
	"The Prism Star has seen enough of %s: it flies home and is a star again": "稜晶星主看夠了%s：牠飛回家，又變成一顆星星",
	"The volcano has woken up! Ash and glowing stones fly over the island": "火山醒了！火山灰和火石飛過整座島",
	"Three giants at a time are enough: send one of them home first": "一次三隻巨獸就夠多了：先送一隻回家吧",
	# menus, missions, the opening
	"Build my own town": "蓋我的城市", "Click a house to change it.   Drag: move   Right button: turn   Wheel: zoom": "點一棟房子來改。　拖曳 移動　右鍵 轉方向　滾輪 拉近拉遠", "Done: build it!": "完成，蓋起來！", "Copy the town's code": "複製城市代碼", "Copied: paste it to a friend": "複製好了，貼給朋友吧", "Paste a code": "貼上代碼", "That is not a town's code": "這不是城市代碼", "Everything as it was": "全部恢復原樣", "Leave it": "不改了", "Close": "關閉",
	"This one belongs to the middle of town": "這棟是市中心的招牌，不能改", "Firemen, police and doctors need this one": "消防隊、警察和醫生要用這棟，不能改", "This is a bank": "這棟是銀行，不能改", "Trees grow here": "這裡是小樹林", "Build a house": "蓋一棟房子", "Build it another way": "換一種蓋法", "%d storeys": "%d 層樓", "Plant trees instead": "改種樹", "As it was": "恢復原樣",
	"Concrete": "混凝土大樓", "Big panels": "預鑄板大樓", "Steel frame": "鋼骨大樓", "Glass tower": "玻璃帷幕大樓", "Old brick": "紅磚老屋", "Car park": "停車塔", "Give to a friend": "送給朋友", "The file is in your documents folder": "檔案在文件資料夾", "Open a friend's city": "打開朋友的城市", "This file is no city": "這不是城市檔案", "It is here now: City %s": "放進來了：城市 %s",
	"Photo": "拍照", "Replay": "重播", "Take a photo": "拍照", "Keep the last 20 seconds for replays": "保留最近 20 秒供重播", "As it is": "原色", "Bright": "鮮豔", "Old film": "老電影", "Black and white": "黑白", "Comic": "漫畫", "Look": "風格", "Take the picture": "拍下來",
	"Drag: look   Wheel: zoom   W A S D: move   Q E: tilt": "拖曳 看四周　滾輪 拉近拉遠　W A S D 移動　Q E 傾斜", "Last %d seconds": "最近 %d 秒", "Speed": "速度", "Save the film": "存成短片", "Saving...": "存檔中…", "Saved in your films folder": "短片存好了，在影片資料夾", "Saved in your pictures folder": "照片存好了，在圖片資料夾", "It could not be saved": "存不進去",
	"Menu": "選單", "Carry on": "繼續玩", "Play": "開始玩", "New city": "全新城市", "Missions": "任務", "My cities": "我的城市", "Settings": "設定", "Quit": "離開", "Paused": "暫停", "Back to the game": "回到遊戲", "Try again": "再試一次", "Back to my city": "回我的城市", "Wardrobe and prizes": "衣櫃和獎品", "Save and quit": "存檔並離開", "No, go back": "不要，回去", "Yes": "好",
	"Begin a new city? The old one is kept under My cities.": "要換一座全新的城市嗎？舊的會留在「我的城市」。", "Back": "返回", "Next": "下一關", "All missions": "全部任務", "Look around here": "留在這裡看看", "Done!": "完成！", "Not quite": "差一點點", "Best so far!": "新紀錄！", "Three stars: %s or less": "三顆星：%s 以內", "%d shots": "%d 發", "New: %s": "解鎖：%s", "Shots": "已用",
	"You have %d stars": "你有 %d 顆星", "among the weapons": "在武器列裡", "every digger you call": "叫來的挖土機都是", "Red cap and satchel": "紅帽子和背包", "%s: win stars in the missions first": "%s：先去任務拿星星",
	"The game saves your city by itself. Here you can put some aside.": "城市會自動存檔。這裡可以另外收藏幾座。", "Put this city aside": "收藏這座城市", "The city before": "上一座城市", "City %s": "城市 %s", "This file is broken": "這個檔案壞掉了", "Delete": "刪除", "Delete this city for good?": "確定刪除這座城市？刪了就拿不回來。", "Nothing put aside yet": "還沒有收藏的城市",
	"Sound effects": "音效", "Music": "音樂", "Camera shake": "鏡頭晃動", "Picture": "畫質", "Fast": "順暢", "Normal": "標準", "Finest": "最細緻", "Full screen": "全螢幕", "On": "開", "Off": "關", "Show the opening again": "重看開場",
	"Builder's clothes": "工程師裝", "Confetti bomb": "彩紙炸彈", "Duck raincoat": "小鴨雨衣", "Giant rubber duck": "巨大黃色小鴨", "Golden digger": "黃金挖土機", "Space suit": "太空裝", "Hero cape": "英雄披風", "Golden everything": "黃金套裝", "Flatbed lorry": "平板卡車",
	"Breaks nothing. Everybody dances.": "什麼都不會壞，大家一起跳舞。", "Falls, bounces, squeaks. Floats too.": "掉下來會彈、會叫，還會浮在水上。",
	"Knock, knock, metro": "敲敲門，捷運", "Blow a hole down to the metro tunnel": "炸出一個洞，挖到捷運隧道", "The bunker buster digs deepest. The tunnel runs under the wide street.": "鑽地彈挖得最深，隧道就在大馬路正下方。",
	"Four fountains": "四座大噴泉", "Burst water pipes until four fountains spout": "炸破水管，變出四座噴泉", "The water pipes lie under the streets that run east and west.": "水管埋在東西向的馬路底下。",
	"Water fight": "水球大戰", "Soak ten people with water balloons": "用水球丟溼十個人", "Left button throws. Aim a little above their heads.": "滑鼠左鍵丟水球，瞄準頭頂上面一點點。",
	"Treasure hunt": "挖寶高手", "Dig up three treasure chests with the digger": "開挖土機挖出三個寶箱", "Drive up to a cross, then hold the left button. Dig deeper at the same spot.": "開到紅叉叉前面，按住滑鼠左鍵，在同一個地方一直往下挖。",
	"Lights out": "全區停電", "Put half the city in the dark": "讓半座城市變暗", "All the electricity comes in from the west, through one cable under the middle street.": "整座城市的電都從西邊來，走中間那條馬路底下的一條電纜。",
	"Ring rally": "空中穿圈圈", "Fly the Skylark through all ten rings": "開雲雀號穿過十個圈圈", "Space climbs, Shift sinks. The arrow shows the next ring.": "空白鍵上升，Shift 下降，箭頭指向下一個圈圈。",
	"Make way!": "救護車快讓路", "Bring two patients to hospital": "把兩位病人送到醫院", "Follow the arrow. Stop inside the ring. Q is the siren.": "跟著箭頭開，停在圈圈裡。Q 是警笛。",
	"The tall one": "最高的那棟", "Bring down the nine-storey tower": "拆掉九層樓的大樓", "Dynamite low down, all along one side, then F: it falls that way.": "把炸藥放在樓下同一側，再按 F，大樓就往那邊倒。",
	"Mend the bridge": "十分鐘修好橋", "Three spans are missing: bring three girders within ten minutes": "橋斷了三截：十分鐘內運來三根大鋼梁", "Load at the works yard, unload at the bridge. The arrow shows the way.": "在工務局裝鋼梁，到橋邊卸下來，跟著箭頭開。",
	"Careful, neighbours!": "小心鄰居", "Pull down the marked house and leave the others whole": "只拆做記號的那棟，別的房子不能壞", "A few charges on the marked house. Two scratched neighbours are allowed.": "在那棟房子上放幾個炸藥就好，最多只能弄壞兩棟鄰居。",
	"To the hot rock": "挖到岩漿", "Dig until you reach the lava": "一直挖，挖到岩漿為止", "Always into the same hole, again and again.": "一直炸同一個洞。",
	"Who sleeps down there?": "誰在地底睡覺", "Wake the beast and send it home again": "叫醒巨獸，再把牠趕回家", "Crows circle over its lair. Dig there; the army helps.": "烏鴉會在牠的巢穴上面繞圈。往下挖，軍隊會來幫忙。",
	"Treasure!": "挖到寶藏了！", "Aboard! Now to hospital": "上車了！快去醫院", "In good hands": "交給醫生，沒事了", "Girder loaded: to the bridge!": "鋼梁裝好了，開去橋邊！", "Up it goes!": "吊上去囉！",
	"Esc: skip": "Esc 跳過", "Good morning! This city is yours.": "早安！這座城市是你的。", "Click the street: drop a bomb!": "點一下馬路，丟一顆炸彈！", "Aim at the street and press A: drop a bomb!": "對準馬路按 A，丟一顆炸彈！", "BOOM! Look at the pipes and cables down there.": "轟！看，底下有水管和電纜。",
	"Something rumbles even deeper. Again, with the bunker buster!": "更深的地方有聲音。再來一顆鑽地彈！", "Nearly there. Once more into the same hole!": "快到了，同一個洞再來一顆！", "The metro! It really runs under the whole city.": "是捷運！真的在城市底下開來開去。",
	"Here they come: fire engines, ambulances, police.": "消防車、救護車、警車都趕來了。", "Nobody is left behind. Later the builders come and mend it all.": "每個人都會被救出來，等一下工程隊會把一切修好。", "Now it is your turn! P: walk around as the kid. Esc: missions and settings.": "換你了！按 P 變成小朋友下去走走，按 Esc 有任務和設定。",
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
