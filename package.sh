#!/bin/bash
# 維護者用：產生給使用者的安裝包 sharp-print.zip（可上傳到 GitHub Releases）
set -euo pipefail
cd "$(dirname "$0")"

# 只打包使用者需要的檔案（白名單），開發用的腳本與文件不會被帶進去。
# build-gs.sh 是 bin/gs 的建置腳本，依 AGPL 屬於對應原始碼的一部分，要一起散布。
FILES=(
  README.md
  LICENSE
  images
  install.sh
  uninstall.sh
  sharp-print.sh
  config.default
  "用 SHARP 列印.workflow"
  pdf-service
  bin/gs
  bin/COPYING-ghostscript.txt
  bin/LICENSE-ghostscript.txt
  bin/THIRD-PARTY-NOTICES-ghostscript.txt
  bin/SOURCE-ghostscript.txt
  build-gs.sh
)

[ -x bin/gs ] || { echo "缺少 bin/gs，請先執行 ./build-gs.sh"; exit 1; }

# 中文語系下，bash 會把緊接在變數後的中文字當成變數名稱的一部分（例如 $VAR（ ），
# 結果印出亂碼或在 set -u 下中止。這類變數必須寫成 ${VAR}。註解行不檢查。
if LC_ALL=C grep -n -E '\$[A-Za-z_][A-Za-z0-9_]*[^ -~]' ./*.sh | LC_ALL=C grep -v -E '^[^:]+:[0-9]+:[[:space:]]*#'; then
  echo "上面這些變數後面緊接著中文字，請改成 \${變數} 的寫法。"
  exit 1
fi

# 解壓縮後的資料夾固定叫 sharp-print，與 README 的安裝說明一致
STAGE="$(mktemp -d -t sharp-print-pkg)/sharp-print"
mkdir -p "$STAGE"
for f in "${FILES[@]}"; do
  [ -e "$f" ] || { echo "缺少檔案：$f"; exit 1; }
  ditto "$f" "$STAGE/$f"
done

# ditto 會連同資料夾裡的 .DS_Store 一起複製，打包前先清掉
find "$STAGE" -name .DS_Store -delete

rm -f sharp-print.zip
ditto -c -k --norsrc --keepParent "$STAGE" sharp-print.zip
echo "完成：$PWD/sharp-print.zip（$(du -h sharp-print.zip | cut -f1)）"
