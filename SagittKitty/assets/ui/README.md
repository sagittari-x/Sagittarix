# Interface images

The app has two built-in image sets, switched in Slut Settings →
Appearance → Artwork:

- `places/` — empty interiors with props (boudoir, casino, academy
  library…), the default,
- `objects/` — objects up close (neon heart, roulette wheel, trophy cup…).

No image shows a person, only objects and places. They are the same images as
in sagitt.puppy (`SagittPuppy/assets/ui`): `card_denial` is puppy's
`card_chastity`, and Kitty's trophies take the Puppy trophies closest in theme
(denial ← chastity, dares ← public, explore ← anal,
pleasure ← oral, edge ← extreme, power ← pegging, sensual ← cuckold,
tease ← prostate).

A file placed directly in `assets/ui/` (e.g. `assets/ui/hero.png`) takes
precedence over both sets — this is how you replace a single image.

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
| `card_academy.*` | “Kitten Academy” card | 16:10 |
| `card_denial.*` | “Denial log” card | 16:10 |
| `card_progress.*` | “Progress & counters” card | 16:10 |
| `sidebar_mascot.*` | image in the side menu (wide screen) | 1.6:1 (e.g. 640×400) |

Images are cropped to the aspect ratio of their slot (`BoxFit.cover`), so keep
the important part near the center. After adding a file, restart the app (hot
reload does not refresh the asset list).
