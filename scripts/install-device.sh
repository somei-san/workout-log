#!/bin/bash
# GitHub の main の最新をビルドして、Mac とペアリング済みの iPhone に入れる。
# 手元の作業中のブランチや変更には触らないよう、main は別の場所(worktree)に取ってビルドする。
#
#   scripts/install-device.sh          今すぐ入れる
#   scripts/install-device.sh --auto   定期実行用(scripts/schedule-install.sh が登録する)。次のときだけ入れる
#                                      - 署名の期限まで 2 日を切った
#                                      - 前に入れてから 2 日たっていて、main が変わった
#
# 無料のアカウントで署名したアプリは、署名のプロファイルを作ってから 7 日で起動できなくなる。
# 入れた日からではないので、入れ直しても、Xcode が前のプロファイルを使い回すと期限は延びない。
# 期限が近いときは、プロファイルを消して Xcode に作り直させてからビルドする。
#
# 入れる iPhone は、ペアリング済みの iPhone が 1 台ならそれを使う。2 台以上あるときは、
# 環境変数 WORKOUT_LOG_DEVICE に iPhone の名前か UDID を入れる。
# iPhone は USB でつなぐか、Xcode の Devices で「Connect via network」を入れて同じ Wi-Fi に置く
set -euo pipefail

# 定期実行では、スクリプトをファイルからではなく main から読んで回すので、リポジトリの場所を WORKOUT_LOG_REPO で受け取る
repo=${WORKOUT_LOG_REPO:-$(cd "$(dirname "$0")/.." && pwd)}
work="$HOME/Library/Caches/workout-log-device"
state="$HOME/Library/Caches/workout-log-device.last"
app="$work/build/Build/Products/Debug-iphoneos/WorkoutLog.app"
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
auto=false
[ "${1:-}" = --auto ] && auto=true

log() { echo "$(date '+%F %T') $*"; }
notify() { osascript -e "display notification \"$1\" with title \"筋トレ記録\"" >/dev/null 2>&1 || true; }
# 前にビルドしたアプリの署名プロファイルから、キーの値を読む
profile_value() { security cms -D -i "$app/embedded.mobileprovision" 2>/dev/null | plutil -extract "$1" raw -o - -; }

git -C "$repo" fetch --quiet origin main
head=$(git -C "$repo" rev-parse origin/main)

# Mac がスリープしていて 1 日以上回らないこともあるので、2 日前から作り直す
renew=true
if [ -f "$app/embedded.mobileprovision" ]; then
  expiry=$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$(profile_value ExpirationDate)" +%s)
  [ $(( expiry - $(date +%s) )) -lt $(( 2 * 86400 )) ] || renew=false
fi

if $auto && ! $renew && [ -f "$state" ]; then
  read -r last_time last_commit < "$state"
  age=$(( $(date +%s) - last_time ))
  if [ "$head" = "$last_commit" ]; then
    log "main が前に入れたときから変わっておらず、署名の期限もまだ先なので、入れない"
    exit 0
  fi
  # 定期実行の間隔(6 時間)の分だけ早めに見て、2 日の境目で次の回まで待たされないようにする
  if [ $age -lt $(( 2 * 86400 - 6 * 3600 )) ]; then
    log "前に入れてから 2 日たっていないので、入れない"
    exit 0
  fi
fi

# 定期実行で失敗を知らせるのは、署名の期限が近いときだけにする。それ以外は iPhone が近くに無いだけのことが多く、次の回に任せる
fail() {
  log "$1"
  if ! $auto || $renew; then notify "$2"; fi
  exit 1
}

# 入れる iPhone を探す。一覧で unavailable と出ていても、同じ Wi-Fi にいれば入れられるので、候補から外さない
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
    and (not wanted or wanted in (d["deviceProperties"].get("name"), d["hardwareProperties"].get("udid")))
]
if len(found) == 1:
    print(found[0]["hardwareProperties"]["udid"])
EOF
)
[ -n "$udid" ] || fail "入れられる iPhone が見つからない(ペアリングしていないか、2 台以上ある)" "iPhone が見つからず、入れられませんでした"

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
xcodegen generate --quiet

# コマンドラインの xcodebuild はプロファイルを作れない(No Accounts で落ちる)。
# 開いている Xcode は、プロファイルが消えるとすぐ作り直すので、Xcode にプロジェクトを開かせて任せる
if $renew && [ -f "$app/embedded.mobileprovision" ]; then
  log "署名の期限が近いので、Xcode に署名のプロファイルを作り直させる"
  grep -la "$(profile_value Entitlements.application-identifier)" "$profiles"/*.mobileprovision 2>/dev/null | xargs -I{} rm -f {} || true
  open -g -a Xcode WorkoutLog.xcodeproj
  for _ in $(seq 60); do
    [ -n "$(find "$profiles" -name '*.mobileprovision' -newer "$devices" 2>/dev/null)" ] && break
    sleep 2
  done
  [ -n "$(find "$profiles" -name '*.mobileprovision' -newer "$devices" 2>/dev/null)" ] ||
    fail "Xcode が署名のプロファイルを作り直さなかった" "署名の期限が近いのに作り直せませんでした。Xcode で実機向けに 1 回ビルドしてください"
fi

log "$(git log -1 --format='%h %s') をビルドする"
# Xcode から入れるときと同じ Debug でビルドする。iPhone が unavailable でもビルドできるよう、実行先は iOS 全般にする
xcodebuild build \
  -project WorkoutLog.xcodeproj -scheme WorkoutLog -configuration Debug \
  -destination generic/platform=iOS -derivedDataPath build \
  -allowProvisioningUpdates -quiet || {
  log "ビルドに失敗した"
  notify "ビルドに失敗しました。~/Library/Logs/workout-log-install.log を見てください"
  exit 1
}

xcrun devicectl device install app --quiet --device "$udid" "$app" ||
  fail "iPhone に入れられなかった" "iPhone に入れられませんでした。ロックを外して、Mac と同じ Wi-Fi に置いてください"

echo "$(date +%s) $head" > "$state"
log "入れた(署名の期限は $(profile_value ExpirationDate))"
notify "最新のビルドを iPhone に入れました"
