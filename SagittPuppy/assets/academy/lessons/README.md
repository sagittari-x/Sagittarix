# Images for Academy lessons

This folder is only for images built into the app as Flutter assets. Standard
courses are meant to be imported as complete `.gbacademy` packages; their images
should be inside the package, not added to the app's assets.

## Naming

For built-in images use the format:

```text
<course>__<lesson>__<number>.<extension>
```

Example:

```text
insertion-mechanics__anal-basics__01.webp
insertion-mechanics__anal-basics__02.webp
```

- `course` and `lesson` are short, unambiguous identifiers (slugs), not the
  displayed titles. Use lowercase ASCII letters; separate words with hyphens.
- Use a double underscore (`__`) only to separate the course, the lesson and
  the image number.
- Number the images of a lesson from `01`, without skipping numbers. `01` is the
  cover, the following numbers are additional illustrations.
- Prefer WebP (`.webp`). `.png`, `.jpg` and `.jpeg` are also allowed.
  Write the extension in lowercase.
- Identifiers should stay the same when a lesson's title changes. Do not use
  spaces, non-ASCII characters, dates or random names.

## Images in imported courses

A course package should contain a `media/` folder. The course manifest should
give the path of each image right next to the stable lesson identifier, e.g.
`media/anal-basics__01.webp`. The file name is a hint for the people who make
the package, but it is the manifest that assigns an image to a lesson. This way
neither a changed lesson title nor a changed file order breaks the links.

## Important: the current state of the app

The current Academy supports custom courses and modules, but it does not yet have
a separate lesson model, a course package format or a mechanism for assigning and
showing their images.
Adding a file to this folder does not by itself show it in the app. When the
lesson view is built, stable course and lesson identifiers have to be added and
connected with the naming convention above. The folder is already declared as a
Flutter asset, so image files added here will be bundled with the app.
This is a different use than the media of courses imported after installation.

## Structure used on the reference site

The Academy site shows a choice of track, course tabs, a numbered list of
modules and a final exams section. Our app so far has only a catalog of courses
and modules; tracks, lessons, exams and the image view still have to be
designed.
