#!/bin/bash
# GitHub の main の最新をビルドして、Mac とペアリング済みの iPhone に入れる。
# 手元の作業中のブランチや変更には触らないよう、main は別の場所(worktree)に取ってビルドする。
#
#   scripts/install-device.sh          今すぐ入れる
#   scripts/install-device.sh --auto   定期実行用(scripts/schedule-install.sh が登録する)。次のときだけ入れる
#                                      - 前に入れてから 2 日たっていて、main が変わった
#                                      - 前に入れてから 5 日たった。無料のアカウントで入れたアプリは 7 日で起動できなくなるので、その前に入れ直す
#
# 入れる iPhone は、ペアリング済みの iPhone が 1 台ならそれを使う。2 台以上あるときは、
# 環境変数 WORKOUT_LOG_DEVICE に iPhone の名前か UDID を入れる。
# iPhone は USB でつなぐか、Xcode の Devices で「Connect via network」を入れて同じ Wi-Fi に置く
set -euo pipefail

# 定期実行では、スクリプトをファイルからではなく main から読んで回すので、リポジトリの場所を WORKOUT_LOG_REPO で受け取る
repo=${WORKOUT_LOG_REPO:-$(cd "$(dirname "$0")/.." && pwd)}
work="$HOME/Library/Caches/workout-log-device"
state="$HOME/Library/Caches/workout-log-device.last"
auto=false
[ "${1:-}" = --auto ] && auto=true

log() { echo "$(date '+%F %T') $*"; }
notify() { osascript -e "display notification \"$1\" with title \"筋トレ記録\"" >/dev/null 2>&1 || true; }

git -C "$repo" fetch --quiet origin main
head=$(git -C "$repo" rev-parse origin/main)

if $auto && [ -f "$state" ]; then
  read -r last_time last_commit < "$state"
  age=$(( $(date +%s) - last_time ))
  # 定期実行の間隔(6 時間)の分だけ早めに見て、2 日と 5 日の境目で次の回まで待たされないようにする
  if [ "$head" = "$last_commit" ] && [ $age -lt $(( 5 * 86400 - 6 * 3600 )) ]; then
    log "main が前に入れたときから変わっていないので、入れない"
    exit 0
  fi
  if [ $age -lt $(( 2 * 86400 - 6 * 3600 )) ]; then
    log "前に入れてから 2 日たっていないので、入れない"
    exit 0
  fi
fi

# 入れる iPhone を探す。つながっていない iPhone にはビルドしても入れられないので、先に見る
devices=$(mktemp)
trap 'rm -f "$devices"' EXIT
xcrun devicectl list devices --quiet --json-output "$devices" >/dev/null
udid=$(/usr/bin/python3 - "$devices" "${WORKOUT_LOG_DEVICE:-}" <<'EOF'
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
wanted = sys.argv[2]
found = [
    d for d in devices
    if d["hardwareProperties"].get("deviceType") == "iPhone"
    # シミュレーターも deviceType が iPhone で並ぶので、実機だけにする
    and d["hardwareProperties"].get("reality") == "physical"
    and d["connectionProperties"].get("pairingState") == "paired"
    and d["connectionProperties"].get("tunnelState") != "unavailable"
    and (not wanted or wanted in (d["deviceProperties"].get("name"), d["hardwareProperties"].get("udid")))
]
if len(found) == 1:
    print(found[0]["hardwareProperties"]["udid"])
EOF
)
if [ -z "$udid" ]; then
  log "入れられる iPhone が見つからない(つながっていないか、2 台以上ある)"
  # 定期実行では、iPhone が近くに無いだけのことが多いので、通知せずに次の回に任せる
  $auto || notify "iPhone が見つからず、入れられませんでした"
  exit 1
fi

if [ ! -f "$repo/Local.xcconfig" ]; then
  log "Local.xcconfig が無い。署名のチームの ID を書いて作る(docs/implementation.md の「動かす環境」)"
  notify "Local.xcconfig が無く、入れられませんでした"
  exit 1
fi

if [ -d "$work" ]; then
  git -C "$work" checkout --quiet --detach "$head"
else
  git -C "$repo" worktree add --quiet --detach "$work" "$head"
fi
cp "$repo/Local.xcconfig" "$work/"
cd "$work"

log "$(git log -1 --format='%h %s') をビルドする"
xcodegen generate --quiet
# Xcode から入れるときと同じ Debug でビルドする。署名は Xcode にサインインしているアカウントで、Xcode と同じく自動で行う
if ! xcodebuild build \
  -project WorkoutLog.xcodeproj -scheme WorkoutLog -configuration Debug \
  -destination "id=$udid" -derivedDataPath build \
  -allowProvisioningUpdates -quiet; then
  log "ビルドに失敗した"
  notify "ビルドに失敗しました。~/Library/Logs/workout-log-install.log を見てください"
  exit 1
fi

if ! xcrun devicectl device install app --quiet --device "$udid" build/Build/Products/Debug-iphoneos/WorkoutLog.app; then
  log "iPhone に入れられなかった"
  notify "iPhone に入れられませんでした。~/Library/Logs/workout-log-install.log を見てください"
  exit 1
fi

echo "$(date +%s) $head" > "$state"
log "入れた"
notify "最新のビルドを iPhone に入れました"
