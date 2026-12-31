# 素材來源（PROVENANCE）

每個進遊戲的素材檔都記在這裡：誰做的、模型、授權、提示詞。這個檔由 `tools/sfx/import_sfx.py` 產生音效段；其他段手動維護。

## 程式產生（沒有素材檔）

| 內容 | 做法 | 授權 |
|---|---|---|
| 大樓、吊車、小鎮、車、樹、雲、TNT 的模型與顏色 | GDScript 程序化建模（`scripts/mesh_util.gd`、`structure.gd`、`crane.gd`、`town.gd`） | 本專案自有 |
| 路口原型：可挖的地面、地鐵、水管、街道、遠景大樓、碎石煙塵 | GDScript 與 shader 程序化（`scripts/dig_terrain.gd`、`subway.gd`、`water_main.gd`、`blast_fx.gd`、`crossing.gd`、`soil／pool／facade.gdshader`） | 本專案自有 |
| `media/crossing/target_A、B`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 1007） | Apache-2.0（模型）；輸出為本專案自有 |
| `media/crossing/target_district.jpg`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 1011） | Apache-2.0（模型）；輸出為本專案自有 |
| `media/crossing/target_island.jpg`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 1616） | Apache-2.0（模型）；輸出為本專案自有 |
| `media/crossing/target_park.jpg`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 2323） | Apache-2.0（模型）；輸出為本專案自有 |
| `media/crossing/target_beast.jpg`、`target_swarm.jpg`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 4201、4301） | Apache-2.0（模型）；輸出為本專案自有 | 提示詞：低多邊形城市裡的岩石巨獸與戰車；黑色與青綠色的外星生物爬上大樓、軍隊防守 |
| `media/crossing/target_rescue.jpg`（只當畫面目標參考，遊戲裡沒用到） | Z-Image-Turbo（本機，AI 工作室 gen-batch.py，seed 2424） | Apache-2.0（模型）；輸出為本專案自有 |
| 地面格線 | shader（`scripts/ground.gdshader`） | 本專案自有 |
| 煙塵、碎屑、爆炸光 | CPUParticles3D／程式 | 本專案自有 |

## 音效（assets/sfx/）

全部在本機生成，沒有使用第三方錄音。

| 檔案 | 模型／工具 | 授權 | 提示詞或來源 |
|---|---|---|---|
| ball_hit_concrete_1.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A huge iron wrecking ball slams into a concrete wall: one deep heavy thud with a sharp crack of breaking concrete, close up, no music. |
| ball_hit_concrete_2.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A massive steel wrecking ball smashes through a brick and concrete wall, heavy booming impact and crumbling masonry, close up. |
| concrete_break_1.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A concrete slab cracks and breaks apart into chunks, sharp crunchy cracking, outdoors. |
| debris_fall_1.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Concrete rubble and small chunks fall and clatter onto pavement, rattling debris, outdoors. |
| concrete_break_2.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A wall section snaps and crumbles, concrete chunks breaking off with a dry crunch. |
| debris_fall_2.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Pieces of broken masonry tumble and bounce on asphalt, scattered clattering debris. |
| concrete_break_3.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Concrete column cracking and shattering under load, short loud crack and grinding. |
| debris_fall_3.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A heavy block of concrete drops onto the ground with a dull thump, then small debris rattles. |
| collapse_rumble_1.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A multi-storey building collapses: a long deep rumbling roar of crashing concrete floors, cracking, and falling debris, distant city outdoors. |
| explosion_1.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A demolition charge explodes: a sharp powerful blast with a deep boom and debris, outdoors, short echo. |
| glass_shatter_1.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | An office window shatters, glass breaking and tinkling shards falling. |
| collapse_rumble_2.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Building demolition collapse, thunderous rumble of tons of concrete falling, floors pancaking, dust and debris. |
| explosion_2.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Loud dynamite explosion at a construction site, punchy bang with rumbling tail and falling gravel. |
| glass_shatter_2.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Several glass windows break at once, crash of glass and scattering shards. |
| heavy_whoosh.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A heavy iron ball swings past fast, a low deep whoosh of air. |
| cable_creak.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A thick steel crane cable creaks and groans under the weight of a swinging heavy ball, metallic strain. |
| ball_drop_ground.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A very heavy iron ball drops onto asphalt, deep thud that shakes the ground, a little gravel. |
| fuse_burning.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A dynamite fuse burning: a crackling sparkling hiss, close up. |
| crane_diesel_idle.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A large construction crane diesel engine idling steadily, low rumbling motor hum, constant, no other sounds. |
| ambience_wind_loop.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | wind, open field, seamless 12 s loop |
| lamp_on_1.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | a heavy wall light switch clunk（seed 1） |
| lamp_on_2.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | a heavy wall light switch clunk（seed 2） |
| water_jet_loop.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | burst water main, powerful water jet spraying |
| train_pass.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | train passing |
| water_splash_1.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | big water splash, heavy object falls into water |
| water_splash_2.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | big water splash, heavy object falls into water |
| car_horn_1.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | car_horn/honk |
| car_horn_2.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | car_horn/honk |
| tyre_screech.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | tyres/screech |
| scream_1.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | scream/person |
| scream_2.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | scream/person |
| city_street.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | city/street |
| power_down.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | switch/industrial |
| wood_crack.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | twigs/snap |
| spark_zap_1.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A torn live power cable short-circuits: one sharp loud electric spark crack followed by crackling electrical arcing, close up, dry, no music. |
| door_chime.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | note/fm_bell |
| heli_loop.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | helicopter, loop |
| truck_beep.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | truck reversing beep |
| rocket.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | rocket launch |
| jet_pass.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | jet passing |
| ui_click.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | ui click |
| fire_loop.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | fire, loop |
| jackhammer.ogg | earshot（程序化音效，本機） | earshot 輸出可商用、免標示 | jackhammer |
| siren_fire.ogg | 程式合成（numpy，本機） | 本專案自有 | 消防車警笛，循環 |
| siren_police.ogg | 程式合成（numpy，本機） | 本專案自有 | 警車警笛，循環 |
| siren_ambulance.ogg | 程式合成（numpy，本機） | 本專案自有 | 救護車警笛，循環 |
| beast_roar.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A gigantic monster roars, extremely deep and powerful growling bellow echoing through a city, long decay. |
| beast_step.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | One huge heavy footstep of a giant monster, deep low thud with ground shaking and small rubble rattling. |
| alien_screech.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A short high pitched alien insect creature screech with clicking chitters. |
| rats_loop.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Hundreds of rats squeaking and scurrying over a street, continuous, close. |
| alarm_loop.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | An air raid siren wailing over a city, steady rising and falling tone, distant, outdoors. |
| tank_shot.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A single tank cannon shot, sharp loud blast outdoors with a short echo. |
| machine_gun.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A burst of heavy machine gun fire outdoors, about ten rounds. |
| crows.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A flock of crows cawing high in the sky, several birds, outdoors. |
| dog_bark.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A friendly small dog barks twice in a park. |
| firework.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A firework rocket whistles up and bursts with a crackle in the night sky. |
| cow_moo.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A single cow moos once in a meadow, calm and clear, close, outdoors. |
| sheep_baa.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A single sheep bleats once, clear and close, outdoors on a farm. |
| pig_oink.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A pig grunts and oinks a few times, close, on a farm. |
| horse_neigh.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A horse neighs once, clear, outdoors. |
| rooster.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A rooster crows once at dawn on a quiet farm. |
| elephant.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | An elephant trumpets once, loud and joyful, outdoors. |
| lion_roar.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A lion roars once, deep and powerful, outdoors in a zoo. |
| monkeys.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | Several monkeys chatter and hoot excitedly in a zoo. |
| tractor_loop.ogg | MOSS-SoundEffect v2.0（本機，AI 工作室 gen-sfx.py） | Apache-2.0（模型）；輸出為本專案自有 | A farm tractor diesel engine chugging steadily at constant speed, close, continuous, no other sounds. |
| balloon_pop.ogg、boing.ogg、sparkle.ogg | earshot（本機程式合成，不用模型） | 本專案自有 | 水球破掉、彈簧、調皮成就的叮噹聲 |
| raspberry.ogg、hover_loop.ogg | 自己寫的 Python 波形合成 | 本專案自有 | 放屁坐墊、飛天車的電動嗡鳴 |

## 音樂（assets/music/）

全部在本機生成，沒有使用第三方錄音。結尾淡入開頭做成無縫循環，-18 LUFS。

| 檔案 | 模型／工具 | 授權 | 提示詞 |
|---|---|---|---|
| sandbox_loop.ogg | ACE-Step 1.5 turbo（本機，AI 工作室 gen-music-best.py，seed 4101） | MIT（模型）；輸出為本專案自有 | playful lo-fi city groove, warm electric piano, soft marimba, round bass, light drums with shaker, 96 BPM, G major, instrumental |
| action_loop.ogg | ACE-Step 1.5 turbo（本機，AI 工作室 gen-music-best.py，seed 4202） | MIT（模型）；輸出為本專案自有 | playful action music, driving drums, staccato low strings, brass stabs, tuba, xylophone runs, 132 BPM, D minor, instrumental |
| menu.ogg | ACE-Step 1.5 turbo（本機，AI 工作室 gen-music-best.py，seed 4302） | MIT（模型）；輸出為本專案自有 | gentle title music, soft marimba and electric piano, brushed drums, upright bass, 84 BPM, G major, instrumental |
