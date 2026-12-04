# 播放控制改按播放器自己的選單（不再被瀏覽器搶走）

## 問題

播放控制原本只送鍵盤媒體鍵，系統會轉給「正在播放」的 App。瀏覽器播過影片後就搶走這個身分：工作列 / 開始選單顯示 Spotify，按下去卻控制瀏覽器。

## 做法

用輔助使用（AX）按播放器選單列裡的「播放／下一首／上一首」。實測（Spotify、Apple Music，繁中系統）：

- Spotify 在背景時 AXPress「播放」6ms 完成、不搶前景，狀態通知確認生效
- 播放選單靠快捷鍵認，不靠標題（換語系照樣能用）：同時有 ⌘→（vk 124、mods 0）與 ⌘←（vk 123、mods 0）的那個選單
  - Spotify「檢視」選單的返回／前進是 ⌥⌘←→（mods 2），不能誤認
- 播放／暫停：空白鍵且無修飾鍵（vk 49、mods 8，Apple Music）；沒有就取選單第一項（Spotify 的「播放」沒有快捷鍵）
  - Apple Music 的「智選推薦隨機播放」是 ⌥空白鍵（mods 10），不能誤認
- 不看 enabled：Apple Music 的選單項目要等選單打開才驗證，背景讀到的停用狀態不可信；按到真的停用項目只是沒反應

不用 Apple Event：「自動化」授權在 macOS 27 卡住不彈框（見 NowPlaying.swift 檔頭）。

## 兜底

- 沒有輔助使用權限、或找不到播放選單 → 退回媒體鍵（舊行為）
- 播放器沒在跑 → 播放／暫停照舊先開它；上下首不做事（不送媒體鍵，免得控制到瀏覽器）
- 找到選單但按下失敗 → 只記日誌，不送媒體鍵

## 步驟

1. 純邏輯 `PlayerMenuMatch`（不 import AppKit）+ `scripts/tests` 回歸測試（Spotify / Apple Music 實測選單結構）
2. `PlayerControl`：依 pid 讀選單列 → 挑項目 → AXPress；AX 逾時設 0.5 秒，不讓卡住的播放器拖住主執行緒
3. `NowPlaying` 控制「目前顯示的播放器」；預覽播放條控制「懸停的 App」（Kaset 選單認得出來就一起受惠，認不出就退回媒體鍵）
4. 更新註解與 INTERNALS
5. 驗收：瀏覽器放 YouTube，按三個入口，確認 Spotify 狀態變、瀏覽器不受影響
