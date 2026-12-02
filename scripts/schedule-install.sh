#!/bin/bash
# scripts/install-device.sh --auto を 6 時間おきに回すよう、launchd に登録する。
# 回すのは、手元で checkout しているブランチのファイルではなく、GitHub の main にあるスクリプト。
# 手元で別のブランチを作業中でも、main で直したスクリプトがすぐ効くようにするため。
# Mac がスリープしていた間の回は、起きたときにまとめて 1 回回る。ログは ~/Library/Logs/workout-log-install.log
#
#   scripts/schedule-install.sh           登録する(登録し直すときも同じ)
#   scripts/schedule-install.sh --remove  登録を外す
set -euo pipefail

repo=${WORKOUT_LOG_REPO:-$(cd "$(dirname "$0")/.." && pwd)}
label=io.github.somei-san.workout-log.install
plist="$HOME/Library/LaunchAgents/$label.plist"

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
if [ "${1:-}" = --remove ]; then
  rm -f "$plist"
  echo "登録を外した"
  exit 0
fi

# launchd から回すと PATH が短く、Homebrew で入れた xcodegen が見つからないので、今の PATH を渡す
mkdir -p "$(dirname "$plist")"
cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>-c</string>
    <string>git -C "\$WORKOUT_LOG_REPO" fetch --quiet origin main &amp;&amp; exec /bin/bash -c "\$(git -C "\$WORKOUT_LOG_REPO" show origin/main:scripts/install-device.sh)" install-device.sh --auto</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>$PATH</string>
    <key>WORKOUT_LOG_REPO</key><string>$repo</string>
  </dict>
  <key>StartInterval</key><integer>21600</integer>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/workout-log-install.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/workout-log-install.log</string>
</dict>
</plist>
EOF
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "登録した。6 時間おきに回る"
