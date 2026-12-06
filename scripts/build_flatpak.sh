#!/usr/bin/env bash
set -euo pipefail

# Build a standalone Flatpak bundle (.flatpak) for Anx Remix from the Flutter Linux release bundle.
# Usage:
#   ./scripts/build_flatpak.sh                  # Build Flutter Linux release + .flatpak bundle
#   ./scripts/build_flatpak.sh --skip-build     # Reuse existing build/linux/x64/release/bundle
#   ./scripts/build_flatpak.sh --install        # Also install the generated .flatpak for the current user
#   RUNTIME_VERSION=47 ./scripts/build_flatpak.sh

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_ID="com.pitufus.anx_remix"
BINARY_NAME="anx_remix"
RUNTIME="org.gnome.Platform"
SDK="org.gnome.Sdk"
RUNTIME_VERSION="${RUNTIME_VERSION:-51}"

SKIP_BUILD=false
DO_INSTALL=false

for arg in "$@"; do
  case "$arg" in
    --skip-build) SKIP_BUILD=true ;;
    --install) DO_INSTALL=true ;;
    -h|--help)
      sed -n '3,9p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

# Locate Flutter binary
FLUTTER_BIN="$(command -v flutter || true)"
if [ -z "$FLUTTER_BIN" ] && [ -x "/opt/flutter/bin/flutter" ]; then
  FLUTTER_BIN="/opt/flutter/bin/flutter"
fi

# Check required Flatpak tools
if ! command -v flatpak >/dev/null 2>&1; then
  echo "Error: 'flatpak' is not installed." >&2
  exit 1
fi
if ! command -v flatpak-builder >/dev/null 2>&1; then
  echo "Error: 'flatpak-builder' is not installed." >&2
  echo "Install it first, e.g.:" >&2
  echo "  Arch/CachyOS: sudo pacman -S flatpak-builder" >&2
  echo "  Fedora:       sudo dnf install flatpak-builder" >&2
  echo "  Debian/Ubuntu: sudo apt install flatpak-builder" >&2
  exit 1
fi

# Read version from pubspec.yaml (e.g., 1.16.1+6)
VERSION="$(grep -E '^version:' "$REPO_DIR/pubspec.yaml" | head -n 1 | awk '{print $2}' | tr -d '\r')"
VERSION="${VERSION:-0.0.0}"
APPSTREAM_VERSION="${VERSION%%+*}"

BUILD_DIR="$REPO_DIR/build/flatpak"
STAGE_DIR="$BUILD_DIR/stage"
FLATPAK_BUILD_DIR="$BUILD_DIR/build-dir"
OSTREE_REPO="$BUILD_DIR/repo"
RELEASE_BUNDLE="$REPO_DIR/build/linux/x64/release/bundle"
OUTPUT_FLATPAK="$REPO_DIR/Anx_Remix-${VERSION}-x86_64.flatpak"

if [ "$SKIP_BUILD" = false ]; then
  if [ -z "$FLUTTER_BIN" ]; then
    echo "Error: 'flutter' not found in PATH or /opt/flutter/bin/flutter." >&2
    exit 1
  fi
  echo "=== [1/5] Building Flutter Linux release ($VERSION) ==="
  (cd "$REPO_DIR" && "$FLUTTER_BIN" build linux --release)
else
  echo "=== [1/5] Skipping Flutter build (--skip-build) ==="
fi

if [ ! -x "$RELEASE_BUNDLE/$BINARY_NAME" ]; then
  echo "Error: Linux release bundle not found at $RELEASE_BUNDLE/$BINARY_NAME" >&2
  echo "Run without --skip-build first." >&2
  exit 1
fi

echo "=== [2/5] Checking Flatpak runtime ($RUNTIME//$RUNTIME_VERSION) ==="
if ! flatpak info --user "$RUNTIME//$RUNTIME_VERSION" >/dev/null 2>&1 || \
   ! flatpak info --user "$SDK//$RUNTIME_VERSION" >/dev/null 2>&1; then
  echo "Installing $RUNTIME//$RUNTIME_VERSION and $SDK//$RUNTIME_VERSION from flathub (user)..."
  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  flatpak install --user -y flathub "$RUNTIME//$RUNTIME_VERSION" "$SDK//$RUNTIME_VERSION"
fi

echo "=== [3/5] Preparing Flatpak staging files ==="
rm -rf "$STAGE_DIR" "$FLATPAK_BUILD_DIR"
mkdir -p "$STAGE_DIR/bundle/lib"

cp -a "$RELEASE_BUNDLE/." "$STAGE_DIR/bundle/"
cp "$REPO_DIR/web/icons/Icon-512.png" "$STAGE_DIR/${APP_ID}.png"

# Bundle WPE WebKit helper processes (WPEWebProcess / WPENetworkProcess)
if [ -d "/usr/lib/wpe-webkit-2.0" ]; then
  mkdir -p "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0"
  cp -a /usr/lib/wpe-webkit-2.0/. "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0/"
fi

# Collect list of libraries already provided by the Flatpak runtime
RUNTIME_LIBS_FILE="$BUILD_DIR/runtime_libs.txt"
flatpak run --user --command=sh "$RUNTIME//$RUNTIME_VERSION" -c \
  'find /usr/lib/x86_64-linux-gnu /lib/x86_64-linux-gnu -maxdepth 2 \( -type f -o -type l \) -name "*.so*" -printf "%f\n" 2>/dev/null' \
  | sort -u > "$RUNTIME_LIBS_FILE"

# Seed WPE WebKit shared libraries (not provided by org.gnome.Platform)
for lib_pattern in \
  /usr/lib/libWPEWebKit-2.0.so* \
  /usr/lib/libwpe-1.0.so* \
  /usr/lib/libWPEBackend-*.so* \
  /usr/lib64/libWPEWebKit-2.0.so* \
  /usr/lib64/libwpe-1.0.so* \
  /usr/lib/x86_64-linux-gnu/libWPEWebKit-2.0.so* \
  /usr/lib/x86_64-linux-gnu/libwpe-1.0.so*; do
  if [ -e "$lib_pattern" ]; then
    cp -a "$lib_pattern" "$STAGE_DIR/bundle/lib/"
  fi
done

# Relocate hardcoded /usr/lib/wpe-webkit-2.0 -> /app/lib/wpe-webkit-2.0 (exact same 23-byte length)
# in the staged libWPEWebKit binary so WPEWebProcess/WPENetworkProcess spawn inside /app/lib.
for wpe_so in "$STAGE_DIR/bundle/lib"/libWPEWebKit-2.0.so*; do
  if [ -f "$wpe_so" ] && [ ! -L "$wpe_so" ]; then
    python3 -c '
import sys
p = sys.argv[1]
data = open(p, "rb").read()
patched = data.replace(b"/usr/lib/wpe-webkit-2.0", b"/app/lib/wpe-webkit-2.0")
if patched != data:
    open(p, "wb").write(patched)
' "$wpe_so"
  fi
done

# Bundle espeak-ng for offline System TTS inside the Flatpak sandbox
if [ -x /usr/bin/espeak-ng ] && [ -d /usr/share/espeak-ng-data ]; then
  echo "Bundling espeak-ng and voice data for System TTS..."
  mkdir -p "$STAGE_DIR/bundle/bin" "$STAGE_DIR/bundle/share"
  cp -L /usr/bin/espeak-ng "$STAGE_DIR/bundle/bin/espeak-ng"
  cp -a /usr/share/espeak-ng-data "$STAGE_DIR/bundle/share/espeak-ng-data"
fi

# Transitively bundle any remaining host shared libraries missing from the Flatpak runtime
echo "Resolving transitive shared libraries against $RUNTIME//$RUNTIME_VERSION..."
for _pass in 1 2 3; do
  COPIED_ANY=false
  while IFS= read -r line; do
    soname="$(echo "$line" | awk '{print $1}')"
    libpath="$(echo "$line" | awk '{print $3}')"
    [ -z "$soname" ] || [ -z "$libpath" ] || [ ! -e "$libpath" ] && continue
    # Skip core libc/GL/display libs and absolute loader paths that must come from the Flatpak runtime
    case "$soname" in
      /*|linux-vdso*|ld-linux*|libc.so*|libm.so*|libdl.so*|libpthread.so*|librt.so*|libresolv.so*|libstdc++.so*|libgcc_s.so*|libGL*.so*|libEGL*.so*|libGLES*.so*|libvulkan*.so*|libdrm*.so*|libgbm*.so*|libwayland*.so*|libX11*.so*|libxcb*.so*)
        continue
        ;;
    esac
    if ! grep -Fxq "$soname" "$RUNTIME_LIBS_FILE" && [ ! -e "$STAGE_DIR/bundle/lib/$soname" ]; then
      cp -L "$libpath" "$STAGE_DIR/bundle/lib/$soname"
      COPIED_ANY=true
    fi
  done < <(
    LD_LIBRARY_PATH="$STAGE_DIR/bundle/lib" ldd \
      "$STAGE_DIR/bundle/$BINARY_NAME" \
      "$STAGE_DIR/bundle/bin/"* \
      "$STAGE_DIR/bundle/lib/"*.so* \
      "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0/"* 2>/dev/null \
      | grep "=>" | sort -u
  )
  [ "$COPIED_ANY" = false ] && break
done

# Wrap ONLY WPEWebProcess so it produces SHM pixel buffers (uploaded to Flutter's
# hardware GPU texture via InAppWebViewEGLTexture) without forcing LIBGL_ALWAYS_SOFTWARE
# onto the main Flutter process (which stays 100% hardware-accelerated via Skia OpenGL).
if [ -x "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0/WPEWebProcess" ]; then
  mv "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0/WPEWebProcess" \
     "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0/WPEWebProcess.bin"
  cat << 'WPEEOF' > "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0/WPEWebProcess"
#!/bin/sh
export LIBGL_ALWAYS_SOFTWARE=1
export WEBKIT_DISABLE_DMABUF_RENDERER=1
exec /app/lib/wpe-webkit-2.0/WPEWebProcess.bin "$@"
WPEEOF
  chmod +x "$STAGE_DIR/bundle/libexec/wpe-webkit-2.0/WPEWebProcess"
fi

# Launcher script inside Flatpak sandbox
cat << 'EOF' > "$STAGE_DIR/anx-remix-launcher.sh"
#!/bin/bash
export LD_LIBRARY_PATH="/app/anx_remix/lib:${LD_LIBRARY_PATH:-}"

if [ -d "/app/lib/wpe-webkit-2.0" ]; then
  export WEBKIT_EXEC_PATH="/app/lib/wpe-webkit-2.0"
fi

if [ -d "/app/share/espeak-ng-data" ]; then
  export ESPEAK_DATA_PATH="/app/share/espeak-ng-data"
fi

# Nested bubblewrap sandbox is unavailable inside Flatpak
export WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1

# Match Wayland backend on Wayland sessions (Hyprland, GNOME, etc.)
if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
  export GDK_BACKEND=wayland
fi

# Negotiate SHM buffers between WPEWebProcess (wrapped with LIBGL_ALWAYS_SOFTWARE=1)
# and Flutter's hardware-accelerated Skia OpenGL texture (InAppWebViewEGLTexture).
if [ -z "${WEBKIT_DISABLE_DMABUF_RENDERER:-}" ]; then
  export WEBKIT_DISABLE_DMABUF_RENDERER=1
fi

# Persist native stdout/stderr (WPE WebKit, GTK, GL, GStreamer, TTS)
# to runtime.log (with 1-session rotation) while still printing to terminal.
LOG_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/anx_remix"
mkdir -p "$LOG_DIR" 2>/dev/null || true
RUNTIME_LOG="$LOG_DIR/runtime.log"
if [ -f "$RUNTIME_LOG" ]; then
  mv -f "$RUNTIME_LOG" "${RUNTIME_LOG}.1" 2>/dev/null || true
fi
{
  echo "=== Anx Remix launch: $(date -Iseconds) ==="
  echo "GDK_BACKEND=${GDK_BACKEND:-} WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-} WPE_DRM_DEVICE=${WPE_DRM_DEVICE:-} WEBKIT_DISABLE_DMABUF_RENDERER=${WEBKIT_DISABLE_DMABUF_RENDERER:-} ESPEAK_DATA_PATH=${ESPEAK_DATA_PATH:-}"
} > "$RUNTIME_LOG" 2>/dev/null || true

exec > >(tee -a "$RUNTIME_LOG") 2>&1
exec /app/anx_remix/anx_remix "$@"
EOF
chmod +x "$STAGE_DIR/anx-remix-launcher.sh"

# XDG Desktop Portal zenity shim (Python3 + GTK3 FileChooserNative built into org.gnome.Platform)
# Enables Flutter file_picker to open native host file dialogs inside the Flatpak sandbox.
cat << 'EOF' > "$STAGE_DIR/zenity-portal.py"
#!/usr/bin/env python3
import os
import sys
import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gtk  # noqa: E402


def main() -> int:
    args = sys.argv[1:]
    title = "Select File"
    save = False
    directory = False
    multiple = False
    filename = None
    separator = "|"
    filters = []

    i = 0
    while i < len(args):
        arg = args[i]
        if arg == "--title" and i + 1 < len(args):
            title = args[i + 1]
            i += 2
            continue
        if arg.startswith("--title="):
            title = arg.split("=", 1)[1]
        elif arg == "--save":
            save = True
        elif arg == "--directory":
            directory = True
        elif arg == "--multiple":
            multiple = True
        elif arg.startswith("--filename="):
            filename = arg.split("=", 1)[1]
        elif arg == "--filename" and i + 1 < len(args):
            filename = args[i + 1]
            i += 2
            continue
        elif arg.startswith("--separator="):
            separator = arg.split("=", 1)[1]
        elif arg.startswith("--file-filter="):
            filters.append(arg.split("=", 1)[1])
        i += 1

    if save:
        action = Gtk.FileChooserAction.SAVE
    elif directory:
        action = Gtk.FileChooserAction.SELECT_FOLDER
    else:
        action = Gtk.FileChooserAction.OPEN

    dialog = Gtk.FileChooserNative.new(title, None, action, None, None)
    if multiple and action == Gtk.FileChooserAction.OPEN:
        dialog.set_select_multiple(True)

    if filename:
        if os.path.isdir(filename):
            dialog.set_current_folder(filename)
        else:
            parent = os.path.dirname(filename)
            base = os.path.basename(filename)
            if parent and os.path.isdir(parent):
                dialog.set_current_folder(parent)
            if save and base:
                dialog.set_current_name(base)

    for raw_filter in filters:
        f = Gtk.FileFilter()
        if "|" in raw_filter:
            name, patterns = raw_filter.split("|", 1)
            f.set_name(name.strip())
        else:
            patterns = raw_filter
            f.set_name(patterns.strip())
        for pat in patterns.split():
            pat = pat.strip()
            if pat:
                f.add_pattern(pat)
        dialog.add_filter(f)

    response = dialog.run()
    paths = []
    if response == Gtk.ResponseType.ACCEPT:
        if multiple and action == Gtk.FileChooserAction.OPEN:
            paths = dialog.get_filenames()
        else:
            p = dialog.get_filename()
            if p:
                paths = [p]
    dialog.destroy()

    if paths:
        sys.stdout.write(separator.join(paths) + "\n")
        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
EOF
chmod +x "$STAGE_DIR/zenity-portal.py"

# Desktop entry
cat << EOF > "$STAGE_DIR/${APP_ID}.desktop"
[Desktop Entry]
Name=Anx Remix
Comment=A clean, modern e-book reader with AI, TTS, and reading statistics.
Exec=anx-remix %U
Icon=${APP_ID}
Type=Application
Terminal=false
Categories=Office;Viewer;Education;
MimeType=application/epub+zip;application/pdf;text/markdown;text/plain;
StartupWMClass=${BINARY_NAME}
EOF

# AppStream metainfo
cat << EOF > "$STAGE_DIR/${APP_ID}.metainfo.xml"
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>${APP_ID}</id>
  <name>Anx Remix</name>
  <summary>Modern multi-format e-book reader with AI, TTS, and statistics</summary>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <launchable type="desktop-id">${APP_ID}.desktop</launchable>
  <description>
    <p>Anx Remix is a modern e-book reader supporting EPUB, PDF, MOBI, AZW3, FB2, TXT, and Markdown with KaTeX, Mermaid diagrams, Text-to-Speech, AI assistance, WebDAV sync, and reading analytics.</p>
  </description>
  <releases>
    <release version="${APPSTREAM_VERSION}" date="$(date +%Y-%m-%d)"/>
  </releases>
</component>
EOF

# Flatpak manifest
cat << EOF > "$STAGE_DIR/${APP_ID}.yml"
app-id: ${APP_ID}
runtime: ${RUNTIME}
runtime-version: '${RUNTIME_VERSION}'
sdk: ${SDK}
command: anx-remix
finish-args:
  - --share=ipc
  - --share=network
  - --socket=fallback-x11
  - --socket=wayland
  - --socket=pulseaudio
  - --device=dri
  - --filesystem=xdg-documents
  - --filesystem=xdg-download
  - --talk-name=org.freedesktop.Notifications
  - --talk-name=org.freedesktop.portal.Desktop
  - --talk-name=org.freedesktop.secrets
  - --system-talk-name=org.freedesktop.UPower
modules:
  - name: anx_remix
    buildsystem: simple
    build-commands:
      - mkdir -p /app/anx_remix /app/bin /app/lib /app/share/applications /app/share/metainfo /app/share/icons/hicolor/512x512/apps
      - cp -a bundle/. /app/anx_remix/
      - if [ -d bundle/libexec/wpe-webkit-2.0 ]; then cp -a bundle/libexec/wpe-webkit-2.0 /app/lib/wpe-webkit-2.0; fi
      - if [ -x bundle/bin/espeak-ng ]; then install -Dm755 bundle/bin/espeak-ng /app/bin/espeak-ng; fi
      - if [ -d bundle/share/espeak-ng-data ]; then cp -a bundle/share/espeak-ng-data /app/share/espeak-ng-data; fi
      - install -Dm755 anx-remix-launcher.sh /app/bin/anx-remix
      - install -Dm755 zenity-portal.py /app/bin/zenity
      - install -Dm644 ${APP_ID}.desktop /app/share/applications/${APP_ID}.desktop
      - install -Dm644 ${APP_ID}.metainfo.xml /app/share/metainfo/${APP_ID}.metainfo.xml
      - install -Dm644 ${APP_ID}.png /app/share/icons/hicolor/512x512/apps/${APP_ID}.png
    sources:
      - type: dir
        path: .
EOF

echo "=== [4/5] Building Flatpak with flatpak-builder ==="
flatpak-builder \
  --user \
  --force-clean \
  --repo="$OSTREE_REPO" \
  "$FLATPAK_BUILD_DIR" \
  "$STAGE_DIR/${APP_ID}.yml"

echo "=== [5/5] Creating standalone bundle: $OUTPUT_FLATPAK ==="
flatpak build-bundle \
  "$OSTREE_REPO" \
  "$OUTPUT_FLATPAK" \
  "$APP_ID" \
  --runtime-repo=https://flathub.org/repo/flathub.flatpakrepo

echo "=== Flatpak successfully created: $OUTPUT_FLATPAK ==="

if [ "$DO_INSTALL" = true ]; then
  echo "=== Installing $OUTPUT_FLATPAK for current user ==="
  flatpak install --user --reinstall -y "$OUTPUT_FLATPAK"
  echo "Run with: flatpak run $APP_ID"
fi
