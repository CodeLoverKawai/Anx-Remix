#ifndef ANX_WEBKIT_GTK_VIEW_H_
#define ANX_WEBKIT_GTK_VIEW_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

G_BEGIN_DECLS

typedef struct _AnxWebKitGtkManager AnxWebKitGtkManager;

AnxWebKitGtkManager* anx_webkit_gtk_manager_new(GtkOverlay* overlay,
                                                FlView* fl_view);
void anx_webkit_gtk_manager_free(AnxWebKitGtkManager* manager);

G_END_DECLS

#endif  // ANX_WEBKIT_GTK_VIEW_H_
