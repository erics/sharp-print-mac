# 維護說明

給維護「用 SHARP 列印」的人看。使用說明在 [README.md](README.md)。

## 產生安裝包

需要 Xcode（或指令列工具）與 Rosetta，只有產生安裝包的人需要，使用者安裝時不需要。

```bash
./build-gs.sh     # 下載 Ghostscript 原始碼並編譯 bin/gs（約 5 分鐘）
./package.sh      # 產生 sharp-print.zip
```

`build-gs.sh` 會自動檢查 `bin/gs` 同時包含 Apple 晶片與 Intel 版本，且沒有連結到 Homebrew 等外部函式庫。要升級 Ghostscript，修改腳本開頭的 `GS_VERSION`／`GS_TAG` 後重新執行。

`package.sh` 只打包下表標示「放進安裝包」的檔案。新增使用者需要的檔案時，要一併加進 `package.sh` 的 `FILES` 清單。

產生的 `sharp-print.zip` 可以上傳到 GitHub Releases。安裝包含 AGPL 授權的 Ghostscript 執行檔，發布時要保留 `bin/LICENSE-ghostscript.txt` 與 `bin/SOURCE-ghostscript.txt`。

`config.default` 的 `PRINTER_HOST`、`PJL_USERNAME` 刻意留空，不要把實際環境的 IP 或使用者名稱寫回 git。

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
| `bin/LICENSE-ghostscript.txt`、`bin/SOURCE-ghostscript.txt` | Ghostscript 授權（AGPL）與原始碼來源 | ✓ |
| `build-gs.sh` | 從原始碼編譯 `bin/gs` | |
| `package.sh` | 產生 `sharp-print.zip` | |
| `MAINTAINING.md` | 本文件 | |
