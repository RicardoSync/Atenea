#include "atenea_shell.h"

#include <dlfcn.h>
#include <fcntl.h>
#include <linux/uinput.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

namespace {

constexpr char kChannel[] = "atenea/native";

// Atajo personalizado de GNOME (Configuracion > Teclado > Atajos propios).
constexpr char kMediaKeysSchema[] =
    "org.gnome.settings-daemon.plugins.media-keys";
constexpr char kCustomBindingSchema[] =
    "org.gnome.settings-daemon.plugins.media-keys.custom-keybinding";
constexpr char kCustomBindingPath[] =
    "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/"
    "atenea/";

// Cuanto espera "show" a que la ventana reciba el foco antes de responder.
constexpr guint kShowFocusTimeoutMs = 600;

// API minima de libayatana-appindicator3, cargada con dlopen.
using IndicatorNewFn = GObject* (*)(const gchar*, const gchar*, int);
using IndicatorSetStatusFn = void (*)(GObject*, int);
using IndicatorSetMenuFn = void (*)(GObject*, GtkMenu*);
using IndicatorSetTitleFn = void (*)(GObject*, const gchar*);
using IndicatorSetTargetFn = void (*)(GObject*, GtkWidget*);
constexpr int kIndicatorCategoryApplicationStatus = 0;
constexpr int kIndicatorStatusActive = 1;

}  // namespace

struct _AteneaShell {
  GtkWindow* window;
  FlMethodChannel* channel;

  // Flutter en Linux no dibuja hasta que la ventana se muestra una vez: se
  // muestra al arrancar y se oculta en el primer frame, salvo que Dart ya
  // haya pedido mostrarla (p. ej. la configuracion inicial).
  gboolean first_frame_done;
  gboolean launcher_requested;

  // "show" responde cuando la ventana ya tiene el foco (o al vencer el
  // tiempo): asi Dart puede leer la seleccion justo despues.
  FlMethodCall* pending_show;
  guint show_timeout;

  // Bandeja (AppIndicator).
  void* indicator_lib;
  GObject* indicator;
  GtkWidget* menu;
  IndicatorSetTitleFn indicator_set_title;

  // Teclado virtual para pegar (-1 si no hay permiso sobre /dev/uinput).
  int uinput_fd;
};

namespace {

gchar* ExecutablePath() {
  return g_file_read_link("/proc/self/exe", nullptr);
}

gchar* ExecutableDir() {
  g_autofree gchar* exe = ExecutablePath();
  return exe ? g_path_get_dirname(exe) : nullptr;
}

const gchar* LookupString(FlValue* args, const char* key) {
  if (!args || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return nullptr;
  FlValue* value = fl_value_lookup_string(args, key);
  if (!value || fl_value_get_type(value) != FL_VALUE_TYPE_STRING) {
    return nullptr;
  }
  return fl_value_get_string(value);
}

// ---------------------------------------------------------------------------
// Atajo global (GNOME)

gboolean SchemaExists(const char* id) {
  GSettingsSchemaSource* source = g_settings_schema_source_get_default();
  if (!source) return FALSE;
  g_autoptr(GSettingsSchema) schema =
      g_settings_schema_source_lookup(source, id, TRUE);
  return schema != nullptr;
}

// Registra (o actualiza) el atajo propio de Atenea en GNOME. El comando
// apunta a este mismo ejecutable con --hotkey; si Atenea ya corre, GApplication
// le pasa el aviso a la instancia existente, y si no, la inicia.
gboolean RegisterGnomeHotkey(const gchar* accelerator) {
  if (!accelerator || !*accelerator) return FALSE;
  if (!SchemaExists(kMediaKeysSchema) || !SchemaExists(kCustomBindingSchema)) {
    g_warning("Atenea: GNOME no disponible, no se puede registrar el atajo");
    return FALSE;
  }

  g_autofree gchar* exe = ExecutablePath();
  if (!exe) return FALSE;
  g_autofree gchar* quoted = g_shell_quote(exe);
  g_autofree gchar* command = g_strdup_printf("%s --hotkey", quoted);

  g_autoptr(GSettings) binding =
      g_settings_new_with_path(kCustomBindingSchema, kCustomBindingPath);
  g_settings_set_string(binding, "name", "Atenea");
  g_settings_set_string(binding, "command", command);
  g_settings_set_string(binding, "binding", accelerator);

  g_autoptr(GSettings) media_keys = g_settings_new(kMediaKeysSchema);
  g_auto(GStrv) paths = g_settings_get_strv(media_keys, "custom-keybindings");
  if (!g_strv_contains(paths, kCustomBindingPath)) {
    g_autoptr(GStrvBuilder) builder = g_strv_builder_new();
    g_strv_builder_addv(builder, const_cast<const char**>(paths));
    g_strv_builder_add(builder, kCustomBindingPath);
    g_auto(GStrv) updated = g_strv_builder_end(builder);
    g_settings_set_strv(media_keys, "custom-keybindings", updated);
  }
  g_settings_sync();
  return TRUE;
}

// ---------------------------------------------------------------------------
// Pegar con un teclado virtual (uinput)

int OpenVirtualKeyboard() {
  int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
  if (fd < 0) return -1;

  bool ok = ioctl(fd, UI_SET_EVBIT, EV_KEY) == 0 &&
            ioctl(fd, UI_SET_EVBIT, EV_SYN) == 0 &&
            ioctl(fd, UI_SET_KEYBIT, KEY_LEFTCTRL) == 0 &&
            ioctl(fd, UI_SET_KEYBIT, KEY_V) == 0;

  struct uinput_setup setup;
  memset(&setup, 0, sizeof(setup));
  setup.id.bustype = BUS_VIRTUAL;
  setup.id.vendor = 0xA7E1;
  setup.id.product = 0x0001;
  strncpy(setup.name, "Atenea virtual keyboard", UINPUT_MAX_NAME_SIZE - 1);

  ok = ok && ioctl(fd, UI_DEV_SETUP, &setup) == 0 &&
       ioctl(fd, UI_DEV_CREATE) == 0;
  if (!ok) {
    close(fd);
    return -1;
  }
  return fd;
}

bool EmitEvent(int fd, int type, int code, int value) {
  struct input_event event;
  memset(&event, 0, sizeof(event));
  event.type = type;
  event.code = code;
  event.value = value;
  return write(fd, &event, sizeof(event)) == sizeof(event);
}

bool EmitKey(int fd, int code, int value) {
  bool ok = EmitEvent(fd, EV_KEY, code, value) && EmitEvent(fd, EV_SYN, SYN_REPORT, 0);
  // Pausa breve: algunos compositores ignoran pulsaciones demasiado juntas.
  g_usleep(8000);
  return ok;
}

bool SendCtrlV(int fd) {
  if (fd < 0) return false;
  bool ok = EmitKey(fd, KEY_LEFTCTRL, 1);
  ok = EmitKey(fd, KEY_V, 1) && ok;
  ok = EmitKey(fd, KEY_V, 0) && ok;
  ok = EmitKey(fd, KEY_LEFTCTRL, 0) && ok;
  return ok;
}

// ---------------------------------------------------------------------------
// Ventana

void RespondPendingShow(AteneaShell* self) {
  if (self->show_timeout) {
    g_source_remove(self->show_timeout);
    self->show_timeout = 0;
  }
  if (!self->pending_show) return;
  gboolean active = gtk_window_is_active(self->window);
  if (!active) g_message("Atenea: la ventana se mostro pero sin foco");
  g_autoptr(FlValue) result = fl_value_new_bool(
      gtk_widget_get_visible(GTK_WIDGET(self->window)));
  fl_method_call_respond_success(self->pending_show, result, nullptr);
  g_clear_object(&self->pending_show);
}

gboolean OnShowTimeout(gpointer data) {
  auto* self = static_cast<AteneaShell*>(data);
  self->show_timeout = 0;
  RespondPendingShow(self);
  return G_SOURCE_REMOVE;
}

void OnFirstFrame(FlView*, gpointer data) {
  auto* self = static_cast<AteneaShell*>(data);
  self->first_frame_done = TRUE;
  if (!self->launcher_requested) gtk_widget_hide(GTK_WIDGET(self->window));
}

void HideLauncher(AteneaShell* self) {
  self->launcher_requested = FALSE;
  // Antes del primer frame no se oculta: Flutter dejaria de arrancar.
  if (self->first_frame_done) gtk_widget_hide(GTK_WIDGET(self->window));
}

void ShowLauncher(AteneaShell* self, FlMethodCall* call) {
  RespondPendingShow(self);  // Por si quedo uno anterior sin responder.
  self->pending_show = FL_METHOD_CALL(g_object_ref(call));
  self->launcher_requested = TRUE;

  // Centrada en el monitor principal (en Wayland nativo lo decide GNOME).
  gtk_window_set_position(self->window, GTK_WIN_POS_CENTER_ALWAYS);
  gtk_window_set_keep_above(self->window, TRUE);
  gtk_window_present(self->window);

  if (gtk_window_is_active(self->window)) {
    RespondPendingShow(self);
  } else {
    self->show_timeout =
        g_timeout_add(kShowFocusTimeoutMs, OnShowTimeout, self);
  }
}

void OnActiveChanged(GtkWindow* window, GParamSpec*, gpointer data) {
  auto* self = static_cast<AteneaShell*>(data);
  if (gtk_window_is_active(window)) {
    RespondPendingShow(self);
  } else if (gtk_widget_get_visible(GTK_WIDGET(window))) {
    atenea_shell_notify(self, "blur");
  }
}

// ---------------------------------------------------------------------------
// Bandeja (AppIndicator)

void OnMenuOpen(GtkMenuItem*, gpointer data) {
  atenea_shell_notify(static_cast<AteneaShell*>(data), "trayOpen");
}

void OnMenuSettings(GtkMenuItem*, gpointer data) {
  atenea_shell_notify(static_cast<AteneaShell*>(data), "traySettings");
}

void OnMenuQuit(GtkMenuItem*, gpointer data) {
  atenea_shell_notify(static_cast<AteneaShell*>(data), "trayQuit");
}

GtkWidget* AddMenuItem(GtkWidget* menu, const char* label, GCallback callback,
                       AteneaShell* self) {
  GtkWidget* item = gtk_menu_item_new_with_label(label);
  g_signal_connect(item, "activate", callback, self);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), item);
  return item;
}

void AddTrayIcon(AteneaShell* self) {
  const char* libraries[] = {"libayatana-appindicator3.so.1",
                             "libappindicator3.so.1"};
  for (const char* name : libraries) {
    self->indicator_lib = dlopen(name, RTLD_LAZY | RTLD_LOCAL);
    if (self->indicator_lib) break;
  }
  if (!self->indicator_lib) {
    g_warning(
        "Atenea: sin icono en la bandeja (instala "
        "libayatana-appindicator3-1)");
    return;
  }

  auto indicator_new = reinterpret_cast<IndicatorNewFn>(
      dlsym(self->indicator_lib, "app_indicator_new"));
  auto set_status = reinterpret_cast<IndicatorSetStatusFn>(
      dlsym(self->indicator_lib, "app_indicator_set_status"));
  auto set_menu = reinterpret_cast<IndicatorSetMenuFn>(
      dlsym(self->indicator_lib, "app_indicator_set_menu"));
  auto set_target = reinterpret_cast<IndicatorSetTargetFn>(
      dlsym(self->indicator_lib, "app_indicator_set_secondary_activate_target"));
  self->indicator_set_title = reinterpret_cast<IndicatorSetTitleFn>(
      dlsym(self->indicator_lib, "app_indicator_set_title"));
  if (!indicator_new || !set_status || !set_menu) {
    g_warning("Atenea: libreria de AppIndicator incompleta");
    return;
  }

  self->menu = gtk_menu_new();
  g_object_ref_sink(self->menu);
  GtkWidget* open_item =
      AddMenuItem(self->menu, "Abrir Atenea", G_CALLBACK(OnMenuOpen), self);
  AddMenuItem(self->menu, "Configuración", G_CALLBACK(OnMenuSettings), self);
  gtk_menu_shell_append(GTK_MENU_SHELL(self->menu),
                        gtk_separator_menu_item_new());
  AddMenuItem(self->menu, "Salir", G_CALLBACK(OnMenuQuit), self);
  gtk_widget_show_all(self->menu);

  // AppIndicator acepta una ruta absoluta como nombre de icono.
  g_autofree gchar* dir = ExecutableDir();
  g_autofree gchar* icon =
      dir ? g_build_filename(dir, "data", "atenea-tray.png", nullptr)
          : g_strdup("accessories-text-editor");
  if (!g_file_test(icon, G_FILE_TEST_EXISTS)) {
    g_free(icon);
    icon = g_strdup("accessories-text-editor");
  }

  self->indicator = indicator_new("com.escobedo.atenea", icon,
                                  kIndicatorCategoryApplicationStatus);
  set_status(self->indicator, kIndicatorStatusActive);
  set_menu(self->indicator, GTK_MENU(self->menu));
  // Clic central sobre el icono = "Abrir Atenea".
  if (set_target) set_target(self->indicator, open_item);
  if (self->indicator_set_title) {
    self->indicator_set_title(self->indicator, "Atenea");
  }
}

// ---------------------------------------------------------------------------
// Canal con Dart

void OnPrimaryText(GtkClipboard*, const gchar* text, gpointer data) {
  FlMethodCall* call = FL_METHOD_CALL(data);
  g_autoptr(FlValue) result =
      text ? fl_value_new_string(text) : fl_value_new_null();
  fl_method_call_respond_success(call, result, nullptr);
  g_object_unref(call);
}

void RespondBool(FlMethodCall* call, gboolean value) {
  g_autoptr(FlValue) result = fl_value_new_bool(value);
  fl_method_call_respond_success(call, result, nullptr);
}

void OnMethodCall(FlMethodChannel*, FlMethodCall* call, gpointer data) {
  auto* self = static_cast<AteneaShell*>(data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);

  if (strcmp(method, "registerHotkey") == 0) {
    RespondBool(call, RegisterGnomeHotkey(LookupString(args, "accelerator")));
  } else if (strcmp(method, "show") == 0) {
    ShowLauncher(self, call);
  } else if (strcmp(method, "hide") == 0) {
    HideLauncher(self);
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else if (strcmp(method, "isVisible") == 0) {
    RespondBool(call, gtk_widget_get_visible(GTK_WIDGET(self->window)));
  } else if (strcmp(method, "setTrayTooltip") == 0) {
    const gchar* tooltip = LookupString(args, "tooltip");
    if (self->indicator && self->indicator_set_title && tooltip) {
      self->indicator_set_title(self->indicator, tooltip);
    }
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else if (strcmp(method, "readSelection") == 0) {
    // El texto seleccionado (seleccion PRIMARY), sin tocar el portapapeles.
    gtk_clipboard_request_text(gtk_clipboard_get(GDK_SELECTION_PRIMARY),
                               OnPrimaryText, g_object_ref(call));
  } else if (strcmp(method, "canPaste") == 0) {
    RespondBool(call, self->uinput_fd >= 0);
  } else if (strcmp(method, "paste") == 0) {
    RespondBool(call, SendCtrlV(self->uinput_fd));
  } else if (strcmp(method, "quit") == 0) {
    fl_method_call_respond_success(call, nullptr, nullptr);
    g_application_quit(g_application_get_default());
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

}  // namespace

AteneaShell* atenea_shell_new(GtkWindow* window, FlView* view) {
  auto* self = g_new0(AteneaShell, 1);
  self->window = window;
  self->uinput_fd = OpenVirtualKeyboard();
  if (self->uinput_fd < 0) {
    g_message(
        "Atenea: sin acceso a /dev/uinput; el resultado quedara en el "
        "portapapeles (ver linux/setup-paste.sh)");
  }

  FlEngine* engine = fl_view_get_engine(view);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel =
      fl_method_channel_new(fl_engine_get_binary_messenger(engine), kChannel,
                            FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, OnMethodCall, self,
                                            nullptr);

  g_signal_connect(window, "notify::is-active", G_CALLBACK(OnActiveChanged),
                   self);
  g_signal_connect(view, "first-frame", G_CALLBACK(OnFirstFrame), self);
  AddTrayIcon(self);
  return self;
}

void atenea_shell_free(AteneaShell* self) {
  if (!self) return;
  g_signal_handlers_disconnect_by_data(self->window, self);
  GtkWidget* view = gtk_bin_get_child(GTK_BIN(self->window));
  if (view) g_signal_handlers_disconnect_by_data(view, self);
  if (self->show_timeout) g_source_remove(self->show_timeout);
  g_clear_object(&self->pending_show);
  g_clear_object(&self->indicator);
  g_clear_object(&self->menu);
  g_clear_object(&self->channel);
  if (self->uinput_fd >= 0) {
    ioctl(self->uinput_fd, UI_DEV_DESTROY);
    close(self->uinput_fd);
  }
  // indicator_lib no se cierra: GObject puede tener tipos registrados de ella.
  g_free(self);
}

void atenea_shell_notify(AteneaShell* self, const char* method) {
  if (!self || !self->channel) return;
  fl_method_channel_invoke_method(self->channel, method, nullptr, nullptr,
                                  nullptr, nullptr);
}
