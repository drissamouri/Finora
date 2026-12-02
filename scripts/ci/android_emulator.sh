#!/usr/bin/env bash
set -euo pipefail

sdkmanager="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
avdmanager="$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager"
image='system-images;android-35;google_apis;x86_64'

# The hosted image preinstalls large SDKs that this job does not use.
if [[ ${GITHUB_ACTIONS:-} == true && ${ImageOS:-} == ubuntu24 ]]; then
    sudo rm -rf -- /usr/share/dotnet /usr/local/.ghcup /opt/ghc /usr/local/share/boost
    for ndk in "$ANDROID_HOME"/ndk/*; do
        if [[ -d "$ndk" && "${ndk##*/}" != 28.2.13676358 ]]; then
            sudo rm -rf -- "$ndk"
        fi
    done
fi
df -h "$RUNNER_TEMP" "$ANDROID_HOME"

"$sdkmanager" --install 'platforms;android-36' 'build-tools;36.0.0' \
    'ndk;28.2.13676358' 'platform-tools' 'emulator' "$image"

export PATH="$ANDROID_HOME/platform-tools:$PATH"
echo "$ANDROID_HOME/platform-tools" >> "$GITHUB_PATH"
export ANDROID_AVD_HOME="$RUNNER_TEMP/finora-avd"
mkdir -p "$ANDROID_AVD_HOME"

[[ -c /dev/kvm ]] || { echo 'This runner has no KVM support' >&2; exit 1; }
sudo chmod 0666 /dev/kvm
echo no | "$avdmanager" create avd --force --name finora_ci --package "$image" \
    --device pixel_6 --path "$ANDROID_AVD_HOME/finora_ci.avd"
emulator="$ANDROID_HOME/emulator/emulator"
log="$RUNNER_TEMP/finora-emulator.log"
"$emulator" -list-avds | grep -Fx finora_ci
"$emulator" -accel-check
timeout 20 adb start-server
nohup "$emulator" -avd finora_ci -port 5554 \
    -no-window -noaudio -no-boot-anim -no-snapshot -gpu swiftshader_indirect \
    -no-metrics -partition-size 2048 -memory 1536 \
    -camera-back none -camera-front none > "$log" 2>&1 < /dev/null &
emulator_pid=$!

deadline=$((SECONDS + 300))
while ((SECONDS < deadline)); do
    if ! kill -0 "$emulator_pid" 2>/dev/null; then
        echo 'Android emulator exited during startup.' >&2
        tail -n 100 "$log" >&2
        exit 1
    fi
    if [[ "$(timeout 5 adb -s emulator-5554 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; then
        timeout 20 adb -s emulator-5554 shell locksettings set-disabled true
        timeout 20 adb -s emulator-5554 shell svc power stayon true
        timeout 20 adb -s emulator-5554 shell settings put system screen_off_timeout 2147483647
        timeout 20 adb -s emulator-5554 shell input keyevent KEYCODE_WAKEUP
        timeout 20 adb -s emulator-5554 shell wm dismiss-keyguard
        timeout 20 adb -s emulator-5554 shell input keyevent KEYCODE_MENU
        timeout 20 adb -s emulator-5554 shell settings put global window_animation_scale 0
        timeout 20 adb -s emulator-5554 shell settings put global transition_animation_scale 0
        timeout 20 adb -s emulator-5554 shell settings put global animator_duration_scale 0
        exit 0
    fi
    sleep 2
done
echo 'Android emulator boot timed out.' >&2
timeout 10 adb devices -l || true
tail -n 100 "$log" >&2
exit 1
