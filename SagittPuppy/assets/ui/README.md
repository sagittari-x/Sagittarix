# Interface images

The app has three built-in image sets, switched in Slut Settings →
Appearance → Artwork:

- `places/` — locations (boudoir, casino, academy library…), the default,
- `objects/` — objects (neon heart, roulette wheel, trophy cup…),
- `sluts/` — a slim, clearly adult sissy covered head to toe in black, shiny
  latex (no skin or face), with pink lingerie, plugs and a cage worn over the
  latex (`tool/generate_ui_art.py`). It also has its own trophies with toys in
  `sluts/trophies/`; missing categories take the image from `trophies/`.

A file placed directly in `assets/ui/` (e.g. `assets/ui/hero.png`) takes
precedence over all sets — this is how you replace a single image.

Put images here (e.g. from ComfyUI) and the app will show them automatically
instead of the striped placeholders. The file name decides where the image goes.
Supported extensions: `.webp`, `.png`, `.jpg`, `.jpeg` (lowercase).
If there are several versions, the order is: webp → png → jpg → jpeg.

| File | Place | Aspect ratio |
|---|---|---|
| `hero.*` | large card on the home screen | 16:9 (e.g. 1600×900) |
| `card_tasks.*` | “Task roulette” card | 16:10 (e.g. 960×600) |
| `card_phrases.*` | “Dirty Talk” card | 16:10 |
| `card_trophies.*` | “Slut Trophies” card | 16:10 |
| `card_academy.*` | “Sissy Academy” card | 16:10 |
| `card_chastity.*` | “Chastity log” card | 16:10 |
| `card_progress.*` | “Progress & counters” card | 16:10 |
| `sidebar_mascot.*` | image in the side menu (wide screen) | 1.6:1 (e.g. 640×400) |

Images are cropped to the aspect ratio of their slot (`BoxFit.cover`), so keep
the important part near the center. After adding a file, restart the app (hot
reload does not refresh the asset list).
