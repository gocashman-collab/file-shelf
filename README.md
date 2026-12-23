# File Shelf

A small shelf for your Mac that appears when you jiggle the mouse. Drop files on it, go where you need them, and drag them out in the same order.

## Use it

- **Open it:** jiggle the mouse left and right, with or without files in hand. You can also drop files on the tray icon in the menu bar.
- **Take everything:** drag any row. Everything starts selected.
- **Take one item:** click it, then drag it.
- **Preview:** click an item and press the space bar.
- **Other actions:** share, copy, zip and keep open are buttons on the shelf. Paste, put back, clear and Open at Login are in the menu bar icon.

The shelf holds files, images, links and text. It fades away 3 seconds after the pointer leaves, and keeps what is on it.

## Build it

You need Apple's Command Line Tools (`xcode-select --install`).

```
./build-app.sh
```

Then move `dist/File Shelf.app` to Applications.

## Good to know

- Dragging a file to a folder on the same drive moves it, as in Finder. Hold Option to copy.
- Quitting empties the shelf. Your own files are not touched, but zips and web images that are still on the shelf are deleted, so drag those out first.
- Tested only on Apple Silicon with macOS 27.3. It is built for macOS 13 and later and for Intel, but neither has been tried.

## Privacy

File Shelf has no network code and asks for no special permissions. It watches mouse movement to notice a jiggle. It does not watch the keyboard outside its own window. Zips, web images and previewed text or links are kept in a private cache folder that is emptied on quit and at startup.

## License

[MIT](LICENSE)
