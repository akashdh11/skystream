#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <X11/Xatom.h>
#include <gdk/gdkx.h>
#endif
#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif

#include <cerrno>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  FlMethodChannel* foreground_channel;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Brings the window forward with the token that the desktop gave to a second
// launch of the app (lib/app/desktop/foreground.dart). A window that asks
// without one stays where it is under Wayland.
static void present_with_token(GtkWindow* window, const gchar* token) {
#ifdef GDK_WINDOWING_WAYLAND
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window));
  if (GDK_IS_WAYLAND_DISPLAY(display)) {
    // gtk_window_present() uses up the display's id. gtk_window_set_startup_id()
    // would activate the window at once, and present() would then ask again,
    // without the token.
    gdk_wayland_display_set_startup_notification_id(display, token);
    gtk_window_present(window);
    return;
  }
#endif
  // X11: the id ends in the time of the person's click, which GTK reads.
  gtk_window_set_startup_id(window, token);
  gtk_window_present(window);
}

#ifdef GDK_WINDOWING_X11
// Gives the window the app's picture. Under X11 some desktops, XFCE and MATE
// among them, show the one that a window carries. Wayland has none: there the
// desktop goes by the app's id.
static void set_icon(GtkWindow* window) {
  g_autofree gchar* program = g_file_read_link("/proc/self/exe", nullptr);
  if (program == nullptr) return;
  g_autofree gchar* folder = g_path_get_dirname(program);
  GList* icons = nullptr;
  // Beside the program by linux/CMakeLists.txt.
  const gchar* const names[] = {"32.png", "48.png", "64.png", "128.png"};
  for (const gchar* name : names) {
    g_autofree gchar* file =
        g_build_filename(folder, "data", "icons", name, nullptr);
    g_autoptr(GError) error = nullptr;
    GdkPixbuf* icon = gdk_pixbuf_new_from_file(file, &error);
    if (icon == nullptr) {
      g_warning("Failed to read %s: %s", file, error->message);
    } else {
      icons = g_list_prepend(icons, icon);
    }
  }
  gtk_window_set_icon_list(window, icons);
  g_list_free_full(icons, g_object_unref);
}

// Gives another window the picture of this one: the player's, which comes with
// mpv's own (lib/app/desktop/desktop_engine.dart). It may have gone meanwhile,
// which X11 calls an error, and an error that nobody catches ends the app.
static void copy_icon(GtkWidget* from, Window to) {
  GdkDisplay* display = gtk_widget_get_display(from);
  GdkWindow* window = gtk_widget_get_window(from);
  if (!GDK_IS_X11_DISPLAY(display) || window == nullptr) return;
  Display* x11 = GDK_DISPLAY_XDISPLAY(display);
  const Atom icon =
      gdk_x11_get_xatom_by_name_for_display(display, "_NET_WM_ICON");
  Atom type = None;
  int format = 0;
  unsigned long count = 0;
  unsigned long left = 0;
  unsigned char* data = nullptr;
  gdk_x11_display_error_trap_push(display);
  XGetWindowProperty(x11, GDK_WINDOW_XID(window), icon, 0, G_MAXLONG, False,
                     XA_CARDINAL, &type, &format, &count, &left, &data);
  if (count > 0) {
    XChangeProperty(x11, to, icon, type, format, PropModeReplace, data,
                    static_cast<int>(count));
  }
  // Waits until the X server has answered for both.
  if (gdk_x11_display_error_trap_pop(display) != 0) {
    g_debug("The player's window went before it had its icon");
  }
  if (data != nullptr) XFree(data);
}
#endif

static void foreground_method_call_cb(FlMethodChannel* channel,
                                      FlMethodCall* call, gpointer user_data) {
  g_autoptr(FlMethodResponse) response = nullptr;
  const gchar* method = fl_method_call_get_name(call);
  FlValue* value = fl_method_call_get_args(call);
  GtkWidget* window = gtk_widget_get_toplevel(GTK_WIDGET(user_data));
  if (g_strcmp0(method, "icon") == 0) {
#ifdef GDK_WINDOWING_X11
    if (value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_INT) {
      copy_icon(window, static_cast<Window>(fl_value_get_int(value)));
    }
#endif
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (g_strcmp0(method, "present") != 0) {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  } else if (value == nullptr ||
             fl_value_get_type(value) != FL_VALUE_TYPE_STRING) {
    response = FL_METHOD_RESPONSE(
        fl_method_error_response_new("no-token", "present needs a token", nullptr));
  } else if (!GTK_IS_WINDOW(window)) {
    response = FL_METHOD_RESPONSE(
        fl_method_error_response_new("no-window", "the view has no window", nullptr));
  } else {
    present_with_token(GTK_WINDOW(window), fl_value_get_string(value));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  }
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(call, response, &error)) {
    g_warning("Failed to answer skystream/foreground: %s", error->message);
  }
}

// Has a widget and all in it told their size again, also if it is the same.
static void tell_size_again(GtkWidget* widget, gpointer) {
  gtk_widget_queue_resize(widget);
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), tell_size_again, nullptr);
  }
}

// Called once the window shows. On Wayland one that was hidden, as while a film
// plays in the player's own window, has a new surface then. Flutter 3.50 looks
// for it only when the view is told its size: the window would stay black until
// the viewer makes it larger or smaller.
static gboolean window_mapped_cb(GtkWidget* view) {
  tell_size_again(view, nullptr);
  return GDK_EVENT_PROPAGATE;
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
    set_icon(window);
  }
#endif
  // The desktop shows this one in its overview and its window list, also where
  // the bar below has the title. Without it that is the program's id.
  gtk_window_set_title(window, SKYSTREAM_TITLE);
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, SKYSTREAM_TITLE);
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  }

  gtk_window_set_default_size(window, 1280, 720);
  // Enforce a minimum content size — prevents the user from collapsing
  // the window to a zero-pixel slit. 800×600 covers the smallest layout
  // we ship (sidebar + content row stays usable). Audit H12.
  gtk_widget_set_size_request(GTK_WIDGET(window), 800, 600);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  // challenge_browser lays its pages over Flutter's view.
  GtkWidget* overlay = gtk_overlay_new();
  gtk_widget_show(overlay);
  gtk_container_add(GTK_CONTAINER(overlay), GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), overlay);

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));
  g_signal_connect_swapped(window, "map-event", G_CALLBACK(window_mapped_cb),
                           view);

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_clear_object(&self->foreground_channel);
  self->foreground_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "skystream/foreground", FL_METHOD_CODEC(codec));
  // Calls come from the view's own engine, so none comes once the view is gone.
  fl_method_channel_set_method_call_handler(
      self->foreground_channel, foreground_method_call_cb, view, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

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
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->foreground_channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

#ifdef SKYSTREAM_PREVIEW
// Makes BASE/APPLICATION_ID, private to the user.
static void make_channel_folder(const gchar* base) {
  g_autofree gchar* folder = g_build_filename(base, APPLICATION_ID, nullptr);
  if (g_mkdir_with_parents(folder, 0700) != 0) {
    g_warning("Failed to create %s: %s", folder, g_strerror(errno));
  }
}
#endif

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

#ifdef SKYSTREAM_PREVIEW
  // path_provider uses the data and cache folders named for the application ID
  // only when they exist. Otherwise it falls back to the ones named for the
  // binary, ~/.local/share/skystream and ~/.cache/skystream, which a production
  // SkyStream may already use. Made before Dart runs, so a preview build never
  // reads or writes them.
  make_channel_folder(g_get_user_data_dir());
  make_channel_folder(g_get_user_cache_dir());
#endif

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
