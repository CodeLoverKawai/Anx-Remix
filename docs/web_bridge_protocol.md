# Anx-Remix Web Bridge Protocol

When Anx-Remix runs on Flutter Web inside a host application (e.g., an `<iframe>` or WebView container), library metadata, book importing, and reading progress synchronize with the host window via `window.postMessage`.

## Security & Origin Policy

Origin validation is enforced by [`WebBridgeOriginPolicy`](../lib/service/web_bridge_parser.dart) on the Flutter side and `resolveParentOrigin()` in [`assets/foliate-js/src/book.js`](../assets/foliate-js/src/book.js):

1. **Explicit allowlist (recommended)**: Pass a comma-separated list of trusted host origins at build time:
   ```bash
   flutter build web --dart-define=ANX_HOST_ORIGINS=https://app.example.com,http://localhost:3000
   ```
2. **Fallback 1**: Origin of `document.referrer` (when `http:` or `https:`).
3. **Fallback 2**: `window.location.origin` (same-origin embedding).
4. Incoming `message` events are rejected unless `event.origin` is in the allowlist and `event.source === window.parent` (when embedded). Outgoing `postMessage` calls use the resolved `targetOrigin` instead of `'*'`.

### Customizing the Foliate Reader URL on Web

By default on Web, `generateUrl()` targets `assets://./foliate/index.html` (for hosts intercepting `assets://`). For standard HTTP(S) Flutter Web deployments, override via:

```bash
flutter build web --dart-define=ANX_FOLIATE_URL=assets/assets/foliate-js/index.html
```

---

## Messages: Anx-Remix → Host (`window.parent.postMessage`)

All payloads are JSON-encoded strings with a `type` discriminator:

| `type` | Payload fields | Description |
|---|---|---|
| `anx-request-books` | `{ type }` | Sent on initialization to request the current library list. |
| `anx-request-import` | `{ type }` | Requests the host to open its file picker / import flow. |
| `anx-open-book` | `{ type, id, filePath, title, author, lastReadPosition, readingPercentage }` | Notifies the host that the user opened a book. |
| `anx-delete-book` | `{ type, id, filePath }` | Requests deletion of a book from the host store. |
| `anx-update-progress` | `{ type, id, filePath, percentage, cfi }` | Reports reading progress updates (`0.0`–`1.0` and EPUB CFI). |

---

## Messages: Host → Anx-Remix (`window.addEventListener('message')`)

| `type` | Payload fields | Description |
|---|---|---|
| `anx-sync-books` | `{ type, books: BookPayload[] }` | Replaces `BookDao.webBooks` and refreshes `bookListProvider`. |
| `anx-book-imported` | `{ type, book: BookPayload }` | Prepends/replaces a single imported book (deduplicated by `filePath`) and refreshes `bookListProvider`. |

### `BookPayload` schema

```json
{
  "id": 42,
  "title": "Dune",
  "author": "Frank Herbert",
  "coverPath": "covers/dune.jpg",
  "filePath": "books/dune.epub",
  "lastReadPosition": "epubcfi(/6/2)",
  "readingPercentage": 0.42,
  "rating": 4.5,
  "description": "Optional description",
  "createTime": "2026-01-01T00:00:00Z",
  "updateTime": "2026-02-01T00:00:00Z"
}
```

- `id` accepts `int`, numeric `String`, arbitrary `String` (hashed), or `null` (defaults to `1`).
- `cover` is accepted as an alias for `coverPath`.

---

## Foliate-js Reader Commands (`anx-command`)

Sent to the `foliate-js` frame as `{ type: 'anx-command', command: string, args?: any[] }`:

- Navigation: `nextPage`, `prevPage`, `goToCfi`, `goToPercent` / `goToPercentage`
- Styling: `changeStyle`
- Search: `search`, `clearSearch`
- TTS: `ttsHere`, `ttsFromCfi`, `ttsNext`, `ttsPrev`, `ttsStop`
- Annotations & content: `renderAnnotations`, `getChapterContent`
