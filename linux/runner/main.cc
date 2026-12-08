#include <glib.h>

#include "my_application.h"

int main(int argc, char** argv) {
  if (g_getenv("SNAP") != nullptr &&
      g_getenv("GIO_USE_PROXY_RESOLVER") == nullptr) {
    g_setenv("GIO_USE_PROXY_RESOLVER", "libproxy", 0);
  }

  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
