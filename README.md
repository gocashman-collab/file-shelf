<img src="docs/icon.png" width="96" alt="File Shelf icon: papers in an amber desk tray">

# File Shelf

A small shelf for your Mac that appears when you jiggle the mouse. Set files down on it, go to where you need them, and drag them back out in the same order.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/shelf-dark.png">
  <img src="docs/shelf-light.png" width="280" alt="The shelf holding a photo, a PDF, a text file, a link and a note">
</picture>

**Contents:** [Why](#why) · [Install](#install) · [Use it](#use-it) · [Buttons and shortcuts](#buttons-and-shortcuts) · [Good to know](#good-to-know) · [Privacy and security](#privacy-and-security) · [Troubleshooting](#troubleshooting) · [Change how it works](#change-how-it-works) · [Update or uninstall](#update-or-uninstall)

## Why

Dragging files between folders, windows or full-screen apps means holding the mouse button down while you hunt for the destination. With a shelf you can let go halfway, gather files from several places, and move them together.

- Opens beside your pointer, in the middle of a drag, with a quick left-right jiggle
- Holds files, folders, images, links and text
- Keeps everything in the order you added it
- Fades away by itself and remembers what is on it
- Follows light and dark mode
- Runs in the menu bar, with no Dock icon, account or special permissions

## Install

There is no ready-made download, so you build it on your own Mac. It has no outside dependencies.

1. Install Apple's Command Line Tools, if you don't have them:

   ```bash
   xcode-select --install
   ```

2. Download and build File Shelf:

   ```bash
   git clone https://github.com/gocashman-collab/file-shelf.git
   cd file-shelf
   ./build-app.sh
   ```

3. Move `File Shelf.app` from the `dist` folder to Applications, and open it.

A tray icon appears in the menu bar. To start File Shelf whenever you log in, click the icon and choose **Open at Login**.

**Requirements:** built for macOS 13 or later, on Apple Silicon and Intel. So far it has only been tested on Apple Silicon with macOS 27.3. If you try it on something else, please open an issue and say how it went.

## Use it

1. Start dragging something, then jiggle the mouse left and right a few times. The shelf opens next to the pointer.
2. Drop it on the shelf. Add more from other places if you like.
3. Go to where you want it all, and drag it off the shelf.

Everything on the shelf starts selected, so dragging any row takes everything. To take one item, click it first, then drag it. Command-click to pick several.

**Other ways to open or fill it**

- Jiggle without dragging anything
- Choose **Show Shelf** from the menu bar icon
- Drop items straight onto the menu bar icon
- Copy something, then choose **Paste onto Shelf** from the menu bar icon

**When it closes:** the shelf fades out about 3 seconds after the pointer leaves it. It waits while you are holding the mouse button, previewing or choosing how to share. Items stay on it until you take them off, and a jiggle brings it back.

## Buttons and shortcuts

Hover over a button to see what it does. Share, copy and zip work on the selected items.

| Button | What it does |
|---|---|
| Red dot | Closes the shelf and keeps the items on it |
| Share | Opens the macOS share menu: AirDrop, Mail, Messages and more |
| Copy | Copies the items, ready to paste elsewhere |
| Zip | Makes one zip file and adds it to the shelf |
| Pin | Keeps the shelf open until you close it |

Click the shelf once before using these keys:

| Key | What it does |
|---|---|
| Space | Preview with Quick Look |
| Delete | Take the selected items off the shelf. The files themselves are not deleted |
| Command-A | Select everything |
| Command-C / Command-V | Copy from, or paste onto, the shelf |
| Command-Z | Put back the last items removed |
| Escape | Close the shelf |

The menu bar icon also has **Put Back Last Removed**, **Clear Shelf**, **Open at Login** and **Quit File Shelf**.

## Good to know

- **Dragging can move files.** The shelf points to your files and doesn't copy them. As in Finder, dragging to a folder on the same drive moves the file. Hold Option to copy instead.
- **Quitting empties the shelf.** So does restarting your Mac. Your own files are not touched, but zips and web images that exist only on the shelf are deleted. Drag those out first.
- **Moved files are found again** if they stay on the same drive. Files that are deleted or put in the Trash drop off the list.
- **There is one shelf.** Cloud uploads, watched folders and several shelves are left out on purpose, to keep it simple.

## Privacy and security

- **No network code.** File Shelf doesn't collect or send anything. Items leave your Mac only if you share them.
- **No special permissions.** It watches mouse movement to notice a jiggle. It sees key presses only when you are using the shelf itself.
- **Clipboard:** it reads what you copied only when you choose to paste onto the shelf. Opening the menu checks what kind of content is there, not the content.
- **Temporary copies:** zips, web images, and links or text you preview or zip are kept in a cache folder only your account can open. It is emptied when the app quits and each time it starts.
- **Not notarized.** Apple has not checked this app. The code is in one file, [main.swift](main.swift), so you can read it before you build it.

## Troubleshooting

**The shelf doesn't open when I jiggle.** Use quick, wide strokes: at least four changes of direction in under a second. While dragging, it only opens for something it can hold.

**It opens when I don't want it to.** Make the jiggle harder to trigger. See [below](#change-how-it-works).

**Open at Login doesn't stay on.** Remove File Shelf from the list in System Settings > General > Login Items & Extensions, then turn it on again from the menu bar icon.

**I can't see the menu bar icon.** On a MacBook with a notch, a full menu bar can hide icons. Quit another menu bar app to make room. The jiggle works either way.

**macOS won't open an app someone sent me.** The app is not notarized, so macOS blocks copies that were downloaded. Build it yourself instead.

## Change how it works

Edit `main.swift`, then run `./build-app.sh` again.

| To change | Look for |
|---|---|
| How wide each jiggle stroke must be | `>= 40` in `Jiggle` |
| How many changes of direction it takes | `turns.count >= 4` in `Jiggle` |
| How long the shelf waits before fading | `> 3` in `hideIfUnused` |
| Colors | `extension NSColor` |

The icon is drawn by `make-icon.swift`. Run `swift make-icon.swift` to make it again after a change.

`build-app.sh` runs a short self-test that checks the jiggle, the item order and safe file names. It stops if anything fails.

## Update or uninstall

**Update:** run `git pull` and `./build-app.sh`, quit File Shelf, and replace the copy in Applications.

**Uninstall:** turn off **Open at Login**, quit File Shelf from its menu bar icon, and move it to the Trash.

## Contributing

Bug reports and small fixes are welcome. Please include your macOS version, whether your Mac is Apple Silicon or Intel, and what you were dragging.

## License

[MIT](LICENSE)
