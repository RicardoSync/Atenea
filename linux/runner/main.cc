#include "my_application.h"

int main(int argc, char** argv) {
  // Atenea usa X11 (XWayland en Ubuntu con Wayland): en Wayland, GTK3
  // destruye la superficie al ocultar la ventana y Flutter deja de verse al
  // volver a mostrarla. Con X11 ademas se puede centrar y poner encima.
  // Si no hay X11 disponible, se usa Wayland.
  gdk_set_allowed_backends("x11,wayland");
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
