#ifndef WEBVIEW_CEF_TEXTURE_H_
#define WEBVIEW_CEF_TEXTURE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

struct WebviewCefTexture {
    FlPixelBufferTexture parent_instance;
    GMutex mutex;
    uint8_t *front_buffer;
    size_t front_capacity;
    uint32_t front_width;
    uint32_t front_height;

    uint8_t *back_buffer;
    size_t back_capacity;
    uint32_t back_width;
    uint32_t back_height;
    gboolean has_new_frame;
};

struct WebviewCefTextureClass {
    FlPixelBufferTextureClass parent_class;
};

G_DEFINE_TYPE(WebviewCefTexture,
              webview_cef_texture,
              fl_pixel_buffer_texture_get_type())

#define WEBVIEW_CEF_TEXTURE(obj) \
    (G_TYPE_CHECK_INSTANCE_CAST((obj), webview_cef_texture_get_type(), WebviewCefTexture))

static gboolean webview_cef_texture_copy_pixels(FlPixelBufferTexture *texture,
                                                const uint8_t **out_buffer,
                                                uint32_t *width,
                                                uint32_t *height,
                                                GError **error) {
    WebviewCefTexture *_texture = WEBVIEW_CEF_TEXTURE(texture);
    if (_texture == nullptr) {
        return FALSE;
    }
    g_mutex_lock(&_texture->mutex);
    if (_texture->has_new_frame &&
        _texture->back_buffer != nullptr &&
        _texture->back_width > 0 &&
        _texture->back_height > 0) {
        uint8_t *tmp_buf = _texture->front_buffer;
        size_t tmp_cap = _texture->front_capacity;

        _texture->front_buffer = _texture->back_buffer;
        _texture->front_capacity = _texture->back_capacity;
        _texture->front_width = _texture->back_width;
        _texture->front_height = _texture->back_height;

        _texture->back_buffer = tmp_buf;
        _texture->back_capacity = tmp_cap;
        _texture->has_new_frame = FALSE;
    }
    if (_texture->front_buffer == nullptr ||
        _texture->front_width == 0 ||
        _texture->front_height == 0) {
        g_mutex_unlock(&_texture->mutex);
        return FALSE;
    }
    *out_buffer = _texture->front_buffer;
    *width = _texture->front_width;
    *height = _texture->front_height;
    g_mutex_unlock(&_texture->mutex);
    return TRUE;
}

static void webview_cef_texture_finalize(GObject *object) {
    WebviewCefTexture *self = WEBVIEW_CEF_TEXTURE(object);
    g_mutex_lock(&self->mutex);
    delete[] self->front_buffer;
    self->front_buffer = nullptr;
    self->front_capacity = 0;
    delete[] self->back_buffer;
    self->back_buffer = nullptr;
    self->back_capacity = 0;
    g_mutex_unlock(&self->mutex);
    g_mutex_clear(&self->mutex);
    G_OBJECT_CLASS(webview_cef_texture_parent_class)->finalize(object);
}

static WebviewCefTexture* webview_cef_texture_new() {
    return WEBVIEW_CEF_TEXTURE(g_object_new(webview_cef_texture_get_type(), nullptr));
}

static void webview_cef_texture_class_init(WebviewCefTextureClass *klass) {
    G_OBJECT_CLASS(klass)->finalize = webview_cef_texture_finalize;
    FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels = webview_cef_texture_copy_pixels;
}

static void webview_cef_texture_init(WebviewCefTexture *self) {
    g_mutex_init(&self->mutex);
    self->front_buffer = nullptr;
    self->front_capacity = 0;
    self->front_width = 0;
    self->front_height = 0;
    self->back_buffer = nullptr;
    self->back_capacity = 0;
    self->back_width = 0;
    self->back_height = 0;
    self->has_new_frame = FALSE;
}


#endif // WEBVIEW_CEF_TEXTURE_H_
