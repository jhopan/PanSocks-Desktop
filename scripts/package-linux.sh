#!/usr/bin/env bash
# Paket Linux untuk PanSocks: .deb (amd64/arm64) + tarball.
# Dijalankan di CI (ubuntu-latest) atau lokal di Linux.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
DESKTOP="$(cd "$HERE/.." && pwd)"
OUT="${OUT:-$DESKTOP/dist}"
VERSION="${VERSION:-$(grep 'appVersion' "$DESKTOP/cmd/socksgui-gio/main.go" | head -1 | sed 's/.*"\(.*\)".*/\1/')}"
mkdir -p "$OUT" "$OUT/bin" "$OUT/core"

echo "== build socksctl $VERSION"
(cd "$DESKTOP" && GOOS=linux GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o "$OUT/bin/socksctl-amd64" ./cmd/socksctl)
(cd "$DESKTOP" && GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o "$OUT/bin/socksctl-arm64" ./cmd/socksctl)

# GUI GTK3: cgo hanya bisa dibangun untuk arsitektur host, jadi GUI masuk ke
# paket amd64. Paket arm64 tetap dapat CLI (+ UI browser) - dicatat di rilis.
echo "== build socksgui (Gio, amd64)"
# Gio butuh cgo + header EGL/X11 (lihat job linux di build-desktop-release.yml).
(cd "$DESKTOP" && CGO_ENABLED=1 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags "-s -w" -o "$OUT/bin/socksgui-amd64" ./cmd/socksgui-gio)

for arch in amd64 arm64; do
  echo "== ambil core linux-$arch"
  SUFFIX="linux-$arch.tar.gz" bash "$HERE/fetch-core-unix.sh" "$OUT/core"
done

for arch in amd64 arm64; do
  pkg="$OUT/deb-$arch"
  rm -rf "$pkg"
  mkdir -p "$pkg/DEBIAN" "$pkg/usr/bin" "$pkg/usr/lib/socksclient" \
           "$pkg/usr/share/applications" "$pkg/lib/systemd/system" \
           "$pkg/usr/share/doc/pansocks" \
           "$pkg/usr/share/icons/hicolor/256x256/apps"

  install -m 0755 "$OUT/bin/socksctl-$arch" "$pkg/usr/bin/socksctl"
  install -m 0644 "$DESKTOP/embed/app-256.png" "$pkg/usr/share/icons/hicolor/256x256/apps/pansocks.png"
  install -m 0755 "$OUT/core/sing-box-linux-$arch" "$pkg/usr/lib/socksclient/sing-box"
  if [ "$arch" = "amd64" ]; then
    install -m 0755 "$OUT/bin/socksgui-amd64" "$pkg/usr/bin/socksgui"
  fi

  cat > "$pkg/usr/bin/pansocks-gui" <<'EOS'
#!/bin/sh
# GUI native (GTK3) dengan hak root: TUN butuh root untuk membuat interface + route.
# Kalau binary GUI tidak ada (mis. paket arm64), jatuh ke UI browser lewat CLI.
if [ -x /usr/bin/socksgui ]; then
  if command -v pkexec >/dev/null 2>&1; then
    exec pkexec /usr/bin/socksgui "$@"
  fi
  exec sudo /usr/bin/socksgui "$@"
fi
if command -v pkexec >/dev/null 2>&1; then
  exec pkexec /usr/bin/socksctl gui "$@"
fi
exec sudo /usr/bin/socksctl gui "$@"
EOS
  chmod 0755 "$pkg/usr/bin/pansocks-gui"

  cat > "$pkg/usr/share/applications/pansocks.desktop" <<'EOS'
[Desktop Entry]
Type=Application
Name=PanSocks
Comment=SOCKS5 tunnel (TUN) - semua trafik lewat server SOCKS5 kamu
Exec=pansocks-gui
Icon=pansocks
StartupWMClass=socksgui
Terminal=false
Categories=Network;
EOS

  cat > "$pkg/lib/systemd/system/pansocks.service" <<'EOS'
[Unit]
Description=PanSocks - tunnel SOCKS5 (TUN)
After=network-online.target
Wants=network-online.target
# Kredensial TIDAK ditulis di command line (bisa terlihat di `ps`), tapi
# diambil dari environment berikut.
EnvironmentFile=-/etc/pansocks.conf

[Service]
Type=simple
# -mtu sengaja tidak dipakai di sini: default CLI sudah 1400 (sama dengan klien
# lain). Kalau perlu diubah, tambahkan mis. -mtu 1350 di baris ExecStart.
ExecStart=/usr/bin/socksctl up -host ${SOCKS_HOST} -port ${SOCKS_PORT}
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOS

  cat > "$pkg/usr/share/doc/pansocks/pansocks.conf.example" <<'EOS'
# Salin ke /etc/pansocks.conf lalu isi. Dipakai systemd unit pansocks.
SOCKS_HOST=10.0.0.1
SOCKS_PORT=1080
# MTU default 1400 (sama dengan klien Windows/Android); tidak perlu diisi kecuali
# jaringanmu butuh lebih kecil.
# opsional, kalau server memerlukan autentikasi
#SOCKS_USER=user
#SOCKS_PASS=password
EOS

  cat > "$pkg/DEBIAN/control" <<EOS
Package: pansocks
Version: $VERSION
Section: net
Priority: optional
Architecture: $arch
Maintainer: JhopanStore <jhopanstore.my.id>
Homepage: https://github.com/jhopan/PanSocks-Desktop
Depends: libc6
Replaces: socksclient
Conflicts: socksclient
Provides: socksclient
Description: SOCKS5 tunnel client (TUN) - PanSocks
 Klien SOCKS5 untuk Linux. Seluruh trafik (TCP, UDP, DNS) dialirkan keluar
 melalui server SOCKS5, tanpa DNS leak dan tanpa IPv6 bocor.
 .
 Isi paket: /usr/bin/socksgui (GUI Gio, di paket amd64), /usr/bin/socksctl
 (CLI + UI browser), core sing-box minimal di /usr/lib/socksclient/sing-box,
 unit systemd pansocks.service (tidak
 diaktifkan otomatis), dan /etc/pansocks.conf.example.
 .
 Pakai: sudo socksctl up -host 10.0.0.1 -port 1080
       sudo socksctl gui -host 10.0.0.1 -port 1080
EOS

  dpkg-deb --root-owner-group --build "$pkg" "$OUT/pansocks_${VERSION}_${arch}.deb" >/dev/null
  echo "   -> pansocks_${VERSION}_${arch}.deb"

  # tarball portable (tanpa root untuk dipasang, tanpa dpkg)
  tar_dir="$OUT/tar-$arch"
  rm -rf "$tar_dir"
  mkdir -p "$tar_dir/PanSocks"
  install -m 0755 "$OUT/bin/socksctl-$arch" "$tar_dir/PanSocks/socksctl"
  install -m 0755 "$OUT/core/sing-box-linux-$arch" "$tar_dir/PanSocks/sing-box"
  if [ "$arch" = "amd64" ] && [ -f "$OUT/bin/socksgui-amd64" ]; then
    install -m 0755 "$OUT/bin/socksgui-amd64" "$tar_dir/PanSocks/socksgui"
  fi
  cat > "$tar_dir/PanSocks/install.sh" <<'EOS'
#!/bin/sh
# Pasang ke /usr/local (butuh root).
set -e
dir=$(dirname "$0")
install -m 0755 "$dir/socksctl" /usr/local/bin/socksctl
mkdir -p /usr/local/lib/socksclient
install -m 0755 "$dir/sing-box" /usr/local/lib/socksclient/sing-box
if [ -f "$dir/socksgui" ]; then
  install -m 0755 "$dir/socksgui" /usr/local/bin/socksgui
  echo "GUI Gio terpasang: sudo socksgui"
fi
echo "terpasang: /usr/local/bin/socksctl"
echo "pakai: sudo socksctl up -host <IP> -port <PORT>"
echo "       sudo socksctl gui -host <IP> -port <PORT>   (UI di browser)"
EOS
  chmod 0755 "$tar_dir/PanSocks/install.sh"
  (cd "$tar_dir" && tar -czf "$OUT/PanSocks-linux-${arch}-${VERSION}.tar.gz" PanSocks)
  echo "   -> PanSocks-linux-${arch}-${VERSION}.tar.gz"
done

echo "== checksum"
(cd "$OUT" && sha256sum pansocks_*.deb PanSocks-linux-*.tar.gz > SHA256SUMS-linux.txt && cat SHA256SUMS-linux.txt)
