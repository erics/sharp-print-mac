#!/bin/bash
# 移除「用 SHARP 列印」，包含內附的 Ghostscript（裝在 Application Support/SharpPrint/bin）
rm -rf "$HOME/Library/Services/用 SHARP 列印.workflow"
rm -f "$HOME/Library/PDF Services/用 SHARP 列印"
rm -rf "$HOME/Library/PDF Services/用 SHARP 列印.workflow"
rm -rf "$HOME/Library/Application Support/SharpPrint"
/usr/libexec/PlistBuddy -c 'Delete :NSServicesStatus:"(null) - 用 SHARP 列印 - runWorkflowAsService"' \
  "$HOME/Library/Preferences/pbs.plist" 2>/dev/null || true
/System/Library/CoreServices/pbs -update 2>/dev/null || true
echo "已移除「用 SHARP 列印」。"
