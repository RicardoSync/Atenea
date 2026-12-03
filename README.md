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
| 3 | `%APPDATA%\com.escobedo\atenea\.env` | Lo que guardas desde la app |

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
│   └── native_bridge.dart        #   Canal "atenea/native" con el runner de Windows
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

Lo que depende de Windows vive en C++, en `windows/runner/atenea_shell.cpp`:
atajo global (`RegisterHotKey`), icono de bandeja (`Shell_NotifyIcon`),
mostrar/ocultar la ventana y avisar cuando pierde el foco. Dart lo usa por el
canal `atenea/native` (ver `services/native_bridge.dart`). La instancia única
está en `windows/runner/main.cpp`.

## Diseño

Basado en `recursos/`: azul marino `#14234B`, dorado `#C9A54C` como acento,
rótulos en mayúsculas espaciadas como el logotipo y la forma de la marca
(tres esquinas redondeadas, la inferior izquierda recta). Sin emojis: iconos
de línea. Los tonos tienen su icono en `views/widgets/tone_tile.dart`.

## Plataformas

- **Windows**: soporte completo (SendInput nativo). La app arranca oculta y sin icono en la barra de tareas.
  No puede copiar/pegar en apps abiertas como administrador (Windows lo bloquea).
- **Linux / macOS**: por ahora no. El atajo, la bandeja y la ventana están implementados solo en el runner de Windows.
