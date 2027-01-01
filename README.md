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
| W | Board on the monitor under the mouse: none, white, black |
| M | Highlight the mouse; it turns orange on a click |
| L | Spotlight: dim the monitor under the mouse, except around it |
| G | Magnifier: a lens around the mouse that enlarges the screen live |
| S | Screenshot to the Desktop and clipboard |
| A | The same for an area: drag a rectangle, or press Esc to cancel |
| B | Show or hide the toolbar |

While drawing:

| Key | Action |
|---|---|
| V | Select: click an item, drag to move it, Delete to remove it |
| P H F | Pen, highlighter, fading pen |
| L A R O | Line, arrow, rectangle, ellipse |
| T E | Text, eraser |
| N | Numbered circles: each click places the next number; clearing starts again from 1 |
| 1–4 | Size |
| Shift + drag | 45° lines, squares, circles |
| ⌘Z, ⇧⌘Z | Undo, redo |
| Delete | Clear all; with the select tool, only the selected item |
| Esc | Stop drawing; the drawing stays and clicks reach the apps below |

## Toolbar

The arrow at the top collapses the toolbar to the current tool and expands it again. The gear opens the
sliders: the opacity of the toolbar (30–100%), the size of the spotlight and the zoom of the magnifier. All of this is remembered.

## Open at login

Menu bar icon > Open at login. Turn it on from the copy in Applications, because macOS opens the copy that
turned it on.

## Permissions

Drawing needs none. Screenshots and the magnifier need Screen Recording (System Settings > Privacy & Security).
Without a certificate the app is signed ad hoc, and macOS asks for it again after a rebuild. To avoid that,
create a certificate once: Keychain Access > Certificate Assistant > Create a Certificate, name `ScreenPen Dev`,
type Code Signing. `build-app.sh` then uses it (set `SIGN_IDENTITY` for another name).

## Layout

- `Sources/ScreenPenCore`: items, rendering and undo history, without any UI
- `Sources/ScreenPen`: overlay windows, mouse effects, magnifier, toolbar, shortcuts, menu
- `Sources/ScreenPenChecks`: checks for the core
- `scripts/make-icon.swift`: draws `Resources/AppIcon.icns`
