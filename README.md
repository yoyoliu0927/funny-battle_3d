

Uploading 天選之雞_宣傳短片_30s.mp4…

<div align="center">

<a href="readme_images/promo.mp4"><img src="readme_images/promo_poster.jpg" alt="宣傳短片：丟一片香蕉皮，工人就滑進冰洞（點圖看影片）" width="720"></a><br>
<sub>▶ 點圖看 30 秒宣傳短片（有聲音，影片檔約 8.6 MB）</sub>

# 天選之雞｜家豪的大冒險
### God Chose Chicken

**一隻不會飛的雞，要去看看更好的地方。**<br>
你是神。你不能下場，只能在天上丟飼料、香蕉皮和巨石，偷偷改變牠的命運。

[![在 itch.io 遊玩](https://img.shields.io/badge/itch.io-立即遊玩-FA5C5C?style=for-the-badge&logo=itchdotio&logoColor=white)](https://cdytim630.itch.io/god-chose-chicken)

![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478CBF?logo=godotengine&logoColor=white)
![Platform: Web (HTML5)](https://img.shields.io/badge/platform-Web%20(HTML5)-E34F26?logo=html5&logoColor=white)
![Status: Beta](https://img.shields.io/badge/status-Beta-orange)
![Language: 繁體中文](https://img.shields.io/badge/language-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-blue)
![Code: MIT](https://img.shields.io/badge/code-MIT-green)
![Assets: CC BY 4.0](https://img.shields.io/badge/original%20assets-CC%20BY%204.0-lightgrey)

</div>

> **English summary** — *God Chose Chicken* is a single-player 3D comedy puzzle game made with Godot 4.7 for the web.
> You play a god who cannot fight, only drop miracles (feed, banana peels, boulders…) from the sky while a
> chicken who cannot fly sets out to find a better place. Five islands, 19 stages, 57 stars.
> [Play it in your browser on itch.io.](https://cdytim630.itch.io/god-chose-chicken) The game is in Traditional Chinese only.

## 目錄

- [標籤](#標籤)
- [故事](#故事)
- [截圖](#截圖)
- [怎麼玩](#怎麼玩)
- [操作方式](#操作方式)
- [五座島與 19 個小關](#五座島與-19-個小關)
- [畫質設定](#畫質設定)
- [從原始碼執行](#從原始碼執行)
- [專案結構](#專案結構)
- [更新紀錄](#更新紀錄)
- [回報問題](#回報問題)
- [製作團隊](#製作團隊)
- [授權](#授權)
- [製作名單與第三方素材](#製作名單與第三方素材)

## 標籤

| 項目 | 內容 |
|---|---|
| 類型 | 解謎（Puzzle）、喜劇（Comedy） |
| itch.io 標籤 | `3D` `Comedy` |
| 平台 | 網頁（HTML5），桌上型電腦瀏覽器 |
| 輸入 | 鍵盤＋滑鼠 |
| 人數 | 單人 |
| 語言 | 繁體中文 |
| 引擎 | Godot 4.7（GL Compatibility 渲染器） |
| 單局時間 | 每個小關幾分鐘 |
| 狀態 | Beta：所有大關、小關都開放，可以照任何順序玩 |
| 關鍵字 | 3D · 卡通低多邊形 · 神明視角 · 場地解謎 · 事先佈局 · 肢體喜劇 · 公雞 |
| 建議的 GitHub Topics | `godot` `godot4` `gdscript` `3d` `puzzle-game` `comedy` `html5-game` `web-game` `itch-io` `traditional-chinese` |

## 故事

家豪是一隻不會飛的雞。

某天夜裡，神在夢裡選中了牠：「你是天選之雞。」

神就是你。你不能親自下場，只能從天上看著，在對的地方、對的時間降下神蹟。
家豪醒來後會自己動手，也會挨打，搞不好還會被端上桌；牠要走很遠，去找「嘉欣」。

這個遊戲想給的感覺只有一個：**「這場是我偷偷扳回來的。」**

## 截圖

<table>
  <tr>
    <td width="50%"><img src="readme_images/world-map.jpg" alt="世界地圖：北方諸國與南方島嶼"><br><sub>世界地圖：中間是家豪的農莊，北方諸國、南方島嶼各有大關。</sub></td>
    <td width="50%"><img src="readme_images/ice-puzzle.jpg" alt="冰羽踏雪：把香蕉皮丟在紅線上"><br><sub>冰羽踏雪：把香蕉皮丟在紅線上，決定工人往哪裡滑。</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="readme_images/fort.jpg" alt="人類要塞選關畫面"><br><sub>人類要塞：用大砲把家豪射進要塞。</sub></td>
    <td width="50%"><img src="readme_images/heaven.jpg" alt="丹穴山海選關畫面"><br><sub>丹穴山海：山海經裡的神獸，誰先到算誰的。</sub></td>
  </tr>
</table>

## 怎麼玩

**一個小關的節奏：**

1. **觀察**：先看守衛怎麼巡邏、工人走哪條紅線、這關的目標是什麼。
2. **準備**：家豪原地待命，你可以自由飄移、換角度看場地，把飼料、香蕉皮、巨石放在你覺得對的地方。
3. **開始**：按 `Enter`，家豪會自己行動。
4. **出手或看戲**：有些大關開打後還能補一手，有些只能看。
5. **重試**：按 `R`，一鍵把場地和佈置重置到起點，改一個變因再試一次。每個小關最多 3 顆星。

**神蹟（道具）：**

| 神蹟 | 效果 |
|---|---|
| 飼料 | 家豪會跑去吃：可以帶路、拖時間，吃完還會回一點血。 |
| 香蕉皮 | 踩到的人會滑倒。家豪自己也會踩到。 |
| 巨石 | 放在斜坡上會自己滾下去，撞倒沿路的人和東西。 |
| 各大關的專屬道具 | 例如森林的水桶、鳥叫、引路點，霧山楓燃的鞭炮。 |

**北方和南方，玩法不一樣：**

- **北方諸國（冰羽踏雪、丹穴山海）**：家豪沒有血量，不會動手。靠地形、機關、道具的位置和時機把人「整倒」，例如冰面、冰洞、畫門和神獸。
- **南方島嶼（駁大莖森、霧山楓燃、人類要塞）**：家豪有愛心血量，會自己出手打。你用飼料和香蕉皮牽著牠走，看敵人的動向，再配合森林、火、水和要塞的機關補一手。

**第一次玩：**

1. 用鍵盤和滑鼠，打開 [itch.io 頁面](https://cdytim630.itch.io/god-chose-chicken)，按「Run game」。
2. 在標題畫面按空白鍵。
3. 到了農莊，按 `M` 開世界地圖，用方向鍵選島，按 `Enter` 登陸。
4. 建議的順序：冰羽踏雪 → 駁大莖森 → 霧山楓燃 → 人類要塞 → 丹穴山海。

農莊裡除了選關，還能釣魚、翻冒險手帳、幫家豪換衣服。

## 操作方式

| 按鍵 | 功能 |
|---|---|
| `W` `A` `S` `D` | 神在場上飄移 |
| 滑鼠移動 | 轉動視角 |
| `空白鍵` ／ `Shift` | 上升 ／ 下降 |
| 數字鍵 ／ 滑鼠滾輪 | 切換道具 |
| 滑鼠左鍵 | 使用道具（落在準心的位置） |
| `Enter` | 開始戰局 |
| `R` | 重試這一關 |
| `M` | 回世界地圖 |
| `H` | 看這一關的提示（冰羽踏雪、丹穴山海） |
| `P` ／ `Esc` | 暫停選單（可以調畫質） |
| 世界地圖：方向鍵、`Enter`、`B`、`V` | 選島、登陸、衣櫃、開關聲音 |

瀏覽器如果放開了游標，點一下遊戲畫面就會重新鎖定。

## 五座島與 19 個小關

| 大關 | 區域 | 小關 | 主題 |
|---|---|---|---|
| **冰羽踏雪** | 北方 | 雪人與冰洞、守衛、薄冰、排隊、尖峰時刻、全員泡湯（6） | 救出被關起來的企鵝。人在冰上會滑，雞不會。 |
| **駁大莖森** | 南方 | 伐木場、煙圈、狼外婆的木屋（3） | 別讓森林被砍光、燒光。先引開伐木工，再救火，最後趁狼外婆轉頭，把家豪送進木屋。 |
| **霧山楓燃** | 南方 | 南岸、北岸、高原（3） | 一座秋天的油畫小島：鞭炮、睡覺的守衛、滾下山坡的巨石。 |
| **人類要塞** | 南方 | 偷襲！、蹦！飛鴨飛鴨、三座炮塔、指揮官的院子（4） | 用大砲把家豪射進要塞：拿下炮塔、打倒指揮官。 |
| **丹穴山海** | 北方 | 雲階、山海迴廊、天門（3） | 山上的神獸不偏心，誰先到算誰的。滑進一幅畫，會從另一幅畫出來。 |

## 畫質設定

遊戲會依電腦效能自動選畫質。想自己調的話，按 `P` 開選單，選「畫質」：

| 畫質 | 說明 |
|---|---|
| 低 | 沒有影子、光暈和抗鋸齒，3D 解析度較低 |
| 中 | 一般解析度和光暈，沒有影子 |
| 高 | 有太陽影子，3D 解析度針對網頁調整 |
| 最高 | 螢幕解析度全開、影子更細、有抗鋸齒（只能手動選） |
| 自動 | 在高、中、低之間依 FPS 自動調整（預設） |

## 從原始碼執行

**需求：** [Godot 4.7](https://godotengine.org/download)（標準版，不需要 .NET）。

```bash
git clone https://github.com/yoyoliu0927/funny-battle_3d.git
```

```bash
cd funny-battle_3d
```

1. 用 Godot 打開 `project.godot`，按 `F5` 執行（主場景是 `scenes/intro.tscn`）。
2. 開發版裡沒解鎖的小關也可以直接進去。

**冒煙測試**（開 PR 前跑一次，要看到 `SMOKE: ALL PASS`）：

```bash
Godot --headless --path . -s res://tools/smoke_test.gd
```

只測某個大關（名字是 `levels/` 底下的資料夾名，例如 `ice`、`forest`、`fort`、`heaven`、`liuchiyu`）：

```bash
Godot --headless --path . -s res://tools/smoke_test.gd -- --chapter=ice
```

**匯出網頁版：** 要先在 Godot 裝好同版本的匯出範本，專案已經有「Web」匯出設定（不使用執行緒，itch.io 不需要開 SharedArrayBuffer）。

```bash
mkdir -p build/web && touch build/.gdignore
```

```bash
Godot --headless --path . --export-release "Web" build/web/index.html
```

本機測試：`python3 -m http.server 8060 --directory build/web`，用瀏覽器開 `http://localhost:8060`。
上傳 itch.io 時把 `build/web/` 裡的檔案壓成 zip（`index.html` 要在最上層）。更多細節見 [`docs/開發守則.md`](docs/開發守則.md)。

## 專案結構

```
levels/<大關>/       每個大關一個資料夾：chapter.gd（名稱與小關清單）、stage_N/（小關）、items/（專屬道具）、assets/（素材與 CREDITS.txt）
  ice/  forest/  liuchiyu/  fort/  heaven/   冰羽踏雪、駁大莖森、霧山楓燃、人類要塞、丹穴山海
  _template/                                 新大關的範本
scripts/             共用程式：戰局引擎（battle/）、道具庫（items/）、場地（world/）、介面（ui/）、主島農莊（hub/）
scenes/              共用場景：開場、選關地圖、商店、小關基底
shaders/             共用的卡通著色器
assets/              共用素材：字型、音樂、農場與自然模型、貼圖
tools/               冒煙測試、錄製教學與著色器預熱檔、新增大關的腳本
docs/                世界觀與開發守則
readme_images/       README 用的截圖和宣傳短片（有 .gdignore，Godot 不會匯入）
```

這個專案由四個人分頭做五個大關，所以**共用的程式和素材（`scripts/`、`scenes/`、`shaders/`、`assets/`、`tools/`）盡量不動，各自只改自己的 `levels/<名字>/`**。
詳細規則在 [`docs/開發守則.md`](docs/開發守則.md)，給 AI 助手看的版本在 [`AGENTS.md`](AGENTS.md)。

## 更新紀錄

網頁版（itch.io）的更新：

- **2026-11-28**　網頁版啟動和世界地圖載入更快；更新標題畫面音樂；調整人類要塞的教學關；每個大關的第一關，從選關地圖進入時會播放開場動畫。
- **2026-11-27**　新增每個大關的開場與結尾動畫；通關一個大關後會接著播下一段劇情。
- **2026-11-26**　新增自動調整畫質和「最高」畫質，改善部分關卡第一次載入的體驗。

## 回報問題

遊戲還在 Beta，歡迎回報。請到 [itch.io 的留言區](https://cdytim630.itch.io/god-chose-chicken#comments)或本專案的 Issues 留言，並附上：

1. 哪個大關、哪個小關
2. 使用的瀏覽器（和版本）
3. 重現的步驟

## 製作團隊

這是四位同學在「遊戲設計」課程中一起做的小組作品。

| 成員 | 主要負責（依提交紀錄整理） |
|---|---|
| **CdyTim** | 主島農莊與世界地圖、標題與劇情動畫、新手教學、商店與衣櫃、冰羽踏雪、丹穴山海、森林場景美術、網頁版發佈與效能 |
| **yujuan** | 人類要塞、戰局共用介面與視角 |
| **Chi-Yu Liu（劉起佑）** | 第一版原型與共用 template、霧山楓燃 |
| **HippoInWindow20** | 駁大莖森的初版與機制 |

<!-- TODO（維護者）：分工是依 git 提交紀錄推測的，請組員確認；要放真名或個人連結的話在這張表補上。 -->

## 授權

| 內容 | 授權 |
|---|---|
| **程式碼**（GDScript、`.gdshader` 著色器、`tools/` 腳本） | [MIT License](LICENSE)，著作權屬於四位作者 |
| **團隊自製的美術與設計**（用 Blender 腳本建的模型、程式繪製的貼圖、山海異獸紋章線稿、關卡設計與文字） | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)，轉用時請標明「天選之雞｜家豪的大冒險」的製作團隊 |
| **第三方素材**（模型、貼圖、字型、音樂） | 各自保留原本的授權，見下方[製作名單](#製作名單與第三方素材) |
| **AI 生成的表情圖** | 生成工具產出物的著作權狀態不明確，只隨本遊戲提供，不另外授權再利用 |

<!-- TODO（維護者）：上面的授權是建議的預設值（程式碼 MIT、自製素材 CC BY 4.0），公開前請四位作者確認；
     若美術不想開放再利用，把第二列改成「保留所有權利（All rights reserved）」即可。 -->

## 製作名單與第三方素材

> 每個資料夾裡也有一份 `CREDITS.txt` 記錄完整來源：
> [`assets/`](assets/audio/CREDITS.txt)（[音樂](assets/audio/CREDITS.txt)、[字型](assets/fonts/CREDITS.txt)、[貼圖](assets/textures/CREDITS.txt)、[模型](assets/nature/CREDITS.txt)）、
> [`levels/ice`](levels/ice/assets/CREDITS.txt)、[`levels/forest`](levels/forest/assets/CREDITS.txt)、[`levels/liuchiyu`](levels/liuchiyu/assets/CREDITS.txt)、
> [`levels/fort`](levels/fort/assets/CREDITS.txt)、[`levels/heaven`](levels/heaven/assets/CREDITS.txt)。
> 其中部分素材只存在於原始碼，沒有打包進網頁版。

### 引擎與工具

- [Godot Engine](https://godotengine.org) 4.7，MIT License。Copyright © 2014-present Godot Engine contributors. Copyright © 2007-2014 Juan Linietsky, Ariel Manzur.
- [Blender](https://www.blender.org) 4.5：自製模型與貼圖都用 Blender 腳本產生。

### 音樂

- **〈Porch Swing Days - faster〉**，Kevin MacLeod（[incompetech.com](https://incompetech.com)）：主島農莊、世界地圖、主題島的背景音樂，宣傳短片也用這首。
  Licensed under Creative Commons: By Attribution 4.0 License — <http://creativecommons.org/licenses/by/4.0/>
  （檔案已轉成 Ogg Vorbis、剪掉結尾靜音並設成循環）
- **〈First Light Particles〉**，Yoiyami（[OpenGameArt](https://opengameart.org/node/182244)），CC0：標題畫面的音樂。
- 各大關的關卡配樂、音效和結局音樂，是用程式即時合成的（沒有音檔），自製。

### 3D 模型

| 素材 | 作者 | 授權 | 用在哪裡 |
|---|---|---|---|
| [Farm Buildings](https://poly.pizza)、Ultimate Nature、[Ultimate Modular Men](https://quaternius.com/packs/ultimatemodularcharacters.html) | [Quaternius](https://quaternius.com) | CC0 | 主島農莊、自然景物、農夫 |
| [Medieval Village MegaKit](https://quaternius.com/packs/medievalvillagemegakit.html) | Quaternius | CC0 | 霧山楓燃 |
| [Holiday Kit](https://kenney.nl/assets/holiday-kit)、[Survival Kit](https://kenney.nl/assets/survival-kit)、[Platformer Kit](https://kenney.nl/assets/platformer-kit)、[Cube Pets](https://kenney.nl/assets/cube-pets)、[Mini Characters](https://kenney.nl/assets/mini-characters) | [Kenney](https://kenney.nl) | CC0 | 冰羽踏雪（樹、營地、企鵝、工人與守衛）、駁大莖森 |
| [Castle Kit](https://kenney.nl/assets/castle-kit)、[Pirate Kit](https://kenney.nl/assets/pirate-kit)、[Tower Defense Kit](https://kenney.nl/assets/tower-defense-kit) | Kenney | CC0 | 人類要塞、選關地圖上的森林島 |
| [Fantasy Town Kit](https://kenney.nl/assets/fantasy-town-kit)、[Graveyard Kit](https://kenney.nl/assets/graveyard-kit) | Kenney | CC0 | 霧山楓燃 |
| [Halloween Bits](https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0) | [Kay Lousberg（KayKit）](https://www.kaylousberg.com) | CC0 | 霧山楓燃 |
| [PSX First Person Arms](https://drillimpact.itch.io/psx-first-person-arms-free) | Drillimpact | CC0 | 霧山楓燃的「神之手」（目前沒有啟用） |
| [Poly Haven](https://polyhaven.com) 的石頭、樹墩、灌木、木桶等模型 | Poly Haven 與其貢獻者 | CC0 | 霧山楓燃 |

### 貼圖與天空

- [Poly Haven](https://polyhaven.com)，CC0：`lichen_rock`、`gravelly_sand`、`grass_ground`、`forest_ground_04`（共用地面）；
  `monastery_stone_floor`、`forrest_ground_01`、`brown_mud_leaves_01`、`rocky_terrain_02`、`weathered_brown_planks`、`red_slate_roof_tiles_01`、`bark_brown_02`、天空 `meadow_2`（霧山楓燃）。

### 字型

- **jf open 粉圓 2.1**，[justfont](https://github.com/justfont/open-huninn-font)，SIL Open Font License 1.1：全遊戲介面字型。
- **Noto Sans Symbols 2**，[The Noto Project Authors](https://github.com/notofonts/symbols)，SIL Open Font License 1.1：備用符號字型。
- 授權全文見 [`assets/fonts/OFL-LICENSE.txt`](assets/fonts/OFL-LICENSE.txt)。

### 自製

- **模型**：冰雪島的雪人、企鵝籠、冰洞、浮冰、燈塔等地標，森林的木屋、樹木、蘑菇、小紅帽，丹穴山的畫門、陸吾、香爐、南天門、仙鶴等，全部用 Blender 4.5 腳本建模。
- **貼圖與紋章**：冰面裂紋、雪地、海面波浪等貼圖，以及山海轉盤上十二個異獸的紋章，都是用程式繪製。
- **著色器**：卡通著色、冰面、海面、雲、水墨遠山等。
- **介面**：道具圖示（用遊戲內的道具模型拍出來）、手帳風格的介面、標題與選關畫面。
- **劇情與關卡設計**：全部自己設計。
- **宣傳短片**：用遊戲裡錄下來的真實畫面，加上手帳風格的動畫剪成（30 秒）。README 裡的版本是壓縮過的 960×540、30 fps。

### AI 使用聲明

- **圖片**：冰羽踏雪裡工人的表情貼圖（凍僵、暈、嚇到），以及由其中一張裁出來的家豪眼睛，是用 OpenAI 的圖片生成工具（Codex）產生，再做裁切與上色。itch.io 頁面已標示「AI Assisted：Graphics」。
- **程式**：開發過程大量使用 [Claude Code](https://claude.com/claude-code)（Anthropic）協助撰寫與整理程式碼，提交紀錄裡有 `Co-Authored-By` 標註；專案規則寫在 [`AGENTS.md`](AGENTS.md)。
- 遊戲裡沒有任何即時使用 AI 的功能。

### 特別感謝

謝謝所有試玩、在 itch.io 留言和填寫回饋表單的人。
