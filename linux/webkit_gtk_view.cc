#include "webkit_gtk_view.h"

#include <webkit2/webkit2.h>
#include <jsc/jsc.h>

#include <cmath>
#include <cstring>
#include <string>

static const char* kChannelName = "com.pitufus.anx_remix/webkit_gtk";

// Injected at document start so foliate-js / book.js works identically to
// flutter_inappwebview without modifying any JS assets.
static const char* kBridgeInitScript = R"JS(
(function() {
  if (window.__anxWebKitBridgeInstalled) return;
  window.__anxWebKitBridgeInstalled = true;

  let nextId = 1;
  const pending = new Map();

  window.__anxResolveHandler = function(id, resultJson, errorMsg) {
    const entry = pending.get(id);
    if (!entry) return;
    pending.delete(id);
    if (errorMsg) {
      entry.reject(new Error(errorMsg));
    } else {
      try {
        entry.resolve(resultJson ? JSON.parse(resultJson) : undefined);
      } catch (e) {
        entry.resolve(resultJson);
      }
    }
  };

  window.flutter_inappwebview = {
    callHandler: function(name, ...args) {
      return new Promise((resolve, reject) => {
        const id = nextId++;
        pending.set(id, { resolve, reject });
        try {
          window.webkit.messageHandlers.anxBridge.postMessage(
            JSON.stringify({ id: id, name: name, args: args })
          );
        } catch (e) {
          pending.delete(id);
          reject(e);
        }
      });
    }
  };

  const origLog = console.log;
  const origWarn = console.warn;
  const origError = console.error;
  function forwardConsole(level, args) {
    try {
      const msg = Array.from(args).map(a => {
        if (typeof a === 'string') return a;
        try { return JSON.stringify(a); } catch (_) { return String(a); }
      }).join(' ');
      window.webkit.messageHandlers.anxConsole.postMessage(
        JSON.stringify({ level: level, message: msg })
      );
    } catch (_) {}
  }
  console.log = function() { forwardConsole('log', arguments); origLog.apply(console, arguments); };
  console.warn = function() { forwardConsole('warn', arguments); origWarn.apply(console, arguments); };
  console.error = function() { forwardConsole('error', arguments); origError.apply(console, arguments); };
})();
)JS";

struct _AnxWebKitGtkManager {
  GtkOverlay* overlay;
  FlView* fl_view;
  GtkWidget* fixed_container;
  GtkWidget* webview;
  FlMethodChannel* channel;
  bool visible;
  int x;
  int y;
  int width;
  int height;
};

static double get_double_arg(FlValue* args, const char* key, double fallback) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* val = fl_value_lookup_string(args, key);
  if (val == nullptr) return fallback;
  if (fl_value_get_type(val) == FL_VALUE_TYPE_FLOAT) {
    return fl_value_get_float(val);
  }
  if (fl_value_get_type(val) == FL_VALUE_TYPE_INT) {
    return static_cast<double>(fl_value_get_int(val));
  }
  return fallback;
}

static const char* get_string_arg(FlValue* args, const char* key) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return nullptr;
  }
  FlValue* val = fl_value_lookup_string(args, key);
  if (val == nullptr || fl_value_get_type(val) != FL_VALUE_TYPE_STRING) {
    return nullptr;
  }
  return fl_value_get_string(val);
}

static bool get_bool_arg(FlValue* args, const char* key, bool fallback) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* val = fl_value_lookup_string(args, key);
  if (val == nullptr || fl_value_get_type(val) != FL_VALUE_TYPE_BOOL) {
    return fallback;
  }
  return fl_value_get_bool(val);
}

static void on_js_bridge_message(WebKitUserContentManager* /*ucm*/,
                                 WebKitJavascriptResult* js_result,
                                 gpointer user_data) {
  auto* self = static_cast<AnxWebKitGtkManager*>(user_data);
  if (self == nullptr || self->channel == nullptr) return;

  JSCValue* value = webkit_javascript_result_get_js_value(js_result);
  if (value == nullptr || !jsc_value_is_string(value)) return;

  gchar* json_str = jsc_value_to_string(value);
  if (json_str == nullptr) return;

  g_autoptr(FlValue) payload = fl_value_new_string(json_str);
  fl_method_channel_invoke_method(self->channel, "onJsHandler", payload,
                                  nullptr, nullptr, nullptr);
  g_free(json_str);
}

static void on_js_console_message(WebKitUserContentManager* /*ucm*/,
                                  WebKitJavascriptResult* js_result,
                                  gpointer user_data) {
  auto* self = static_cast<AnxWebKitGtkManager*>(user_data);
  if (self == nullptr || self->channel == nullptr) return;

  JSCValue* value = webkit_javascript_result_get_js_value(js_result);
  if (value == nullptr || !jsc_value_is_string(value)) return;

  gchar* json_str = jsc_value_to_string(value);
  if (json_str == nullptr) return;

  g_autoptr(FlValue) payload = fl_value_new_string(json_str);
  fl_method_channel_invoke_method(self->channel, "onConsoleMessage", payload,
                                  nullptr, nullptr, nullptr);
  g_free(json_str);
}

static void on_load_changed(WebKitWebView* webview,
                            WebKitLoadEvent load_event,
                            gpointer user_data) {
  auto* self = static_cast<AnxWebKitGtkManager*>(user_data);
  if (self == nullptr || self->channel == nullptr) return;

  if (load_event == WEBKIT_LOAD_FINISHED) {
    const gchar* uri = webkit_web_view_get_uri(webview);
    g_autoptr(FlValue) payload = fl_value_new_string(uri ? uri : "");
    fl_method_channel_invoke_method(self->channel, "onLoadStop", payload,
                                    nullptr, nullptr, nullptr);
  }
}

static void destroy_webview(AnxWebKitGtkManager* self) {
  if (self->webview != nullptr) {
    if (GTK_IS_WIDGET(self->webview)) {
      gtk_widget_destroy(self->webview);
    }
    self->webview = nullptr;
  }
  if (self->fixed_container != nullptr && GTK_IS_WIDGET(self->fixed_container)) {
    gtk_widget_hide(self->fixed_container);
  }
  if (self->fl_view != nullptr && GTK_IS_WIDGET(self->fl_view)) {
    gtk_widget_grab_focus(GTK_WIDGET(self->fl_view));
  }
  self->visible = false;
}

static void apply_bounds(AnxWebKitGtkManager* self) {
  if (self->webview == nullptr || self->fixed_container == nullptr) return;
  int w = self->width > 1 ? self->width : 1;
  int h = self->height > 1 ? self->height : 1;
  gtk_fixed_move(GTK_FIXED(self->fixed_container), self->webview, self->x, self->y);
  gtk_widget_set_size_request(self->webview, w, h);
}

static void apply_visibility(AnxWebKitGtkManager* self) {
  if (self->fixed_container == nullptr) return;
  if (self->visible && self->webview != nullptr) {
    gtk_widget_show(self->fixed_container);
    gtk_widget_show(self->webview);
  } else {
    if (self->webview != nullptr) {
      gtk_widget_hide(self->webview);
    }
    gtk_widget_hide(self->fixed_container);
    if (self->fl_view != nullptr) {
      gtk_widget_grab_focus(GTK_WIDGET(self->fl_view));
    }
  }
}

static void ensure_webview(AnxWebKitGtkManager* self) {
  if (self->webview != nullptr) return;

  if (self->fixed_container == nullptr) {
    self->fixed_container = gtk_fixed_new();
    gtk_overlay_add_overlay(self->overlay, self->fixed_container);
    gtk_overlay_set_overlay_pass_through(self->overlay, self->fixed_container, FALSE);
  }

  WebKitUserContentManager* ucm = webkit_user_content_manager_new();
  WebKitUserScript* bridge_script = webkit_user_script_new(
      kBridgeInitScript,
      WEBKIT_USER_CONTENT_INJECT_ALL_FRAMES,
      WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START,
      nullptr,
      nullptr);
  webkit_user_content_manager_add_script(ucm, bridge_script);
  webkit_user_script_unref(bridge_script);

  g_signal_connect(ucm, "script-message-received::anxBridge",
                   G_CALLBACK(on_js_bridge_message), self);
  webkit_user_content_manager_register_script_message_handler(ucm, "anxBridge");

  g_signal_connect(ucm, "script-message-received::anxConsole",
                   G_CALLBACK(on_js_console_message), self);
  webkit_user_content_manager_register_script_message_handler(ucm, "anxConsole");

  self->webview = webkit_web_view_new_with_user_content_manager(ucm);
  g_object_unref(ucm);

  WebKitSettings* settings = webkit_web_view_get_settings(WEBKIT_WEB_VIEW(self->webview));
  webkit_settings_set_enable_javascript(settings, TRUE);
  webkit_settings_set_allow_file_access_from_file_urls(settings, TRUE);
  webkit_settings_set_allow_universal_access_from_file_urls(settings, TRUE);
  webkit_settings_set_enable_developer_extras(settings, TRUE);
  webkit_settings_set_enable_webgl(settings, TRUE);

  g_signal_connect(self->webview, "load-changed",
                   G_CALLBACK(on_load_changed), self);

  gtk_fixed_put(GTK_FIXED(self->fixed_container), self->webview, self->x, self->y);
  apply_bounds(self);
}

static void on_eval_js_finished(GObject* source_object,
                                GAsyncResult* res,
                                gpointer user_data) {
  g_autoptr(FlMethodCall) method_call = FL_METHOD_CALL(user_data);
  g_autoptr(GError) error = nullptr;

  JSCValue* value = webkit_web_view_evaluate_javascript_finish(
      WEBKIT_WEB_VIEW(source_object), res, &error);
  if (error != nullptr) {
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (value == nullptr || jsc_value_is_undefined(value) || jsc_value_is_null(value)) {
    if (value != nullptr) g_object_unref(value);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  gchar* json_str = jsc_value_to_json(value, 0);
  g_object_unref(value);

  if (json_str != nullptr) {
    g_autoptr(FlValue) result = fl_value_new_string(json_str);
    fl_method_call_respond_success(method_call, result, nullptr);
    g_free(json_str);
  } else {
    fl_method_call_respond_success(method_call, nullptr, nullptr);
  }
}

static void on_call_async_js_finished(GObject* source_object,
                                      GAsyncResult* res,
                                      gpointer user_data) {
  g_autoptr(FlMethodCall) method_call = FL_METHOD_CALL(user_data);
  g_autoptr(GError) error = nullptr;

  JSCValue* value = webkit_web_view_call_async_javascript_function_finish(
      WEBKIT_WEB_VIEW(source_object), res, &error);
  if (error != nullptr) {
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "error", fl_value_new_string(error->message));
    fl_method_call_respond_success(method_call, map, nullptr);
    return;
  }

  g_autoptr(FlValue) map = fl_value_new_map();
  if (value != nullptr && !jsc_value_is_undefined(value) && !jsc_value_is_null(value)) {
    gchar* json_str = jsc_value_to_json(value, 0);
    if (json_str != nullptr) {
      fl_value_set_string_take(map, "valueJson", fl_value_new_string(json_str));
      g_free(json_str);
    }
  }
  if (value != nullptr) g_object_unref(value);
  fl_method_call_respond_success(method_call, map, nullptr);
}

static void method_call_cb(FlMethodChannel* /*channel*/,
                           FlMethodCall* method_call,
                           gpointer user_data) {
  auto* self = static_cast<AnxWebKitGtkManager*>(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  if (strcmp(method, "create") == 0) {
    self->x = static_cast<int>(std::round(get_double_arg(args, "x", 0)));
    self->y = static_cast<int>(std::round(get_double_arg(args, "y", 0)));
    self->width = static_cast<int>(std::round(get_double_arg(args, "width", 800)));
    self->height = static_cast<int>(std::round(get_double_arg(args, "height", 600)));
    self->visible = get_bool_arg(args, "visible", true);

    destroy_webview(self);
    ensure_webview(self);
    apply_bounds(self);
    apply_visibility(self);

    const char* url = get_string_arg(args, "url");
    if (url != nullptr && url[0] != '\0') {
      webkit_web_view_load_uri(WEBKIT_WEB_VIEW(self->webview), url);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (strcmp(method, "loadUrl") == 0) {
    const char* url = get_string_arg(args, "url");
    if (self->webview != nullptr && url != nullptr && url[0] != '\0') {
      webkit_web_view_load_uri(WEBKIT_WEB_VIEW(self->webview), url);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (strcmp(method, "setBounds") == 0) {
    self->x = static_cast<int>(std::round(get_double_arg(args, "x", self->x)));
    self->y = static_cast<int>(std::round(get_double_arg(args, "y", self->y)));
    self->width = static_cast<int>(std::round(get_double_arg(args, "width", self->width)));
    self->height = static_cast<int>(std::round(get_double_arg(args, "height", self->height)));
    apply_bounds(self);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (strcmp(method, "setVisible") == 0) {
    self->visible = get_bool_arg(args, "visible", true);
    apply_visibility(self);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (strcmp(method, "setInputPassthrough") == 0) {
    bool passthrough = get_bool_arg(args, "passthrough", false);
    if (self->fixed_container != nullptr && self->overlay != nullptr) {
      gtk_overlay_set_overlay_pass_through(
          self->overlay, self->fixed_container, passthrough ? TRUE : FALSE);
    }
    if (self->webview != nullptr) {
      gtk_widget_set_sensitive(self->webview, passthrough ? FALSE : TRUE);
    }
    if (passthrough && self->fl_view != nullptr) {
      gtk_widget_grab_focus(GTK_WIDGET(self->fl_view));
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (strcmp(method, "evaluateJavascript") == 0) {
    const char* source = get_string_arg(args, "source");
    if (self->webview == nullptr || source == nullptr) {
      fl_method_call_respond_success(method_call, nullptr, nullptr);
      return;
    }
    g_object_ref(method_call);
    webkit_web_view_evaluate_javascript(
        WEBKIT_WEB_VIEW(self->webview),
        source,
        -1,
        nullptr,
        nullptr,
        nullptr,
        on_eval_js_finished,
        method_call);
    return;
  }

  if (strcmp(method, "callAsyncJavaScript") == 0) {
    const char* body = get_string_arg(args, "functionBody");
    const char* args_json = get_string_arg(args, "argumentsJson");
    if (self->webview == nullptr || body == nullptr) {
      fl_method_call_respond_success(method_call, nullptr, nullptr);
      return;
    }
    // Wrap arguments JSON parsing so all named keys become local variables
    // matching flutter_inappwebview's callAsyncJavaScript semantics.
    std::string wrapper = "const __anxArgs = ";
    wrapper += (args_json && args_json[0] != '\0') ? args_json : "{}";
    wrapper += ";\n";
    wrapper += "const __anxKeys = Object.keys(__anxArgs);\n";
    wrapper += "const __anxVals = __anxKeys.map(k => __anxArgs[k]);\n";
    wrapper += "const __anxFn = Object.getPrototypeOf(async function(){}).constructor(...__anxKeys, ";
    // Safely embed body via JSON-like escaping using a GVariant string argument
    GVariantBuilder builder;
    g_variant_builder_init(&builder, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&builder, "{sv}", "__anxBody", g_variant_new_string(body));
    GVariant* gargs = g_variant_builder_end(&builder);
    wrapper += "__anxBody);\nreturn await __anxFn(...__anxVals);";

    g_object_ref(method_call);
    webkit_web_view_call_async_javascript_function(
        WEBKIT_WEB_VIEW(self->webview),
        wrapper.c_str(),
        -1,
        gargs,
        nullptr,
        nullptr,
        nullptr,
        on_call_async_js_finished,
        method_call);
    return;
  }

  if (strcmp(method, "resolveJsHandler") == 0) {
    if (self->webview != nullptr) {
      int id = static_cast<int>(get_double_arg(args, "id", 0));
      const char* result_json = get_string_arg(args, "resultJson");
      const char* err_msg = get_string_arg(args, "error");

      GVariantBuilder builder;
      g_variant_builder_init(&builder, G_VARIANT_TYPE_VARDICT);
      g_variant_builder_add(&builder, "{sv}", "id", g_variant_new_int32(id));
      g_variant_builder_add(&builder, "{sv}", "res",
                            g_variant_new_string(result_json ? result_json : ""));
      g_variant_builder_add(&builder, "{sv}", "err",
                            g_variant_new_string(err_msg ? err_msg : ""));
      GVariant* gargs = g_variant_builder_end(&builder);

      webkit_web_view_call_async_javascript_function(
          WEBKIT_WEB_VIEW(self->webview),
          "window.__anxResolveHandler && window.__anxResolveHandler(id, res || null, err || null);",
          -1,
          gargs,
          nullptr,
          nullptr,
          nullptr,
          nullptr,
          nullptr);
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (strcmp(method, "dispose") == 0) {
    destroy_webview(self);
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  fl_method_call_respond_not_implemented(method_call, nullptr);
}

AnxWebKitGtkManager* anx_webkit_gtk_manager_new(GtkOverlay* overlay,
                                                FlView* fl_view) {
  auto* self = new AnxWebKitGtkManager();
  self->overlay = overlay;
  self->fl_view = fl_view;
  self->fixed_container = nullptr;
  self->webview = nullptr;
  self->visible = false;
  self->x = 0;
  self->y = 0;
  self->width = 1;
  self->height = 1;

  FlEngine* engine = fl_view_get_engine(fl_view);
  FlBinaryMessenger* messenger = fl_engine_get_binary_messenger(engine);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(messenger, kChannelName, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_call_cb, self, nullptr);

  return self;
}

void anx_webkit_gtk_manager_free(AnxWebKitGtkManager* manager) {
  if (manager == nullptr) return;
  if (manager->channel != nullptr) {
    fl_method_channel_set_method_call_handler(manager->channel, nullptr, nullptr, nullptr);
    g_object_unref(manager->channel);
    manager->channel = nullptr;
  }
  destroy_webview(manager);
  delete manager;
}
