#!/bin/bash
sleep 10
CFG="/mnt/c/Users/muamm/AppData/Roaming/Claude/claude_desktop_config.json"
NEW="/mnt/c/Users/muamm/Desktop/claude_desktop_config.NEW.json"
BAK="/mnt/c/Users/muamm/AppData/Roaming/Claude/claude_desktop_config.backup-$(date +%Y%m%d-%H%M%S).json"
cp "$CFG" "$BAK"
/mnt/c/Windows/System32/taskkill.exe /F /IM claude.exe /T
sleep 5
cp "$NEW" "$CFG"
grep -q spark-pay "$CFG" && rm -f "$NEW" /mnt/c/Users/muamm/Desktop/Wire-SparkPay-MCP.bat
sleep 1
/mnt/c/Windows/System32/cmd.exe /c start "" "C:\Users\muamm\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Claude.lnk"
