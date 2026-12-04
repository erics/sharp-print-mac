#!/bin/bash
# 用 SHARP 列印：把 PDF／圖片／純文字轉成 PCL6（PCL XL），
# 加上 SHARP Windows 驅動相同的 PJL 工作資訊，直接送到影印機的 9100 連接埠。
#
# 用法：
#   sharp-print.sh [選項] 檔案...
#     --ask            跳出對話框選擇列印方式與份數（右鍵選單、列印視窗用）
#     --color          彩色（預設黑白）
#     --duplex         雙面長邊翻頁（預設單面）
#     --copies N       份數（預設 1）
#     --title 名稱     工作名稱（預設為檔名）
#     --dry-run 路徑   不送出，把要送的內容寫到檔案（測試用）

set -u

SUPPORT_DIR="$HOME/Library/Application Support/SharpPrint"
CONFIG="$SUPPORT_DIR/config"
LOG="$HOME/Library/Logs/SharpPrint.log"

# 預設值，可在 config 檔覆寫
PRINTER_HOST=""       # 必填，例如 192.0.2.10
PRINTER_PORT="9100"
PJL_USERNAME=""       # 必填，Windows 的 SHARP 驅動送出的使用者名稱
PAPER="a4"            # a4：縮放到 A4；auto：保留原文件尺寸
[ -f "$CONFIG" ] && . "$CONFIG"

export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"

log() { mkdir -p "$(dirname "$LOG")"; echo "$(date '+%F %T') $*" >> "$LOG"; }

# 以命令列參數傳字串給 AppleScript：避免引號跳脫問題，且 argv 以 UTF-8 解碼
# （system attribute 讀環境變數不是 UTF-8，中文會變亂碼）
notify() {
  osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "用 SHARP 列印"' -e 'end run' "$1" >/dev/null 2>&1
}
fail() {
  log "ERROR: $1"
  osascript -e 'on run argv' -e 'activate' -e 'display alert "用 SHARP 列印失敗" message (item 1 of argv) as critical' -e 'end run' "$1" >/dev/null 2>&1
  exit 1
}

log "START $*"

COLOR=0; DUPLEX=0; COPIES=1; ASK=0; TITLE=""; DRYRUN=""
while [ $# -gt 0 ]; do
  case "$1" in
    --ask) ASK=1 ;;
    --color) COLOR=1 ;;
    --duplex) DUPLEX=1 ;;
    --copies) shift; COPIES="${1:-1}" ;;
    --title) shift; TITLE="${1:-}" ;;
    --dry-run) shift; DRYRUN="${1:-}" ;;
    --) shift; break ;;
    -*) fail "不認得的選項：$1" ;;
    *) break ;;
  esac
  shift
done
[ $# -eq 0 ] && fail "沒有指定要列印的檔案。"

# 影印機位址與使用者名稱每個環境不同，沒有內建值，必須在設定檔填寫
[ -z "$DRYRUN" ] && [ -z "$PRINTER_HOST" ] \
  && fail "尚未設定影印機 IP。請編輯設定檔 ${CONFIG}，填入 PRINTER_HOST，例如 PRINTER_HOST=\"192.0.2.10\"。"
[ -z "$PJL_USERNAME" ] \
  && fail "尚未設定使用者名稱。請編輯設定檔 ${CONFIG}，填入 PJL_USERNAME（Windows 的 SHARP 驅動送出的使用者名稱）。影印機會丟掉沒有使用者名稱的工作。"

# 優先用安裝包內附的 Ghostscript，不依賴 Homebrew
GS="$SUPPORT_DIR/bin/gs"
[ -x "$GS" ] || GS="$(command -v gs)" || fail "找不到 Ghostscript，請重新執行 install.sh。"

if [ "$ASK" = 1 ]; then
  CHOICE=$(osascript <<'EOF' 2>/dev/null
-- 從列印視窗或背景程序呼叫時，對話框預設會躲在其他視窗後面
activate
set opts to {"黑白・單面", "黑白・雙面", "彩色・單面", "彩色・雙面"}
set r to choose from list opts with title "用 SHARP 列印" with prompt "列印方式：" default items {"黑白・單面"}
if r is false then return ""
set n to text returned of (display dialog "份數：" default answer "1" with title "用 SHARP 列印")
return (item 1 of r) & "|" & n
EOF
)
  [ -z "$CHOICE" ] && exit 0
  case "${CHOICE%%|*}" in *彩色*) COLOR=1 ;; esac
  case "${CHOICE%%|*}" in *雙面*) DUPLEX=1 ;; esac
  COPIES="${CHOICE#*|}"
fi
case "$COPIES" in ''|*[!0-9]*|0) fail "份數必須是 1 以上的整數：$COPIES" ;; esac

TMP="$(mktemp -d -t sharpprint)"
trap 'rm -rf "$TMP"' EXIT

# PJL 字串值不能含雙引號或換行
pjl_str() { printf '%s' "$1" | tr -d '"\r\n' | cut -c1-80; }

print_one() {
  local src="$1" name pdf body out
  name="$(pjl_str "${TITLE:-$(basename "$src")}")"

  # 1. 轉成 PDF（PDF 直接用；純文字、圖片交給 macOS 內建的 cupsfilter）
  if [ "$(head -c 4 "$src")" = "%PDF" ]; then
    pdf="$src"
  else
    pdf="$TMP/in.pdf"
    cupsfilter -m application/pdf "$src" > "$pdf" 2>>"$LOG" && [ -s "$pdf" ] \
      || fail "無法轉換「$(basename "$src")」。請先在原程式存成 PDF，或改用列印視窗的「PDF ▾ → 用 SHARP 列印」。"
  fi

  # 2. Ghostscript 轉 PCL XL
  local dev=pxlmono; [ "$COLOR" = 1 ] && dev=pxlcolor
  local gsargs=(-q -dSAFER -dBATCH -dNOPAUSE -sDEVICE=$dev -r600)
  [ "$PAPER" != "auto" ] && gsargs+=(-sPAPERSIZE="$PAPER" -dFIXEDMEDIA -dPDFFitPage)
  [ "$DUPLEX" = 1 ] && gsargs+=(-dDuplex=true -dTumble=false)
  body="$TMP/body.pxl"
  "$GS" "${gsargs[@]}" -sOutputFile="$body" "$pdf" 2>>"$LOG" \
    || fail "Ghostscript 轉換「$(basename "$src")」失敗，詳情見 $LOG"

  # 3. 換掉 Ghostscript 的 PJL 開頭，改用 SHARP 驅動格式的工作資訊
  #    只用 macOS 內建的 grep／head／tail 切位元組（不依賴 perl）
  out="$TMP/job.pxl"
  local uel=$'\e%-12345X'
  local line match start end
  line="$(LC_ALL=C grep -abo -m1 '@PJL ENTER LANGUAGE[^[:cntrl:]]*' "$body" | head -1)"
  [ -n "$line" ] || fail "Ghostscript 輸出格式不符（找不到 ENTER LANGUAGE），詳情見 $LOG"
  match="${line#*:}"
  start=$(( ${line%%:*} + ${#match} + 1 ))                                # 跳過該行與換行字元
  end=$(stat -f %z "$body")
  [ "$(tail -c 9 "$body")" = "$uel" ] && end=$(( end - 9 ))               # 去掉結尾的 UEL
  {
    printf '%s' "$uel"
    printf '@PJL JOB NAME="%s"\r\n' "$name"
    printf '@PJL SET JOBNAME="%s"\r\n' "$name"
    printf '@PJL SET SPOOLTIME="%s"\r\n' "$(LC_ALL=C date '+%a, %d %b %Y %H:%M:%S %z')"
    printf '@PJL SET FILING=OFF\r\n'
    printf '@PJL SET USERNAME="%s"\r\n' "$(pjl_str "$PJL_USERNAME")"
    printf '@PJL SET NOTIFYJOBEND=OFF\r\n'
    printf '@PJL SET HOLD=OFF\r\n'
    printf '@PJL SET QTY=%s\r\n' "$COPIES"
    printf '@PJL SET OUTBIN=AUTO\r\n'
    if [ "$DUPLEX" = 1 ]; then
      printf '@PJL SET DUPLEX=ON\r\n@PJL SET BINDING=LONGEDGE\r\n'
    else
      printf '@PJL SET DUPLEX=OFF\r\n'
    fi
    printf '@PJL SET RESOLUTION=600\r\n'
    if [ "$COLOR" = 1 ]; then printf '@PJL SET COLORMODE=COLOR\r\n'; else printf '@PJL SET COLORMODE=BW\r\n'; fi
    printf '@PJL SET PCLOGINID="%s"\r\n' "$(pjl_str "$PJL_USERNAME")"
    printf '@PJL SET PRINTRELEASE=OFF\r\n'
    printf '@PJL ENTER LANGUAGE=PCLXL\r\n'
    tail -c +$(( start + 1 )) "$body" | head -c $(( end - start ))
    printf '%s@PJL EOJ NAME="%s"\r\n%s' "$uel" "$name" "$uel"
  } > "$out"

  # 4. 送出
  if [ -n "$DRYRUN" ]; then
    cp "$out" "$DRYRUN"
    log "DRY-RUN $src -> $DRYRUN ($dev duplex=$DUPLEX copies=$COPIES)"
    return
  fi
  nc -G 10 -w 60 "$PRINTER_HOST" "$PRINTER_PORT" < "$out" 2>>"$LOG" \
    || fail "無法連線到影印機 ${PRINTER_HOST}:${PRINTER_PORT}。請確認 Mac 與影印機在同一個網路上，且設定檔的 PRINTER_HOST 正確。"
  log "SENT $src ($dev duplex=$DUPLEX copies=$COPIES) to $PRINTER_HOST:$PRINTER_PORT"
}

for f in "$@"; do
  [ -f "$f" ] || fail "找不到檔案：$f"
  print_one "$f"
done

[ -z "$DRYRUN" ] && notify "已送出 $# 個檔案到 SHARP 影印機"
exit 0
