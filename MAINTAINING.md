# 維護說明

給維護「用 SHARP 列印」的人看。使用說明在 [README.md](README.md)。

## 產生安裝包

需要 Xcode（或指令列工具）與 Rosetta，只有產生安裝包的人需要，使用者安裝時不需要。

```bash
./build-gs.sh     # 下載 Ghostscript 原始碼並編譯 bin/gs（約 5 分鐘），同時產生 bin/ 的授權檔
./package.sh      # 產生 sharp-print.zip
```

只需要重新產生 bin/ 的授權檔（不重新編譯）時，執行 `./build-gs.sh --licenses-only`。

`build-gs.sh` 會自動檢查 `bin/gs` 同時包含 Apple 晶片與 Intel 版本，且沒有連結到 Homebrew 等外部函式庫。要升級 Ghostscript，修改腳本開頭的 `GS_VERSION`／`GS_TAG`／`GS_SHA256` 後重新執行，並用 `nm -arch arm64 bin/gs` 確認 `THIRD_PARTY` 清單仍與實際編入的程式庫一致（例如 `_FT_Init_FreeType`、`_jpeg_CreateDecompress`、`_opj_create_decompress`、`_XML_ParserCreate`）。

`package.sh` 只打包下表標示「放進安裝包」的檔案。新增使用者需要的檔案時，要一併加進 `package.sh` 的 `FILES` 清單。

`config.default` 的 `PRINTER_HOST`、`PJL_USERNAME` 刻意留空，不要把實際環境的 IP 或使用者名稱寫回 git。

## 發布流程

安裝包內附 AGPL-3.0-or-later 授權的 Ghostscript 執行檔，發布時要一併履行 AGPL 的散布義務：

1. 執行 `./build-gs.sh`（或已有 `bin/gs` 時執行 `./build-gs.sh --licenses-only`）與 `./package.sh`。
2. 用 `unzip -l sharp-print.zip` 確認包含 `bin/gs`、`bin/COPYING-ghostscript.txt`、`bin/LICENSE-ghostscript.txt`、`bin/THIRD-PARTY-NOTICES-ghostscript.txt`、`bin/SOURCE-ghostscript.txt` 與 `build-gs.sh`，且沒有 `.DS_Store`。
3. 打附註 tag（例如 `git tag -a v1.2.2 -m "..."`）並 push。
4. 建立 GitHub Release，上傳 `sharp-print.zip`，並**附上或連到對應的 Ghostscript 原始碼**：建議直接把 `ghostscript-<版本>.tar.xz` 上傳為 Release asset（避免上游撤檔），說明欄寫明原始碼網址、SHA-256（與 `bin/SOURCE-ghostscript.txt` 相同）、原始碼未修改、建置方式見 `build-gs.sh`。
5. Release 標題或說明開頭標示「Unofficial」，並註明非 Sharp Corporation 官方工具。


## 檔案說明

| 檔案 | 用途 | 放進安裝包 |
|---|---|---|
| `install.sh` / `uninstall.sh` | 安裝／移除 | ✓ |
| `sharp-print.sh` | 主程式：轉檔、加上工作資訊、送到影印機 | ✓ |
| `config.default` | 預設設定檔（影印機 IP 與使用者名稱留空） | ✓ |
| `用 SHARP 列印.workflow` | Finder 快速動作 | ✓ |
| `pdf-service/用 SHARP 列印.workflow` | 列印視窗「PDF」選單項目（Automator 列印外掛；Word 等沙盒 App 只接受這種格式） | ✓ |
| `README.md`、`images/` | 使用說明與截圖 | ✓ |
| `LICENSE` | 本專案授權（MIT） | ✓ |
| `bin/gs` | 內附的 Ghostscript（Apple 晶片＋Intel 通用版，只連結 macOS 系統函式庫）。不放進 git，由 `build-gs.sh` 產生 | ✓ |
| `bin/COPYING-ghostscript.txt` | GNU AGPL-3.0 全文（Ghostscript 原始碼的 `doc/COPYING`），由 `build-gs.sh` 產生 | ✓ |
| `bin/LICENSE-ghostscript.txt` | Ghostscript 授權說明（原始碼的 `LICENSE`），由 `build-gs.sh` 產生 | ✓ |
| `bin/THIRD-PARTY-NOTICES-ghostscript.txt` | 編入 `bin/gs` 的第三方程式庫授權與版權聲明，由 `build-gs.sh` 產生 | ✓ |
| `bin/SOURCE-ghostscript.txt` | 對應原始碼網址、SHA-256、未修改聲明與建置方式，由 `build-gs.sh` 產生 | ✓ |
| `build-gs.sh` | 從原始碼編譯 `bin/gs` 並產生上面的授權檔；依 AGPL 屬於對應原始碼，一起放進安裝包 | ✓ |
| `package.sh` | 產生 `sharp-print.zip` | |
| `MAINTAINING.md` | 本文件 | |
