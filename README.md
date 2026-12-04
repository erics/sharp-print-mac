# sharp-print-mac（用 SHARP 列印）

> **English summary**
> sharp-print-mac lets a Mac print to SHARP copiers that have no PostScript expansion kit (tested on the SHARP MX-2651). Such copiers silently drop the PostScript, PDF and URF jobs that macOS sends. This tool converts documents to PCL6 (PCL XL) with Ghostscript, adds the same PJL job header that the SHARP Windows driver sends (user name, copies, duplex, color mode), and sends the job straight to the copier's raw port 9100. It adds a "用 SHARP 列印" (Print with SHARP) item to the PDF menu of every print dialog and a Finder Quick Action. Requires macOS 11 or later (Apple silicon or Intel). The UI and documentation are in Traditional Chinese.
>
> Unofficial community tool; not affiliated with or endorsed by Sharp Corporation. SHARP is a trademark of Sharp Corporation.

讓 Mac 能列印到沒有 PostScript 擴充套件的 SHARP 影印機（以 SHARP MX-2651 實測）。

> **聲明**：本專案與 SHARP（夏普）無關，是非官方工具。SHARP 為其所有者的商標。

安裝後有兩種用法：

- **任何程式（Word、Excel、瀏覽器…）**：⌘P → 列印視窗左下角「PDF」→「用 SHARP 列印」
- **Finder**：對 PDF、圖片或文字檔按右鍵 →「快速動作」→「用 SHARP 列印」

---

## 為什麼 Mac 原本印不出來

這類影印機沒有加裝 PostScript 擴充套件時，Mac 內建的列印方式（PostScript、AirPrint 的 PDF／點陣圖）送過去，影印機都會收下、回報「完成」，然後默默丟掉，不出紙、面板上也沒有紀錄。

Windows 能印，是因為 SHARP 驅動送的是 **PCL6**，而且在檔案開頭附上**工作資訊**（使用者名稱、不保留、不歸檔等）。影印機會丟掉沒有這段資訊的工作。

這個工具在 Mac 上用 Ghostscript 做出一樣的格式：

```
文件 → PDF → Ghostscript 轉成 PCL6 → 加上與 Windows 驅動相同的工作資訊 → 送到 <影印機 IP>:9100
```

```mermaid
flowchart LR
    A["Word、Excel 等<br/>⌘P →「用 SHARP 列印」"] --> P["PDF"]
    B["Finder 右鍵<br/>快速動作"] --> C{"檔案類型"}
    C -- "PDF" --> P
    C -- "圖片、文字檔" --> F["cupsfilter<br/>（macOS 內建）"] --> P
    P --> G["Ghostscript<br/>轉成 PCL6<br/>（黑白／彩色）"]
    G --> J["換上 SHARP 驅動格式的<br/>PJL 工作資訊<br/>使用者名稱、份數、雙面、不保留"]
    J --> S["送到 &lt;影印機 IP&gt;:9100"]
    S --> M["SHARP 影印機出紙"]
```

---

## 安裝

支援 macOS 11 以上、Apple 晶片與 Intel Mac。不需要在「系統設定 → 印表機與掃描器」加入任何印表機。

### 方法一：從 GitHub Releases 下載（建議）

1. 到本專案的 Releases 頁面下載最新的 `sharp-print.zip`（已內附 Ghostscript）。
2. 解壓縮後，在「終端機」執行：

```bash
cd ~/Downloads/sharp-print   # 依實際解壓縮的位置調整
./install.sh
```

### 方法二：從原始碼建置

需要 Xcode（或指令列工具）與 Rosetta。

```bash
git clone https://github.com/erics/sharp-print-mac.git
cd sharp-print-mac
./build-gs.sh     # 下載 Ghostscript 原始碼並編譯 bin/gs（約 5 分鐘）
./install.sh
```

不想自己編譯 Ghostscript，也可以先用 Homebrew 安裝（`brew install ghostscript`），再執行 `./install.sh --system`。

安裝程式會：

- 設定 Ghostscript（負責把文件轉成影印機看得懂的格式，見下方說明）
- 安裝列印程式與設定檔
- 安裝並**自動啟用** Finder 快速動作與列印視窗選項

### 安裝後：填寫設定檔（必要）

影印機 IP 與使用者名稱沒有預設值，**填寫前無法列印**。編輯設定檔：

```bash
open -e ~/Library/Application\ Support/SharpPrint/config
```

至少要填 `PRINTER_HOST` 與 `PJL_USERNAME`，說明見下方「[設定](#設定)」。

### Ghostscript 要用哪一個

安裝包內附一份 Ghostscript，**不需要 Homebrew、不需要網路**。如果電腦上已經有 Ghostscript（例如用 Homebrew 裝過），安裝時會詢問：

```
這台電腦已經有 Ghostscript：/opt/homebrew/bin/gs（10.08.0）
  1) 使用安裝包內附的 Ghostscript（建議：已驗證可列印，不受 Homebrew 更新影響）
  2) 使用電腦上已有的 Ghostscript（不多佔約 47 MB 空間）
請選擇 [1]：
```

直接按 Return 就是使用內附版本。電腦上沒有 Ghostscript 時不會詢問，直接使用內附版本。

也可以加參數跳過詢問：

| 指令 | 說明 |
|---|---|
| `./install.sh --bundled` | 使用內附的 Ghostscript |
| `./install.sh --system` | 使用電腦上已有的 Ghostscript |

之後想換，重新執行一次安裝並選另一個即可。選擇「電腦上已有的」時，解除安裝不會動到它。

---

## 使用方式一：從 Word 等程式列印

### 1. 按 ⌘P，點左下角的「PDF」

印表機欄位顯示「未選取印表機」是正常的，不用理會。

![列印視窗](images/01-print-dialog.png)

### 2. 選「用 SHARP 列印」

![PDF 選單](images/02-pdf-menu.png)

> **Word 若跳出「邊界過小。列印時可能會剪掉部分內容。您還是要列印嗎？」**
> 請用**滑鼠點「是 (Y)」**。這個對話框的預設按鈕是「否」，按 Return 會直接取消列印，畫面上不會有任何反應。

### 3. 選擇列印方式

![選擇列印方式](images/03-choose-mode.png)

| 選項 | 說明 |
|---|---|
| 黑白・單面 | 預設，已實測可正常列印 |
| 黑白・雙面 | 長邊翻頁 |
| 彩色・單面 | 彩色列印 |
| 彩色・雙面 | 彩色、長邊翻頁 |

### 4. 輸入份數，按「好」

![份數](images/04-copies.png)

送出後右上角會出現「已送出 1 個檔案到 SHARP 影印機」的通知，接著去影印機中間的出紙盤拿紙。

---

## 使用方式二：Finder 右鍵

對 PDF、圖片（JPG、PNG…）或純文字檔按右鍵 →「快速動作」→「用 SHARP 列印」，接著同樣選擇列印方式與份數。

可以一次選多個檔案。

![Finder 快速動作](images/05-finder-quick-action.png)

Word、Excel、PowerPoint 檔請用「使用方式一」，或先存成 PDF 再用右鍵。

---

## 設定

設定檔位置：`~/Library/Application Support/SharpPrint/config`

| 設定 | 預設值 | 說明 |
|---|---|---|
| `PRINTER_HOST` | （空，必填） | 影印機 IP，例如 `192.0.2.10`。影印機換 IP 時改這裡 |
| `PRINTER_PORT` | `9100` | 與 Windows「標準 TCP/IP 連接埠」相同 |
| `PJL_USERNAME` | （空，必填） | 送給影印機的使用者名稱。請填 Windows 的 SHARP 驅動送出、確認可以列印的值。影印機會丟掉沒有使用者名稱的工作 |
| `PAPER` | `a4` | `a4`：一律縮放到 A4；`auto`：保留原文件尺寸（例如 A3） |

修改後立即生效，不用重新安裝。

---

## 疑難排解

| 狀況 | 處理方式 |
|---|---|
| 出現「尚未設定影印機 IP」或「尚未設定使用者名稱」 | 編輯設定檔，填入 `PRINTER_HOST`、`PJL_USERNAME`（見「[設定](#設定)」） |
| 點了「用 SHARP 列印」沒反應 | 先看看「列印方式」對話框是不是被其他視窗擋住（可按 ⌘Tab 找找看）。Word 若有跳出「邊界過小」，要點「是」 |
| 右鍵「快速動作」裡沒有「用 SHARP 列印」 | 到「系統設定」搜尋「延伸功能」→ Finder，把「用 SHARP 列印」打開；或重新執行 `./install.sh` |
| 出現「無法連線到影印機」 | 確認 Mac 與影印機在同一個網路上，且能連到設定檔裡的 `PRINTER_HOST` |
| 送出成功但沒出紙 | 確認 `PJL_USERNAME` 是影印機接受的值；再檢查紀錄檔 `~/Library/Logs/SharpPrint.log` 的最後幾行，回報問題時一併附上 |

---

## 移除

```bash
./uninstall.sh
```

會移除程式、內附的 Ghostscript、設定檔與選單項目。

---

## 限制

- 沒有裝訂、紙匣選擇等 SHARP 驅動的進階功能。
- 頁面會轉成 600 dpi 影像再送出，頁數多的文件送件較慢。
- 彩色與雙面的工作資訊是參照 Windows 驅動推測的寫法；若影印機不認得，請回報。
- Mac 必須能直接連到影印機的 9100 連接埠（通常是同一個區域網路）。
- 只在 SHARP MX-2651 實測過，其他型號未驗證。

---

## 授權

### 本專案：MIT

本 repo 的腳本、工作流程設定與文件採 [MIT 授權](LICENSE)。

### 內附的 Ghostscript（`bin/gs`）：GNU AGPL-3.0-or-later

Ghostscript **不包含在本 repo 中**。Releases 的安裝包 `sharp-print.zip` 內附由 [`build-gs.sh`](build-gs.sh) 從 Artifex 官方原始碼編譯的 Ghostscript（`bin/gs`），它採 **GNU AGPL-3.0-or-later** 授權，不適用本專案的 MIT 授權；再散布含 `bin/gs` 的套件時，須遵守 AGPL-3.0 的條款。主程式以獨立程序呼叫 Ghostscript。

安裝包內與 `bin/gs` 一起附上（選用內附 Ghostscript 安裝時，也會複製到 `~/Library/Application Support/SharpPrint/bin/`）：

| 檔案 | 內容 |
|---|---|
| `bin/COPYING-ghostscript.txt` | GNU AGPL-3.0 授權全文（Ghostscript 原始碼的 `doc/COPYING`） |
| `bin/LICENSE-ghostscript.txt` | Ghostscript 授權說明（原始碼的 `LICENSE`，含字型與 CMap 說明） |
| `bin/THIRD-PARTY-NOTICES-ghostscript.txt` | 靜態編入 `bin/gs` 的第三方程式庫（FreeType、IJG libjpeg、OpenJPEG、LittleCMS2、libpng、zlib、libtiff、Brotli 等）的授權與版權聲明 |
| `bin/SOURCE-ghostscript.txt` | 對應原始碼的下載網址、SHA-256 與建置方式 |
| `build-gs.sh` | 編譯 `bin/gs` 的腳本 |

**原始碼取得方式**：Ghostscript 原始碼未經修改，使用 Artifex 官方 tarball（網址與 SHA-256 見 `bin/SOURCE-ghostscript.txt`），各版本的 GitHub Release 也會附上或連到對應的原始碼。用 `./build-gs.sh` 即可重現 `bin/gs`。

### 商標

本專案與 SHARP（夏普）無關，是非官方工具，未經 Sharp Corporation 認可。SHARP 為 Sharp Corporation 的商標；其他產品名稱為各自所有者的商標。
