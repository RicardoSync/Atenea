# Atenea

Reescribe cualquier texto seleccionado con IA (Google Gemini) desde un atajo global.

1. Selecciona un texto (WhatsApp, correo, lo que sea).
2. Pulsa **Win + Alt + A** (configurable con `ATENEA_HOTKEY`).
3. Elige el tono: **Profesional · Amigable · Simpático · Auto** (↑↓ + Enter, o teclas 1-4).
4. Atenea reemplaza tu selección por la nueva redacción (y la deja en el portapapeles).

### Responder un mensaje

1. Selecciona el mensaje que te enviaron (o copia la conversación).
2. Abre Atenea y cambia a **Responder** (`Tab` o clic en el selector junto a TONO).
3. Elige el tono. Atenea redacta tu respuesta y la deja **en el portapapeles**
   (no reemplaza el mensaje): pégala con `Ctrl + V` donde quieras.

`Esc` o un clic fuera cierra el launcher. `Ctrl + ,` abre la configuración.

Mientras corre, Atenea muestra su icono junto al reloj (bandeja del sistema):
clic para abrir con el texto del portapapeles; clic derecho para **Configuración** o **Salir**.
Solo puede haber una instancia a la vez.

## Configuración (API key)

La key **nunca** se sube a git (`.env` está en `.gitignore`). Atenea busca `.env` en
estos lugares y los combina (el último gana):

| Prioridad | Ubicación | Uso |
|---|---|---|
| 1 | Carpeta actual (raíz del proyecto) | Desarrollo con `flutter run` |
| 2 | Junto a `atenea.exe` | Instalación portable |
| 3 | `%APPDATA%\com.escobedo\atenea\.env` (Windows) · `~/.local/share/com.escobedo.atenea/.env` (Linux; la ruta exacta sale en la pantalla de configuración) | Lo que guardas desde la app |

```bash
cp .env.example .env   # y pega tu GEMINI_API_KEY
```

| Variable | Default | Descripción |
|---|---|---|
| `GEMINI_API_KEY` | — | Key de [Google AI Studio](https://aistudio.google.com/apikey) |
| `GEMINI_MODEL` | `gemini-3.5-flash-lite` | Modelo principal (rápido) |
| `GEMINI_FALLBACK_MODEL` | `gemini-3.5-flash` | Respaldo si el principal da 429/5xx |
| `ATENEA_HOTKEY` | `win+alt+a` | Atajo global. Evita `ctrl+shift` / `alt+shift` (cambian el idioma del teclado) y `ctrl+alt` (equivale a AltGr) |

## Ejecutar

```bash
flutter run -d windows          # desarrollo
flutter build windows --release # build\windows\x64\runner\Release\atenea.exe
flutter run -d linux            # desarrollo en Ubuntu
flutter build linux --release   # build/linux/x64/release/bundle/atenea
flutter test
```

## Instalador (Inno Setup)

Requisito, una sola vez: `winget install JRSoftware.InnoSetup`

```powershell
powershell -ExecutionPolicy Bypass -File installer\build.ps1
# -> build\installer\Atenea-Setup-<versión>.exe
```

El script compila en release y arma el instalador con la versión de `pubspec.yaml`.
El instalador es por usuario (no pide administrador), se instala en
`%LOCALAPPDATA%\Programs\Atenea`, crea acceso en el menú Inicio y, opcionalmente,
lo inicia con Windows. Para actualizar, sube `version:` en `pubspec.yaml`, vuelve a
generar y ejecuta el nuevo instalador encima: cierra la Atenea en ejecución sola.
La API key no va en el instalador; se guarda desde la app (ver arriba).

Las imágenes del asistente salen de `recursos/png`; para regenerarlas:
`python installer/make_images.py` (requiere Pillow).

## Paquete .deb (Ubuntu)

```bash
./installer/build-deb.sh
# -> build/installer/atenea_<versión>_amd64.deb
sudo apt install ./build/installer/atenea_<versión>_amd64.deb
```

El script compila en release y arma el paquete con la versión de `pubspec.yaml`
(`0.1.0+1` → `0.1.0-1`). Instala la app en `/opt/atenea`, el comando `atenea`,
la entrada del menú de aplicaciones y el inicio automático al entrar a la sesión
(`/etc/xdg/autostart`). También instala la regla de udev de `linux/setup-paste.sh`,
así que el pegado automático queda activo sin pasos extra (cierra sesión y vuelve
a entrar si no funciona a la primera). Para actualizar, sube `version:`, vuelve a
generar e instala encima. Desinstalar: `sudo apt remove atenea`; el atajo de
GNOME queda en *Configuración › Teclado* y se borra ahí.

## Arquitectura (MVC)

```
lib/
├── main.dart                     # Composición: crea DAOs, controllers y la vista
├── core/atenea_exception.dart    # Error con mensaje para el usuario
├── models/
│   ├── dto/                      # Datos puros
│   │   ├── rewrite_tone.dart     #   Tonos + instrucción para la IA
│   │   ├── atenea_mode.dart      #   Reescribir o Responder
│   │   ├── rewrite_request_dto.dart
│   │   ├── rewrite_result_dto.dart
│   │   ├── hotkey_dto.dart       #   Atajo escrito como texto (win+alt+a)
│   │   └── app_config_dto.dart   #   API key, modelos y atajo
│   └── dao/                      # Acceso a datos
│       ├── config_dao.dart       #   Lee/guarda .env
│       ├── gemini_dao.dart       #   API de Gemini (+ fallback de modelo)
│       └── clipboard_dao.dart    #   Portapapeles
├── services/                     # Integración con el sistema operativo
│   ├── keyboard_service.dart     #   Simula Ctrl+C / Ctrl+V, devuelve el foco
│   ├── window_service.dart       #   Mostrar/ocultar el launcher
│   └── native_bridge.dart        #   Canal "atenea/native" con el runner nativo
├── controllers/
│   ├── launcher_controller.dart  # Flujo: capturar → elegir tono → IA → pegar
│   ├── hotkey_controller.dart    # Atajo global configurable
│   └── tray_controller.dart      # Icono de bandeja: abrir, configurar, salir
└── views/
    ├── launcher_view.dart        # Launcher tipo ULauncher
    ├── setup_view.dart           # Pantalla para la API key
    ├── widgets/                  # Marca, teclas y filas de tono
    └── theme/atenea_theme.dart   # Paleta y forma de la marca
```

Lo que depende del sistema vive en C++, detrás del mismo canal
`atenea/native` (ver `services/native_bridge.dart`):

| | Windows (`windows/runner/atenea_shell.cpp`) | Ubuntu (`linux/runner/atenea_shell.cc`) |
|---|---|---|
| Atajo global | `RegisterHotKey` | Atajo propio de GNOME que ejecuta `atenea --hotkey` |
| Bandeja | `Shell_NotifyIcon` | AppIndicator (`dlopen` de libayatana-appindicator3) |
| Copiar selección | Ctrl+C simulado (`SendInput`) | Lee la selección PRIMARY, sin tocar el portapapeles |
| Pegar resultado | Ctrl+V simulado (`SendInput`) | Teclado virtual `/dev/uinput` (opcional) |
| Instancia única | Mutex en `main.cpp` | GApplication en `my_application.cc` |

## Diseño

Basado en `recursos/`: azul marino `#14234B`, dorado `#C9A54C` como acento,
rótulos en mayúsculas espaciadas como el logotipo y la forma de la marca
(tres esquinas redondeadas, la inferior izquierda recta). Sin emojis: iconos
de línea. Los tonos tienen su icono en `views/widgets/tone_tile.dart`.

## Plataformas

- **Windows**: soporte completo (SendInput nativo). La app arranca oculta y sin icono en la barra de tareas.
  No puede copiar/pegar en apps abiertas como administrador (Windows lo bloquea).
- **Ubuntu (GNOME, Wayland o X11)**: soporte completo, con estas diferencias:
  - **Atajo**: Wayland no deja a una app escuchar teclas globales, así que Atenea
    crea un atajo propio en *Configuración › Teclado › Atajos personalizados*
    (`Atenea`) que ejecuta `atenea --hotkey`. Si Atenea ya corre, esa segunda
    instancia le pasa el aviso y termina; si no, la inicia. El atajo apunta al
    ejecutable que lo registró: se actualiza solo cada vez que abres Atenea.
  - **Texto**: basta con seleccionarlo; no se simula Ctrl+C.
  - **Pegar**: Wayland tampoco deja enviar teclas a otra app. Para que Atenea
    reemplace la selección, da acceso a `/dev/uinput` una sola vez:
    `sudo ./linux/setup-paste.sh` (después reinicia Atenea). Sin eso, el
    resultado queda en el portapapeles y Atenea te pide pegarlo con Ctrl+V.
  - **Bandeja**: el icono aparece arriba a la derecha gracias a la extensión
    *Ubuntu AppIndicators* (viene activa). Clic abre el menú; clic central abre Atenea.
  - **Ventana**: usa X11 (XWayland) aunque la sesión sea Wayland, porque en
    Wayland GTK3 pierde el contenido de Flutter al ocultar y volver a mostrar
    la ventana (queda solo el fondo azul). Ver `linux/runner/main.cc`.
- **macOS**: por ahora no. El atajo, la bandeja y la ventana no están implementados en el runner de macOS.
