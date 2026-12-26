#!/usr/bin/env bash
# 构建 Linux 发布包并封装为 type 2 AppImage。
# 用法：
#   APPIMAGETOOL=/path/to/appimagetool scripts/build_appimage.sh
# 可选环境变量：FLUTTER、VERSION、UNSQUASHFS_BIN、APPIMAGETOOL
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
cd "$ROOT"

VERSION="${VERSION:-1.0.0}"
FLUTTER_BIN="${FLUTTER:-flutter}"

HOST_ARCH="$(uname -m)"
case "$HOST_ARCH" in
  aarch64|arm64)
    APPIMAGE_ARCH="aarch64"
    FLUTTER_ARCH="arm64"
    ;;
  x86_64|amd64)
    APPIMAGE_ARCH="x86_64"
    FLUTTER_ARCH="x64"
    ;;
  *)
    echo "不支持的构建架构：$HOST_ARCH" >&2
    exit 1
    ;;
esac

if [ -z "${APPIMAGETOOL:-}" ]; then
  if command -v appimagetool >/dev/null 2>&1; then
    APPIMAGETOOL="$(command -v appimagetool)"
  elif [ -x /opt/appimage-tools/extracted/AppRun ]; then
    APPIMAGETOOL="/opt/appimage-tools/extracted/AppRun"
  else
    echo "未找到 appimagetool，请安装或通过 APPIMAGETOOL 环境变量指定。" >&2
    exit 1
  fi
fi

UNSQUASHFS_BIN="${UNSQUASHFS_BIN:-$(command -v unsquashfs || true)}"
if [ -z "$UNSQUASHFS_BIN" ] || [ ! -x "$UNSQUASHFS_BIN" ]; then
  echo "未找到 unsquashfs，请安装 squashfs-tools。" >&2
  exit 1
fi

# Flutter 3.50 在缺少 font-subset 工具时无法裁剪图标字体，这里显式关闭裁剪。
"$FLUTTER_BIN" build linux --release --no-tree-shake-icons

BUNDLE="$ROOT/build/linux/$FLUTTER_ARCH/release/bundle"
if [ ! -x "$BUNDLE/appimage_manager" ]; then
  echo "未找到 Flutter 构建产物：$BUNDLE/appimage_manager" >&2
  exit 1
fi

APP_DIR="$ROOT/build/appimage/AppImage-Manager.AppDir"
rm -rf "$APP_DIR"
mkdir -p \
  "$APP_DIR/usr/bin" \
  "$APP_DIR/usr/share/applications" \
  "$APP_DIR/usr/share/icons/hicolor/512x512/apps" \
  "$APP_DIR/usr/share/doc/squashfs-tools"

cp -a "$BUNDLE/." "$APP_DIR/usr/bin/"
install -m 755 "$ROOT/packaging/AppRun" "$APP_DIR/AppRun"
install -m 644 "$ROOT/packaging/appimage-manager.desktop" "$APP_DIR/appimage-manager.desktop"
install -m 644 "$ROOT/packaging/appimage-manager.desktop" "$APP_DIR/usr/share/applications/appimage-manager.desktop"
install -m 644 "$ROOT/assets/icons/appimage-manager-512.png" "$APP_DIR/appimage-manager.png"
install -m 644 "$ROOT/assets/icons/appimage-manager-512.png" "$APP_DIR/usr/share/icons/hicolor/512x512/apps/appimage-manager.png"
ln -sf appimage-manager.png "$APP_DIR/.DirIcon"

# 随包携带只读解析工具 unsquashfs；管理器优先使用 $APPDIR/usr/bin 下的可信副本。
install -m 755 "$UNSQUASHFS_BIN" "$APP_DIR/usr/bin/unsquashfs"
install -m 644 "$ROOT/packaging/squashfs-tools.copyright" "$APP_DIR/usr/share/doc/squashfs-tools/copyright"

# AppImage 中所有文件须对当前用户可读、可执行。
chmod -R a+rX "$APP_DIR"
chmod 755 "$APP_DIR/AppRun" "$APP_DIR/usr/bin/appimage_manager" "$APP_DIR/usr/bin/unsquashfs"

mkdir -p "$ROOT/dist"
OUT="$ROOT/dist/AppImage-Manager-${VERSION}-${APPIMAGE_ARCH}.AppImage"
rm -f "$OUT"
ARCH="$APPIMAGE_ARCH" "$APPIMAGETOOL" -n "$APP_DIR" "$OUT"
chmod 755 "$OUT"
echo "已生成：$OUT"
