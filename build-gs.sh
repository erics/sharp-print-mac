#!/bin/bash
# 維護者用：從原始碼編譯不依賴 Homebrew 的 Ghostscript，輸出到 bin/gs。
# 產生的是 Apple 晶片＋Intel 的通用執行檔，只連結 macOS 系統函式庫。
# 需要 Xcode（或指令列工具）與 Rosetta；使用者安裝時不需要這些。
set -euo pipefail
cd "$(dirname "$0")"

GS_VERSION="10.08.0"
GS_TAG="gs10080"
URL="https://github.com/ArtifexSoftware/ghostpdl-downloads/releases/download/$GS_TAG/ghostscript-$GS_VERSION.tar.xz"
MIN_MACOS="11.0"
WORK="${TMPDIR:-/tmp}/sharp-print-gsbuild"
TARBALL="$WORK/ghostscript-$GS_VERSION.tar.xz"
OUT="$PWD/bin"

mkdir -p "$WORK" "$OUT"
rm -f "$OUT/gs"   # 編譯失敗時不留下舊的執行檔
[ -f "$TARBALL" ] || curl -fL -o "$TARBALL" "$URL"

# 編譯時輸出都寫進記錄檔，畫面不會動；在背景每 5 秒更新一次經過時間與記錄檔行數，
# 讓人知道還在跑。進度在背景、指令在前景，Ctrl-C 才能正常中斷編譯。
TICKER_PID=""
stop_progress() {
  [ -n "$TICKER_PID" ] || return 0
  kill "$TICKER_PID" 2>/dev/null || true
  wait "$TICKER_PID" 2>/dev/null || true
  TICKER_PID=""
  [ -t 1 ] && printf '\n'
  return 0
}
start_progress() {
  local label="$1" log="$2"
  [ -t 1 ] || return 0   # 不是終端機（例如導到檔案）就不顯示
  local start; start=$(date +%s)
  ( while sleep 5; do
      local now lines; now=$(date +%s)
      lines=$( { wc -l <"$log"; } 2>/dev/null || echo 0)
      printf '\r  %s：已 %d 分 %02d 秒，記錄檔 %d 行   ' \
        "$label" $(( (now - start) / 60 )) $(( (now - start) % 60 )) "$lines"
    done ) &
  TICKER_PID=$!
}
trap stop_progress EXIT

build_arch() {
  local arch="$1"
  local src="$WORK/src-$arch"
  rm -rf "$src"
  mkdir -p "$src"
  tar -xJf "$TARBALL" -C "$src" --strip-components 1
  # env -i：清掉 Homebrew 的 PATH／pkg-config／編譯路徑，只用原始碼內附的函式庫與系統函式庫。
  # CC 明確指定 -arch：/usr/bin 的 make、clang 是 Xcode 轉接程式，不會繼承 arch 指令的架構。
  # arch -$arch：讓 configure 判斷成本機編譯（Intel 版的測試程式由 Rosetta 執行）。
  start_progress "configure（${arch}）" "$WORK/configure-$arch.log"
  (cd "$src" && env -i HOME="$HOME" PATH=/usr/bin:/bin:/usr/sbin:/sbin \
      PKG_CONFIG_PATH= PKG_CONFIG_LIBDIR=/nonexistent \
      CC="clang -arch $arch" CFLAGS="-O2 -mmacosx-version-min=$MIN_MACOS" \
      LDFLAGS="-arch $arch -mmacosx-version-min=$MIN_MACOS" \
      arch "-$arch" ./configure --without-x --disable-cups --disable-dbus --disable-gtk \
        --disable-fontconfig --without-libidn --without-libpaper --without-tesseract \
        --without-ijs --without-pdftoraster >"$WORK/configure-$arch.log" 2>&1) \
    || { stop_progress; echo "configure 失敗（${arch}），見 $WORK/configure-$arch.log" >&2; exit 1; }
  stop_progress
  start_progress "make（${arch}）" "$WORK/make-$arch.log"
  (cd "$src" && env -i HOME="$HOME" PATH=/usr/bin:/bin:/usr/sbin:/sbin \
      arch "-$arch" make -j"$(sysctl -n hw.ncpu)" >"$WORK/make-$arch.log" 2>&1) \
    || { stop_progress; echo "編譯失敗（${arch}），見 $WORK/make-$arch.log" >&2; exit 1; }
  stop_progress
  echo "  ${arch} 完成"
  [ "$(lipo -archs "$src/bin/gs")" = "$arch" ] \
    || { echo "產出的架構不對：預期 ${arch}，實際 $(lipo -archs "$src/bin/gs")" >&2; exit 1; }
}

for a in arm64 x86_64; do
  echo "編譯 ${a}…（記錄檔：$WORK/make-${a}.log）"
  build_arch "$a"
done

lipo -create "$WORK/src-arm64/bin/gs" "$WORK/src-x86_64/bin/gs" -output "$OUT/gs"
[ "$(lipo -archs "$OUT/gs")" = "x86_64 arm64" ] || [ "$(lipo -archs "$OUT/gs")" = "arm64 x86_64" ] \
  || { echo "通用執行檔缺少架構：$(lipo -archs "$OUT/gs")" >&2; exit 1; }
codesign -s - -f "$OUT/gs"
cp "$WORK/src-arm64/LICENSE" "$OUT/LICENSE-ghostscript.txt"
printf 'Ghostscript %s，原始碼：%s\n' "$GS_VERSION" "$URL" > "$OUT/SOURCE-ghostscript.txt"

echo
echo "完成：$OUT/gs"
lipo -info "$OUT/gs"
# 確認沒有連結到 Homebrew 等外部函式庫
if otool -L -arch all "$OUT/gs" | grep -E '^[[:space:]]+/' | grep -v -E '^[[:space:]]+(/usr/lib/|/System/)'; then
  echo "錯誤：上面這些函式庫不是 macOS 內建的，其他 Mac 上會無法執行。"
  exit 1
fi
"$OUT/gs" --version
