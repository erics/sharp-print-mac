#!/bin/bash
# 安裝「用 SHARP 列印」：Finder 右鍵選單 + 列印視窗「PDF ▾」選單
#
# 用法：./install.sh [--bundled | --system]
#   （不加參數）電腦上已有 Ghostscript 時詢問要用哪一個，沒有就用內附版本
#   --bundled    使用安裝包內附的 Ghostscript，不詢問
#   --system     使用電腦上已安裝的 Ghostscript（例如 Homebrew），不詢問
set -e
cd "$(dirname "$0")"

SUPPORT_DIR="$HOME/Library/Application Support/SharpPrint"
SERVICES_DIR="$HOME/Library/Services"
PDF_SERVICES_DIR="$HOME/Library/PDF Services"

CHOICE=""
case "${1:-}" in
  --bundled) CHOICE=bundled ;;
  --system) CHOICE=system ;;
  "") ;;
  *) echo "用法：./install.sh [--bundled | --system]"; exit 1 ;;
esac

# 找電腦上已安裝、且能輸出 PCL6 的 Ghostscript
find_system_gs() {
  local g
  for g in /opt/homebrew/bin/gs /usr/local/bin/gs "$(command -v gs 2>/dev/null)"; do
    [ -n "$g" ] && [ -x "$g" ] && "$g" -h 2>/dev/null | grep -q pxlmono && { echo "$g"; return 0; }
  done
  return 1
}
SYSTEM_GS="$(find_system_gs || true)"
HAS_BUNDLED=0
[ -f bin/gs ] && HAS_BUNDLED=1

echo "== 1/3 Ghostscript"
if [ -z "$CHOICE" ]; then
  if [ -n "$SYSTEM_GS" ] && [ "$HAS_BUNDLED" = 1 ] && [ -t 0 ]; then
    echo "這台電腦已經有 Ghostscript：${SYSTEM_GS}（$("$SYSTEM_GS" --version)）"
    echo "  1) 使用安裝包內附的 Ghostscript（建議：已驗證可列印，不受 Homebrew 更新影響）"
    echo "  2) 使用電腦上已有的 Ghostscript（不多佔約 47 MB 空間）"
    read -r -p "請選擇 [1]：" ans
    case "$ans" in 2) CHOICE=system ;; *) CHOICE=bundled ;; esac
  elif [ "$HAS_BUNDLED" = 1 ]; then
    CHOICE=bundled
  else
    CHOICE=system
  fi
fi

# 先檢查，確定可以安裝後才移除舊的，避免中途失敗後兩邊都沒有
if [ "$CHOICE" = bundled ] && [ "$HAS_BUNDLED" != 1 ]; then
  echo "安裝包裡沒有內附的 Ghostscript（bin/gs）。請使用完整的安裝包，或改用 ./install.sh --system。"
  exit 1
fi
if [ "$CHOICE" = system ] && [ -z "$SYSTEM_GS" ]; then
  echo "找不到電腦上已安裝的 Ghostscript。請改用內附版本（./install.sh --bundled），"
  echo "或先用 Homebrew 安裝：brew install ghostscript"
  exit 1
fi

# 主程式固定使用 SharpPrint/bin/gs：內附版本是實際檔案，電腦上的版本則用連結指過去
rm -rf "$SUPPORT_DIR/bin"
mkdir -p "$SUPPORT_DIR/bin"
if [ "$CHOICE" = bundled ]; then
  install -m 755 bin/gs "$SUPPORT_DIR/bin/gs"
  # 內附的 Ghostscript 採 AGPL，授權全文、第三方聲明與原始碼說明要跟執行檔放在一起
  install -m 644 bin/COPYING-ghostscript.txt bin/LICENSE-ghostscript.txt \
    bin/THIRD-PARTY-NOTICES-ghostscript.txt bin/SOURCE-ghostscript.txt "$SUPPORT_DIR/bin/"
  # 從網路或通訊軟體下載的檔案會被加上隔離屬性，未簽署的程式會被 macOS 擋下
  xattr -dr com.apple.quarantine "$SUPPORT_DIR/bin" 2>/dev/null || true
  echo -n "使用內附的 Ghostscript "
else
  # 連到 /opt/homebrew/bin/gs 這類路徑（不是 Cellar 裡的版本目錄），Homebrew 升級後仍然有效
  ln -s "$SYSTEM_GS" "$SUPPORT_DIR/bin/gs"
  echo -n "使用電腦上的 Ghostscript（${SYSTEM_GS}）"
fi
if ! "$SUPPORT_DIR/bin/gs" --version; then
  echo "Ghostscript 無法執行。請把錯誤訊息提供給維護者。"
  exit 1
fi

echo "== 2/3 安裝程式與設定檔"
install -m 755 sharp-print.sh "$SUPPORT_DIR/sharp-print.sh"
if [ -f "$SUPPORT_DIR/config" ]; then
  echo "保留現有設定檔：$SUPPORT_DIR/config"
else
  install -m 644 config.default "$SUPPORT_DIR/config"
fi

echo "== 3/3 安裝右鍵選單與列印視窗選項"
mkdir -p "$SERVICES_DIR" "$PDF_SERVICES_DIR"
rm -rf "$SERVICES_DIR/用 SHARP 列印.workflow"
cp -R "用 SHARP 列印.workflow" "$SERVICES_DIR/"
# Word 等沙盒 App 只會執行 Automator 列印外掛，不會執行一般腳本
rm -f "$PDF_SERVICES_DIR/用 SHARP 列印"
rm -rf "$PDF_SERVICES_DIR/用 SHARP 列印.workflow"
cp -R "pdf-service/用 SHARP 列印.workflow" "$PDF_SERVICES_DIR/"
# 新安裝的快速動作預設是關閉的；值必須是布林值，寫成字串 "1" 會被系統忽略
defaults write pbs NSServicesStatus -dict-add '"(null) - 用 SHARP 列印 - runWorkflowAsService"' \
  '<dict><key>presentation_modes</key><dict>
     <key>ContextMenu</key><true/><key>FinderPreview</key><true/>
     <key>ServicesMenu</key><true/><key>TouchBar</key><false/>
   </dict></dict>'
/System/Library/CoreServices/pbs -update 2>/dev/null || true

echo
echo "安裝完成。"
echo "  Finder：對 PDF／圖片／文字檔按右鍵 → 快速動作 → 用 SHARP 列印"
echo "  任何程式：⌘P → 左下角「PDF ▾」→ 用 SHARP 列印"
echo "  設定檔：$SUPPORT_DIR/config（影印機 IP 等）"
# 影印機 IP 與使用者名稱沒有預設值，未填寫前無法列印
if ! ( . "$SUPPORT_DIR/config" && [ -n "${PRINTER_HOST:-}" ] && [ -n "${PJL_USERNAME:-}" ] ); then
  echo
  echo "下一步：請編輯設定檔，填入影印機 IP（PRINTER_HOST）與使用者名稱（PJL_USERNAME）："
  echo "  open -e \"$SUPPORT_DIR/config\""
fi
