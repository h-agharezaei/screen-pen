# ScreenPen

Draw on top of anything on the Mac screen, like Epic Pen. Native Swift, no dependencies, macOS 13+.

## Build and run

    ./scripts/build-app.sh
    open dist/ScreenPen.app

Needs only the Xcode Command Line Tools. Run the drawing checks with `swift run ScreenPenChecks`.

## Shortcuts

Work everywhere (⌃⌥ + key):

| Key | Action |
|---|---|
| D | Start or stop drawing |
| Z | Undo |
| C | Clear all |
| H | Show or hide the drawing |
| W | Board: none, white, black |
| M | Highlight the mouse; it turns orange on a click |
| L | Spotlight: dim everything except around the mouse |
| S | Screenshot to the Desktop and clipboard |
| B | Show or hide the toolbar |

While drawing:

| Key | Action |
|---|---|
| P H F | Pen, highlighter, fading pen |
| L A R O | Line, arrow, rectangle, ellipse |
| T E | Text, eraser |
| 1–4 | Size |
| Shift + drag | 45° lines, squares, circles |
| ⌘Z, ⇧⌘Z | Undo, redo |
| Delete | Clear all |
| Esc | Stop drawing; the drawing stays and clicks reach the apps below |

## Permissions

Drawing needs none. Screenshots need Screen Recording (System Settings > Privacy & Security).
The app is signed ad hoc, so macOS may ask for it again after a rebuild.

## Layout

- `Sources/ScreenPenCore`: items, rendering and undo history, without any UI
- `Sources/ScreenPen`: overlay windows, mouse effects, toolbar, shortcuts, menu
- `Sources/ScreenPenChecks`: checks for the core
