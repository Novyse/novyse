#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

#if GLIB_CHECK_VERSION(2, 74, 0)
#define NOVYSE_APPLICATION_FLAGS G_APPLICATION_DEFAULT_FLAGS
#else
#define NOVYSE_APPLICATION_FLAGS G_APPLICATION_FLAGS_NONE
#endif

struct _MyApplication {
  GtkApplication parent_instance;
  char **dart_entrypoint_arguments;
  gboolean start_hidden;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication *self, FlView *view) {
  if (self->start_hidden) {
    return;
  }
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void queue_resize_leaves(GtkWidget *widget) {
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget),
                         (GtkCallback)queue_resize_leaves, nullptr);
  } else {
    gtk_widget_queue_resize(widget);
  }
}

// TODO: remove when fixed
// Works around flutter/flutter#197519 (Flutter 3.50 on Wayland): GTK destroys
// the toplevel's wl_surface when the window is hidden, and FlView's subsurface
// renderer looks for the replacement before it exists, so a window shown again
// stays black. A resize makes the renderer look again once the window is
// mapped. Once the engine fix ships this is a harmless extra layout pass.
static gboolean window_map_cb(GtkWidget *window, GdkEvent *event,
                              gpointer view) {
  queue_resize_leaves(GTK_WIDGET(view));
  return FALSE;
}

// Implements GApplication::activate.
static void my_application_activate(GApplication *application) {
  MyApplication *self = MY_APPLICATION(application);

  // Launching the app again is forwarded here by GApplication instead of
  // starting a second process
  GList *windows = gtk_application_get_windows(GTK_APPLICATION(application));
  if (windows != nullptr) {
    GtkWidget *existing = GTK_WIDGET(windows->data);
    gtk_widget_show(existing);
    gtk_window_present(GTK_WINDOW(existing));
    return;
  }
  GtkWindow *window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  GtkWidget *header_bar = gtk_header_bar_new();
  gtk_widget_set_no_show_all(header_bar, TRUE);
  gtk_widget_hide(header_bar);
  gtk_window_set_titlebar(window, header_bar);

  gtk_window_set_default_icon_name(APPLICATION_ID);
  g_autofree gchar *exe_path = g_file_read_link("/proc/self/exe", nullptr);
  if (exe_path != nullptr) {
    g_autofree gchar *exe_dir = g_path_get_dirname(exe_path);
    g_autofree gchar *images_dir = g_build_filename(
        exe_dir, "data", "flutter_assets", "assets", "images", nullptr);
    const gchar *icon_candidates[] = {
        "icons/generated/icon_base.png",
        "novyse-icon-logo.png",
    };
    for (gsize i = 0; i < G_N_ELEMENTS(icon_candidates); i++) {
      g_autofree gchar *icon_path =
          g_build_filename(images_dir, icon_candidates[i], nullptr);
      if (!g_file_test(icon_path, G_FILE_TEST_EXISTS)) {
        continue;
      }
      g_autoptr(GError) icon_error = nullptr;
      g_autoptr(GdkPixbuf) icon =
          gdk_pixbuf_new_from_file(icon_path, &icon_error);
      if (icon == nullptr) {
        g_warning("Failed to load the window icon %s: %s", icon_path,
                  icon_error->message);
        continue;
      }
      gtk_window_set_default_icon(icon);
      break;
    }
  }

#ifndef APP_NAME
#define APP_NAME "Novyse"
#endif

#ifndef APP_DESCRIPTION
#define APP_DESCRIPTION "A desktop client for Novyse"
#endif

  gtk_window_set_title(window, APP_NAME);
  gtk_window_set_default_size(window, 1280, 720);
  gtk_window_set_decorated(window, FALSE);

  GdkGeometry minimum_size = {};
  minimum_size.min_width = 360;
  minimum_size.min_height = 600;
  gtk_window_set_geometry_hints(window, nullptr, &minimum_size,
                                GDK_HINT_MIN_SIZE);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView *view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));
  g_signal_connect(window, "map-event", G_CALLBACK(window_map_cb), view);

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication *application,
                                                  gchar ***arguments,
                                                  int *exit_status) {
  MyApplication *self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  self->start_hidden = FALSE;
  for (gchar **arg = self->dart_entrypoint_arguments; arg != nullptr && *arg != nullptr;
       arg++) {
    if (g_strcmp0(*arg, "--hidden") == 0) {
      self->start_hidden = TRUE;
      break;
    }
  }

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication *application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.
  g_set_application_name(APP_NAME);

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication *application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject *object) {
  MyApplication *self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass *klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication *self) {}

MyApplication *my_application_new() {
  g_setenv("GTK_CSD", "1", TRUE);

  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     NOVYSE_APPLICATION_FLAGS, nullptr));
}
