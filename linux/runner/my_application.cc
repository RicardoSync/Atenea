#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "atenea_shell.h"
#include "flutter/generated_plugin_registrant.h"

// Argumento con el que el atajo de GNOME lanza Atenea (ver atenea_shell.cc).
static constexpr char kHotkeyArg[] = "--hotkey";

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;
  AteneaShell* shell;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Cerrar la ventana (Alt+F4) solo la oculta: Atenea sigue en la bandeja.
static gboolean on_delete_event(GtkWidget* widget, GdkEvent*, gpointer) {
  gtk_widget_hide(widget);
  return TRUE;
}

static void set_window_icon(GtkWindow* window) {
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (!exe) return;
  g_autofree gchar* dir = g_path_get_dirname(exe);
  g_autofree gchar* icon =
      g_build_filename(dir, "data", "atenea-tray.png", nullptr);
  gtk_window_set_icon_from_file(window, icon, nullptr);
}

// Crea la ventana del launcher. Se oculta tras el primer frame: luego solo
// aparece con el atajo global o desde la bandeja.
static void create_window(MyApplication* self) {
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(self)));
  self->window = window;
  gtk_window_set_title(window, "Atenea");
  gtk_window_set_default_size(window, 560, 440);
  gtk_window_set_resizable(window, FALSE);
  gtk_window_set_decorated(window, FALSE);
  gtk_window_set_skip_taskbar_hint(window, TRUE);
  gtk_window_set_skip_pager_hint(window, TRUE);
  gtk_window_set_type_hint(window, GDK_WINDOW_TYPE_HINT_DIALOG);
  gtk_window_set_position(window, GTK_WIN_POS_CENTER_ALWAYS);
  set_window_icon(window);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_delete_event),
                   nullptr);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#14234B");  // Azul marino de la marca.
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Flutter necesita la vista realizada para empezar a dibujar aunque la
  // ventana siga oculta.
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  self->shell = atenea_shell_new(window, view);

  // Flutter no dibuja en una ventana que nunca se mostro: se muestra ahora y
  // el shell la oculta en cuanto llega el primer frame.
  gtk_widget_show(GTK_WIDGET(window));
  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::activate (p. ej. activacion por D-Bus).
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (!self->window) {
    create_window(self);
  } else {
    atenea_shell_notify(self->shell, "trayOpen");
  }
}

// Implements GApplication::command_line. Atenea es de instancia unica: si ya
// corre, GApplication entrega aqui los argumentos de la segunda instancia
// (que termina enseguida). Con --hotkey es el atajo global de GNOME.
static int my_application_command_line(GApplication* application,
                                       GApplicationCommandLine* command_line) {
  MyApplication* self = MY_APPLICATION(application);
  gint argc = 0;
  g_auto(GStrv) argv = g_application_command_line_get_arguments(command_line,
                                                               &argc);
  gboolean hotkey = FALSE;
  g_autoptr(GStrvBuilder) dart_args = g_strv_builder_new();
  // El primer argumento es el ejecutable.
  for (gint i = 1; i < argc; i++) {
    if (g_strcmp0(argv[i], kHotkeyArg) == 0) {
      hotkey = TRUE;
    } else {
      g_strv_builder_add(dart_args, argv[i]);
    }
  }

  if (!self->window) {
    g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
    self->dart_entrypoint_arguments = g_strv_builder_end(dart_args);
    create_window(self);
  } else {
    atenea_shell_notify(self->shell, hotkey ? "hotkey" : "trayOpen");
  }
  return 0;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  g_clear_pointer(&self->shell, atenea_shell_free);
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->shell, atenea_shell_free);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->command_line = my_application_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file.
  g_set_prgname(APPLICATION_ID);

  // Sin G_APPLICATION_NON_UNIQUE: una sola instancia (como el mutex de
  // Windows); las siguientes le pasan sus argumentos a la primera.
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_HANDLES_COMMAND_LINE,
                                     nullptr));
}
