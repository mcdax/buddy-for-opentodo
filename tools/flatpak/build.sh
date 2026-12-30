#!/usr/bin/env bash
# Packs an already built Buddy into a Flatpak bundle for local testing.
#
#   npm run tauri -- build --no-bundle
#   tools/flatpak/build.sh
#   flatpak install --user target/flatpak/buddy-for-opentodo.flatpak
#
# Needs flatpak and desktop-file-utils.
set -euo pipefail

cd "$(dirname "$0")/../.."

id=io.github.giba0.buddy
runtime=51
arch=$(flatpak --default-arch)
out=target/flatpak
app=$out/app

rm -rf "$out"
mkdir -p "$app/files" "$app/var/tmp"

# GTK reports the program name as the Wayland app ID, so it has to match the desktop file.
install -Dm755 target/release/buddy-for-opentodo "$app/files/bin/$id"
install -Dm644 tools/flatpak/fonts.conf "$app/files/etc/fonts.conf"
install -Dm644 "tools/flatpak/$id.desktop" "$app/files/share/applications/$id.desktop"
desktop-file-validate "$app/files/share/applications/$id.desktop"

icons=$app/files/share/icons/hicolor
install -Dm644 src-tauri/icons/32x32.png "$icons/32x32/apps/$id.png"
install -Dm644 src-tauri/icons/128x128.png "$icons/128x128/apps/$id.png"
install -Dm644 src-tauri/icons/128x128@2x.png "$icons/256x256/apps/$id.png"

cat > "$app/metadata" <<EOF
[Application]
name=$id
runtime=org.gnome.Platform/$arch/$runtime
sdk=org.gnome.Sdk/$arch/$runtime
EOF

# StatusNotifierWatcher shows the tray icon; secrets stores the token in the system keyring.
# pulseaudio is the microphone for dictating in Quick Add.
flatpak build-finish "$app" \
  --command="$id" \
  --env=FONTCONFIG_FILE=/app/etc/fonts.conf \
  --share=network \
  --share=ipc \
  --socket=wayland \
  --socket=fallback-x11 \
  --socket=pulseaudio \
  --device=dri \
  --talk-name=org.kde.StatusNotifierWatcher \
  --talk-name=org.freedesktop.secrets

flatpak build-export "$out/repo" "$app"
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
  "$out/repo" "$out/buddy-for-opentodo.flatpak" "$id"
