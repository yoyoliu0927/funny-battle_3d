# 網頁版著色器清單（assets/web/shader_pack.tres）

## 為什麼要有這個

網頁版（Compatibility 渲染器、WebGL）第一次畫某種材質時，要當場把著色器編好才畫得出來：
一個一個排隊編，編的時候整個遊戲停住。Windows 的 Chrome、Edge 還要經過 Direct3D 再編一次，
一個要幾十到幾百毫秒，整個遊戲要編上千個——「開頭動畫很卡」「切換場景卡」「進森林卡到沒有回應」大多是這個。

網頁的載入外殼（`assets/web/loading_shell.html` 最上面那段 `fbShaders`）可以用瀏覽器的平行編譯
（`KHR_parallel_shader_compile`：在瀏覽器自己的背景執行緒編，不卡遊戲）先把著色器編好，
遊戲要用的時候直接拿編好的。它要事先知道「會用到哪些著色器」，就是這份清單。
遊戲開機時 `scripts/web_perf.gd`（第 6 段）把清單交給網頁，換場景時叫它先編這個場景的。

## 什麼時候要重錄

清單記的是 Godot 產生的著色器原始碼。材質、燈光、特效、引擎版本改了，那幾個著色器就對不上，
對不上的照原本的方式當場編（**不會壞，只是那幾個又會卡**）。所以：

- 上傳網頁版之前，如果這段時間有人改了美術、特效、新關卡，就重錄一次。
- 只改程式邏輯、數值，不用重錄。

## 怎麼錄

```bash
GODOT=/Applications/Godot.app/Contents/MacOS/Godot bash tools/web_shaders/record.sh
```

要 Godot 4.7（含 Web 匯出範本）、Node 18 以上、Google Chrome、python3。大約 15 分鐘，
不開視窗、靜音、不會動到自己的 Chrome 和遊戲存檔。做完 `assets/web/shader_pack.tres` 會被換成新的，提交它就好。

它做的事：把專案複製到暫存資料夾、掛上 `rec_nav.gd`（讓錄音程式可以直接跳場景）、匯出網頁版，
用無頭 Chrome 走一遍：開機 → 標題 → 開場劇情 → 農莊 → 世界地圖 → 每一章的開場劇情、每一關、結尾劇情 → 結局，
記下每個編過的 program（`record.mjs`）；再用畫質「中」走一小段（開機到世界地圖，`record.mjs --short`）——
選關地圖在中、低畫質會把擺設合成「調色盤」（`scripts/static_batch.gd`），那幾個著色器只有中、低才用到，
無頭 Chrome 自動選的是「高」。兩次的結果一起打包（`pack.mjs`）。
關卡清單是從 `levels/<章>/chapter.gd` 的 `STAGES` 讀的，加了關卡不用改錄音程式。

## 檔案

- `record.sh`：整個流程。
- `record.mjs`：無頭 Chrome 走遊戲、錄著色器。
- `rec_nav.gd`：只掛在錄音用的複本上（遊戲本身沒有）。
- `pack.mjs`：打包，也可以把好幾次錄的合在一起：`node pack.mjs <輸出.tres> a.json b.json`。
