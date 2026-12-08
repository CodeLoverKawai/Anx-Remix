#ifndef WEBVIEW_CEF_TEXTURE_H_
#define WEBVIEW_CEF_TEXTURE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

struct WebviewCefTexture{
    FlPixelBufferTexture parent_instance;
    uint8_t *buffer = nullptr; // your pixel buffer.
    size_t buffer_capacity = 0;
    uint32_t width = 0;
    uint32_t height = 0;
};

struct WebviewCefTextureClass{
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
    if(_texture == nullptr || _texture->buffer == nullptr){
        return FALSE;
    }
    *out_buffer = _texture->buffer;
    *width = _texture->width;
    *height = _texture->height;
    return TRUE;
}

static void webview_cef_texture_finalize(GObject *object) {
    WebviewCefTexture *self = WEBVIEW_CEF_TEXTURE(object);
    if (self->buffer != nullptr) {
        delete[] self->buffer;
        self->buffer = nullptr;
        self->buffer_capacity = 0;
    }
    G_OBJECT_CLASS(webview_cef_texture_parent_class)->finalize(object);
}

static WebviewCefTexture* webview_cef_texture_new(){
    return WEBVIEW_CEF_TEXTURE(g_object_new(webview_cef_texture_get_type(), nullptr));
}

static void webview_cef_texture_class_init(WebviewCefTextureClass *klass)
{
    G_OBJECT_CLASS(klass)->finalize = webview_cef_texture_finalize;
    FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels = webview_cef_texture_copy_pixels;
}
static void webview_cef_texture_init(WebviewCefTexture *self) {}


#endif // WEBVIEW_CEF_TEXTURE_H_
