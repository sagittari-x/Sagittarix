# SagittBrowser

A booru browser for adults, part of the Sagittarix ecosystem. It searches
rule34.xxx, Danbooru, Gelbooru, Safebooru and any custom Danbooru or
Gelbooru 0.2 site, with the full explicit content those sites serve.

## Features

- **Search:**
  - tags with autocomplete and history;
  - rating chips;
  - order: newest, top rated or random;
  - saved searches (presets of tags and ratings);
  - a pager that knows the total;
  - **Hide seen** leaves out posts you already opened;
  - **Pools** (Danbooru-type sites): search by name, read in pool order.
- **Viewer:**
  - swipe or arrow keys, with zoom;
  - in-app video playback with autoplay, start muted, loop and speed (Settings → Video);
  - a slideshow every 3–30 s (S) that follows into the next result pages; an autoplaying video is watched to the end;
  - **More like this** (M): searches by the artist, characters, series, main tags and the pools holding the post;
  - tags you can tap to search, follow or hide;
  - keys: ←/→, F favorite, T tags, M more like this, Space play/pause, S slideshow, Esc close.
- **Favorites:**
  - folders with a chosen cover;
  - "Save as files…" into any folder;
  - **Keep offline on this device**: the folder's originals, videos and previews are downloaded and open without a connection.
- **Selecting:** Select (or Ctrl+click) in any grid, then save or move to a folder, move out of a folder, unfavorite or save as files in one go.
- **Recently viewed:** the last 300 posts opened on this device (Favorites → history icon); seen thumbnails carry an eye badge.
- **Duplicates:** the same file saved from several sites is recognised by MD5; saving it again asks first, and Favorites → Duplicates keeps one copy per file.
- **Following:**
  - followed tags with new-post counts;
  - folders that merge several tags into one feed;
  - **New posts** notifications (Settings → New posts): a notification appears only when a followed tag gets new posts, at most once every 15 min to 12 h. Nothing stays in the notification bar. On Android the check is a system background task and runs with the app closed; on Windows it runs while the app is open and not in front.
- **Blacklist:**
  - hides tags everywhere;
  - on Gelbooru-type sites it is sent with the query (`-tag`), so pages come back full.
- **Ecosystem:**
  - favorites folders can be shared with sagitt.puppy and sagitt.kitty as Library sources;
  - the library syncs between devices through sagitt.puppy;
  - API keys travel encrypted.
- **Library backup:** export and import of favorites, followed tags, folders, the blacklist and presets. API keys never go into the backup.

## Content rule

There is one hard line: no sexualised minors, drawn or not. A fixed tag list
(`lib/data/content_block.dart`) cannot be switched off. It applies to:

- results;
- favorites;
- followed tags;
- shared folders;
- synced data;
- suggestions and searches.

Everything else is up to the sites and your own filters.

## Sources and keys

| Source | Key |
|---|---|
| rule34.xxx | Required: My Account → Options → API Access Credentials |
| Danbooru | Optional; without an account a search takes 2 tags |
| Gelbooru | Recommended: My Account → Options → API Access Credentials |
| Safebooru | Not needed |

Keys are kept in the system's protected storage (not on the web).

## Development

```powershell
flutter analyze
```

```powershell
flutter test
```

The app depends on `../sagittarix_core` (path dependency). Its data lives in
the shared Sagittarix database (component `browser`); data from older versions
moves there from SharedPreferences on first start.
