#!/usr/bin/env bash
set -euo pipefail
SDK=${ANDROID_SDK_ROOT:-"$HOME/android-sdk"}
export ANDROID_HOME="$SDK" ANDROID_SDK_ROOT="$SDK"
export ANDROID_AVD_HOME=${ANDROID_AVD_HOME:-"$HOME/.android/avd"}
export PATH="$SDK/cmdline-tools/latest/bin:$SDK/platform-tools:$SDK/emulator:$PATH"
mkdir -p "$SDK" "$ANDROID_AVD_HOME" "$HOME/.android"
if ! command -v sdkmanager >/dev/null 2>&1 && [ ! -x "$SDK/cmdline-tools/latest/bin/sdkmanager" ]; then
  sudo apt-get update
  sudo apt-get install -y curl unzip
  mkdir -p /tmp/cmdline-tools
  curl -fsSL https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -o /tmp/cmdline-tools.zip
  unzip -q /tmp/cmdline-tools.zip -d /tmp/cmdline-tools
  mkdir -p "$SDK/cmdline-tools"
  rm -rf "$SDK/cmdline-tools/latest"
  mv /tmp/cmdline-tools/cmdline-tools "$SDK/cmdline-tools/latest"
fi
export PATH="$SDK/cmdline-tools/latest/bin:$SDK/platform-tools:$SDK/emulator:$PATH"
echo 'y' | sdkmanager --sdk_root="$SDK" --licenses >/dev/null
sdkmanager --sdk_root="$SDK" \
  'platform-tools' 'platforms;android-35' 'build-tools;35.0.0' 'emulator' \
  'system-images;android-34;google_apis;x86_64'
if ! avdmanager list avd -c | grep -qx keyport-ci; then
  echo 'no' | avdmanager create avd -n keyport-ci -k 'system-images;android-34;google_apis;x86_64' -d pixel_6 --force
fi
printf 'KeyPort SDK and API 34 Pixel 6 AVD are ready.\n'
printf 'For new shells: export ANDROID_HOME=%q ANDROID_SDK_ROOT=%q ANDROID_AVD_HOME=%q PATH="%s/cmdline-tools/latest/bin:%s/platform-tools:%s/emulator:$PATH"\n' "$SDK" "$SDK" "$ANDROID_AVD_HOME" "$SDK" "$SDK" "$SDK"
