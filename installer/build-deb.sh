#!/usr/bin/env bash
# Compila Atenea en release para Linux y genera el paquete .deb.
# Uso (desde la raíz del proyecto):  ./installer/build-deb.sh
# Resultado: build/installer/atenea_<versión>_<arquitectura>.deb
# Instalar:  sudo apt install ./build/installer/atenea_<versión>_<arquitectura>.deb
#
# El paquete instala:
#   /opt/atenea/                          la app (bundle de Flutter)
#   /usr/bin/atenea                       enlace al ejecutable
#   /usr/share/applications/...desktop    entrada en el menú de aplicaciones
#   /usr/share/icons/hicolor/...          icono
#   /etc/xdg/autostart/...desktop         inicio automático al entrar a la sesión
#   /etc/udev/rules.d/60-atenea-uinput.rules  permiso para pegar el resultado
#                                         (teclado virtual, ver linux/setup-paste.sh)
set -euo pipefail
umask 022

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

app_id="com.escobedo.atenea"
# Versión desde pubspec.yaml ("version: 0.1.0+1" -> 0.1.0-1).
pub_version="$(sed -nE 's/^version:[[:space:]]*([0-9][^[:space:]]*).*/\1/p' pubspec.yaml | head -1)"
[[ -n "$pub_version" ]] || { echo 'No encontré "version:" en pubspec.yaml' >&2; exit 1; }
version="${pub_version/+/-}"
arch="$(dpkg --print-architecture)"
case "$arch" in
  amd64) flutter_arch="x64" ;;
  arm64) flutter_arch="arm64" ;;
  *) echo "Arquitectura no soportada: $arch" >&2; exit 1 ;;
esac

echo "==> flutter build linux --release ($version, $arch)"
flutter build linux --release
bundle="build/linux/$flutter_arch/release/bundle"

pkg="build/installer/deb/atenea_${version}_${arch}"
out="build/installer/atenea_${version}_${arch}.deb"
rm -rf "$pkg"
mkdir -p "$pkg/DEBIAN" "$pkg/opt/atenea" "$pkg/usr/bin" \
  "$pkg/usr/share/applications" "$pkg/etc/xdg/autostart" \
  "$pkg/etc/udev/rules.d" "$pkg/etc/modules-load.d"

echo "==> armando el paquete"
cp -a "$bundle/." "$pkg/opt/atenea/"
ln -s /opt/atenea/atenea "$pkg/usr/bin/atenea"

for size in 180 192 512; do
  dir="$pkg/usr/share/icons/hicolor/${size}x${size}/apps"
  mkdir -p "$dir"
  cp "recursos/png/atenea-icono-$size.png" "$dir/$app_id.png"
done

cat > "$pkg/usr/share/applications/$app_id.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Atenea
Comment=Reescribe el texto seleccionado con IA
Exec=atenea
Icon=$app_id
Terminal=false
Categories=Utility;TextTools;
Keywords=texto;reescribir;IA;Gemini;
StartupWMClass=$app_id
EOF

# Inicio automático (como la opción "iniciar con Windows" del instalador).
# Para desactivarlo: Ajustes > Aplicaciones > Atenea, o la app "Aplicaciones al inicio".
cat > "$pkg/etc/xdg/autostart/$app_id.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Atenea
Exec=atenea
Icon=$app_id
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

# Permiso para pegar el resultado (ver linux/setup-paste.sh).
cat > "$pkg/etc/udev/rules.d/60-atenea-uinput.rules" <<'EOF'
KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"
EOF
echo uinput > "$pkg/etc/modules-load.d/atenea-uinput.conf"

installed_kb="$(du -sk "$pkg" | cut -f1)"
cat > "$pkg/DEBIAN/control" <<EOF
Package: atenea
Version: $version
Section: utils
Priority: optional
Architecture: $arch
Maintainer: Ricardo Escobedo <ricardo@localhost>
Installed-Size: $installed_kb
Depends: libgtk-3-0t64 | libgtk-3-0, libglib2.0-0t64 | libglib2.0-0
Recommends: libayatana-appindicator3-1, gnome-shell-extension-appindicator
Description: Reescribe el texto seleccionado con IA (Google Gemini)
 Selecciona un texto en cualquier aplicación, pulsa el atajo global
 (Super + Alt + A) y elige un tono: Atenea reemplaza la selección por la
 nueva redacción o redacta una respuesta.
EOF

cat > "$pkg/DEBIAN/conffiles" <<EOF
/etc/xdg/autostart/$app_id.desktop
/etc/udev/rules.d/60-atenea-uinput.rules
/etc/modules-load.d/atenea-uinput.conf
EOF

cat > "$pkg/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "configure" ]; then
  modprobe uinput 2>/dev/null || true
  if command -v udevadm >/dev/null 2>&1; then
    udevadm control --reload-rules || true
    udevadm trigger --name-match=uinput || true
  fi
  command -v gtk-update-icon-cache >/dev/null 2>&1 &&
    gtk-update-icon-cache -q -t /usr/share/icons/hicolor || true
  command -v update-desktop-database >/dev/null 2>&1 &&
    update-desktop-database -q /usr/share/applications || true
fi
exit 0
EOF

cat > "$pkg/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
  if command -v udevadm >/dev/null 2>&1; then
    udevadm control --reload-rules || true
  fi
  command -v gtk-update-icon-cache >/dev/null 2>&1 &&
    gtk-update-icon-cache -q -t /usr/share/icons/hicolor || true
  command -v update-desktop-database >/dev/null 2>&1 &&
    update-desktop-database -q /usr/share/applications || true
fi
exit 0
EOF
chmod 755 "$pkg/DEBIAN/postinst" "$pkg/DEBIAN/postrm"

# Permisos estándar: carpetas 755, archivos 644 y solo el ejecutable 755
# (los PNG copiados desde Windows llegan marcados como ejecutables).
find "$pkg" -type d -exec chmod 755 {} +
find "$pkg" -type f ! -path "$pkg/DEBIAN/*" -exec chmod 644 {} +
chmod 755 "$pkg/opt/atenea/atenea"

# El paquete se arma como root:root sin necesitar sudo.
fakeroot dpkg-deb --build --root-owner-group "$pkg" "$out" >/dev/null
echo
echo "Listo: $out"
echo "Instalar: sudo apt install ./$out"
