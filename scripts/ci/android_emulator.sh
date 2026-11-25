#!/usr/bin/env bash
set -euo pipefail

sdkmanager="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
avdmanager="$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager"
image='system-images;android-35;google_apis;x86_64'
"$sdkmanager" --install 'platforms;android-36' 'build-tools;36.0.0' \
    'ndk;28.2.13676358' 'platform-tools' 'emulator' "$image"

[[ -c /dev/kvm ]] || { echo 'This runner has no KVM support' >&2; exit 1; }
sudo chmod 0666 /dev/kvm
echo no | "$avdmanager" create avd --force --name glassledger_ci --package "$image" --device pixel_6
adb start-server
nohup "$ANDROID_HOME/emulator/emulator" -avd glassledger_ci \
    -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader \
    > "$RUNNER_TEMP/glassledger-emulator.log" 2>&1 < /dev/null &

timeout 240 adb wait-for-device
for ((attempt=0; attempt<120; attempt++)); do
    if [[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" == 1 ]]; then
        adb shell input keyevent 82
        adb shell settings put global window_animation_scale 0
        adb shell settings put global transition_animation_scale 0
        adb shell settings put global animator_duration_scale 0
        exit 0
    fi
    sleep 2
done
echo 'Android emulator boot timed out.' >&2
exit 1
