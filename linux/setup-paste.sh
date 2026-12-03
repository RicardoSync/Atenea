#!/usr/bin/env bash
# Permite que Atenea pegue el resultado (Ctrl+V simulado) en Ubuntu.
#
# Wayland no deja que una app envíe teclas a otra. Atenea usa un teclado
# virtual (/dev/uinput), que por defecto solo puede abrir root. Esta regla
# de udev da acceso al usuario con sesión activa en este equipo ("uaccess"),
# igual que hacen las herramientas de accesibilidad y los mandos de juego.
#
# Ojo: con esto, cualquier programa de tu sesión puede simular teclado.
# Sin esta regla, Atenea funciona igual pero deja el resultado en el
# portapapeles para que lo pegues tú con Ctrl+V.
#
# Uso:    sudo ./linux/setup-paste.sh
# Quitar: sudo rm /etc/udev/rules.d/60-atenea-uinput.rules /etc/modules-load.d/atenea-uinput.conf
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Ejecuta con sudo: sudo $0" >&2
  exit 1
fi

cat > /etc/udev/rules.d/60-atenea-uinput.rules <<'RULE'
KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"
RULE

# Cargar el módulo uinput en cada arranque.
echo uinput > /etc/modules-load.d/atenea-uinput.conf
modprobe uinput

udevadm control --reload-rules
udevadm trigger --name-match=uinput

echo "Listo. Reinicia Atenea (si /dev/uinput sigue sin permiso, cierra sesión y vuelve a entrar)."
ls -l /dev/uinput
