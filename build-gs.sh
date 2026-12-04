#!/bin/bash
# 維護者用：從原始碼編譯不依賴 Homebrew 的 Ghostscript，輸出到 bin/gs。
# 產生的是 Apple 晶片＋Intel 的通用執行檔，只連結 macOS 系統函式庫。
# 需要 Xcode（或指令列工具）與 Rosetta；使用者安裝時不需要這些。
# 同時在 bin/ 產生 Ghostscript 的授權全文、第三方聲明與原始碼說明，隨 bin/gs 一起散布。
#
# 用法：./build-gs.sh [--licenses-only]
#   --licenses-only  只下載原始碼並重新產生 bin/ 的授權檔，不編譯 bin/gs
set -euo pipefail
cd "$(dirname "$0")"

GS_VERSION="10.08.0"
GS_TAG="gs10080"
URL="https://github.com/ArtifexSoftware/ghostpdl-downloads/releases/download/$GS_TAG/ghostscript-$GS_VERSION.tar.xz"
GS_SHA256="c20492bc8ebb96c87fa2e52a0926e1cda8cde95d66145e018ac713fed5da38cf"
MIN_MACOS="11.0"
CONFIGURE_ARGS=(--without-x --disable-cups --disable-dbus --disable-gtk
  --disable-fontconfig --without-libidn --without-libpaper --without-tesseract
  --without-ijs --without-pdftoraster)
# 編入 bin/gs 的第三方程式庫與資源：名稱|擷取方式|原始碼中的檔案|參數
#   file     整個檔案
#   section  從「參數」第一段標題那行起，到第二段標題的前一行（以 ; 分隔）
#   prefix   只取以「參數」開頭的行，並去掉該前綴與其後的一個空白
# 由 nm 確認 expat、IJS、leptonica／tesseract 沒有編入；ghostscript tarball 不含 JPEG XR。
# Resource 目錄（字型、CMap 等）會編進 bin/gs 的內建檔案系統。
THIRD_PARTY=(
  "FreeType|file|freetype/LICENSE.TXT|"
  "FreeType|file|freetype/docs/FTL.TXT|"
  "FreeType BDF driver|section|freetype/src/bdf/README|License;Credits"
  "FreeType PCF driver|section|freetype/src/pcf/README|License;Credits"
  "IJG libjpeg|section|jpeg/README|LEGAL ISSUES;REFERENCES"
  "OpenJPEG|file|openjpeg/LICENSE|"
  "Little CMS (lcms2mt)|file|lcms2mt/COPYING|"
  "libpng|file|libpng/LICENSE|"
  "zlib|file|zlib/LICENSE|"
  "libtiff|file|tiff/LICENSE.md|"
  "Brotli|file|brotli/LICENSE|"
  "jbig2dec|file|jbig2dec/LICENSE|"
  "Adobe CMap resources (Resource/CMap)|prefix|Resource/CMap/78-EUC-H|%%Copyright:"
  "Droid Sans Fallback font (Resource/CIDFSubst/DroidSansFallback.ttf)|file|DroidSansFallback.NOTICE|"
)
WORK="${TMPDIR:-/tmp}/sharp-print-gsbuild"
TARBALL="$WORK/ghostscript-$GS_VERSION.tar.xz"
OUT="$PWD/bin"

LICENSES_ONLY=0
case "${1:-}" in
  --licenses-only) LICENSES_ONLY=1 ;;
  "") ;;
  *) echo "用法：./build-gs.sh [--licenses-only]" >&2; exit 1 ;;
esac

mkdir -p "$WORK" "$OUT"
[ -f "$TARBALL" ] || curl -fL -o "$TARBALL" "$URL"
# 確認下載的是預期的官方原始碼；升級版本時一併更新 GS_SHA256
TARBALL_SHA256="$(shasum -a 256 "$TARBALL" | cut -d' ' -f1)"
[ "$TARBALL_SHA256" = "$GS_SHA256" ] \
  || { echo "原始碼的 SHA-256 不符：預期 ${GS_SHA256}，實際 ${TARBALL_SHA256}" >&2; exit 1; }

# 從原始碼複製授權全文、整理第三方程式庫聲明，並寫出原始碼說明。
# 第三方清單以實際編入 bin/gs 的程式庫為準（configure 參數見下方 build_arch）；
# 調整 configure 參數或升級版本時，要用 nm 確認清單是否仍正確。
write_license_files() {
  local src="$1"
  local notices="$OUT/THIRD-PARTY-NOTICES-ghostscript.txt"
  cp "$src/LICENSE" "$OUT/LICENSE-ghostscript.txt"
  cp "$src/doc/COPYING" "$OUT/COPYING-ghostscript.txt"

  {
    printf 'Third-party notices for the bundled Ghostscript %s (bin/gs)\n' "$GS_VERSION"
    printf '%s\n\n' '================================================================'
    printf '%s\n' \
      'bin/gs is Ghostscript, licensed under the GNU Affero General Public License' \
      'version 3 or later (see COPYING-ghostscript.txt and LICENSE-ghostscript.txt).' \
      'It was built from the unmodified upstream source tarball with the third-party' \
      'libraries bundled in that tarball, statically linked. The copyright notices and' \
      'license terms of those libraries follow, copied unaltered from the source tarball' \
      '(only the license section is taken from README files and CMap headers).' \
      '' \
      'jbig2dec and extract are Artifex components licensed under the GNU AGPL-3.0-or-later,' \
      'the same license as Ghostscript (see COPYING-ghostscript.txt).' \
      '' \
      'Each Adobe CMap file in Resource/CMap carries the same notice (copyright years' \
      'vary by file); the notice from Resource/CMap/78-EUC-H is reproduced below.' \
      '' \
      'This software is based in part on the work of the Independent JPEG Group.' \
      'Portions of this software are copyright (C) The FreeType Project' \
      '(www.freetype.org). All rights reserved.' \
      ''
  } >"$notices"

  local entry name mode f arg body
  for entry in "${THIRD_PARTY[@]}"; do
    IFS='|' read -r name mode f arg <<<"$entry"
    [ -f "$src/$f" ] || { echo "找不到第三方授權檔：$f" >&2; exit 1; }
    case "$mode" in
      file) body="$(cat "$src/$f")" ;;
      section) body="$(awk -v start="${arg%%;*}" -v end="${arg#*;}" \
                 '$0 == start { p = 1 } $0 == end { p = 0 } p' "$src/$f")" ;;
      prefix) body="$(grep -F -- "$arg" "$src/$f" | sed -E "s/^${arg} ?//")" ;;
      *) echo "不認得的擷取方式：$mode" >&2; exit 1 ;;
    esac
    # 擷取結果是空的，通常是上游改了檔名或標題文字
    [ -n "$body" ] || { echo "從 $f 擷取不到授權內容（${name}）" >&2; exit 1; }
    {
      printf '\n%s\n' '================================================================'
      printf '%s — %s\n' "$name" "$f"
      printf '%s\n\n' '================================================================'
      printf '%s\n' "$body"
    } >>"$notices"
  done

  cat >"$OUT/SOURCE-ghostscript.txt" <<EOT
bin/gs：Ghostscript ${GS_VERSION}（GNU AGPL-3.0-or-later）

原始碼（Corresponding Source）
  官方 tarball：${URL}
  SHA-256：${TARBALL_SHA256}
  Ghostscript 原始碼未經任何修改（unmodified）。

建置方式
  使用本專案的 build-gs.sh（與本檔一起放在安裝包內，也可在 GitHub 上對應版本的 tag 取得），
  在 macOS 上分別編譯 arm64 與 x86_64 後以 lipo 合併成通用執行檔。
  configure 參數：${CONFIGURE_ARGS[*]}
  使用 tarball 內附的第三方程式庫（靜態連結），只動態連結 macOS 系統函式庫。

授權檔
  COPYING-ghostscript.txt              GNU AGPL-3.0 全文（原始碼 doc/COPYING）
  LICENSE-ghostscript.txt              Ghostscript 授權說明（原始碼 LICENSE）
  THIRD-PARTY-NOTICES-ghostscript.txt  編入 bin/gs 的第三方程式庫授權與版權聲明

Source: ${URL}
SHA-256: ${TARBALL_SHA256}
The Ghostscript source code is unmodified. Build script: build-gs.sh.
EOT
}

if [ "$LICENSES_ONLY" = 1 ]; then
  src="$WORK/src-licenses"
  rm -rf "$src"
  mkdir -p "$src"
  tar -xJf "$TARBALL" -C "$src" --strip-components 1
  write_license_files "$src"
  echo "已更新 $OUT 的授權檔（未編譯 bin/gs）"
  exit 0
fi

rm -f "$OUT/gs"   # 編譯失敗時不留下舊的執行檔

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
      arch "-$arch" ./configure "${CONFIGURE_ARGS[@]}" >"$WORK/configure-$arch.log" 2>&1) \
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
write_license_files "$WORK/src-arm64"

echo
echo "完成：$OUT/gs"
lipo -info "$OUT/gs"
# 確認沒有連結到 Homebrew 等外部函式庫
if otool -L -arch all "$OUT/gs" | grep -E '^[[:space:]]+/' | grep -v -E '^[[:space:]]+(/usr/lib/|/System/)'; then
  echo "錯誤：上面這些函式庫不是 macOS 內建的，其他 Mac 上會無法執行。"
  exit 1
fi
"$OUT/gs" --version
