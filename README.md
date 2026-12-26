# Treewise

A file manager for macOS, and later iPadOS and iOS, that works like Windows Explorer and looks like a native Mac app: a real folder tree, macOS's window tabs, two windows side by side, drag to move or copy with a visible indication of which, and cut/paste for files.

<picture>
  <source srcset="https://treewise.m-domain.me/videos/explorer-dark-animated.webp" media="(prefers-color-scheme: dark)">
  <img src="https://treewise.m-domain.me/videos/explorer-light-animated.webp" alt="Treewise at work: opening folders as the tree follows, cutting an invoice and pasting it into another folder from the command bar, then Split View and dragging the invoice to another disk, which copies it." width="800">
</picture>

Download it from <https://treewise.m-domain.me/>, or with Homebrew: `brew install --cask mag243/tap/treewise`. It needs macOS 15 or later. The iPadOS and iOS versions are in development. Coming from Windows? [Explorer's ways in Treewise](https://treewise.m-domain.me/windows.html).

## Keyboard shortcuts

The specification of the app's keys (ADR 0022).

| Keys | Action |
| --- | --- |
| ⌘N | New window |
| ⌘T | New tab on the current folder: one of macOS's window tabs, which tear off and merge as in Finder |
| ⌘W | Close the tab; the window with its last tab |
| ⌃⇥ / ⌃⇧⇥ | Next / previous tab |
| ⌃⌘\ | Split View: two folders side by side in this window, each half with its own view and sort order; again for one |
| ⌥⌘N | Window beside: a second window on the current folder, the two on the halves of the screen |
| ⌘1 / ⌘2 | Icons / list |
| ⇧⌘P | Show or hide the details pane: a preview and the selection's kind, size, date and folder |
| ⌘[ / ⌘] | Back / forward, in the Go menu |
| ⌘↑ | Enclosing folder, in the Go menu; above a volume is This Mac, which lists the volumes |
| ⌘R | Refresh: read the folder again |
| ⌘↓ | Open the selection; ⌥⌘↓ opens a folder on the other side: the other half of a split window, or the other window |
| Double-click | Open, on the side the setting chooses; ⌥ the other side, ⌘ a new tab |
| Return | Rename; a click on the name of the selected item also renames it, after a short wait, as in Finder |
| Space | Quick Look |
| ⌘F | Search in the current folder, or with Subfolders below it too; filter by kind, date and size |
| ⌘L | Type in the address bar, which shows the path of the folder you are in: change the path, or type another: a full one, one from your home folder as `~/Documents`, or a relative one from the current folder as `../2025`. Matching folders appear below it while you type, by a piece of their name too. Tab fills in the marked folder, Return opens it, ⌘Return opens it in a new tab, Escape stops |
| ⇧⌘G | Go to Folder: a large search field floats over the window, like Spotlight, but only for folders. It opens with your recent folders; type a piece of a name, as `invoices 26`, and folders anywhere on your Mac, in the cloud and on other drives appear below it. ↑ and ↓ choose, Return opens the folder, ⌘Return opens it in a new tab, Escape closes |
| ⌘⇧N | New folder |
| ⌘⌫ | Move to Trash |
| ⌘E | Eject the selected volumes; volumes also have an eject button in the sidebar and Eject in their context menu |
| ⌃⌘T | Open in Terminal: a shell in the folder, in the terminal chosen in Settings |
| ⌥⌃⌘T | Run the default of your own commands, set up in Settings > Commands, in the terminal in the folder |
| ⌘X, ⌘C, ⌘V | Cut, copy, paste |
| ⌥⌘V | Move the copied items here |
| ⌘A | Select all |
| ⌘Z / ⌘⇧Z | Undo / redo |
| ⌃⌘S | Show or hide the sidebar |
| ⌘, | Settings |

## Name suggestions

*Suggest Names ▸ For Selection…* in a file's or folder's context menu proposes names for its files from a pattern, such as `{date:.} {folder} - {text}`, which Treewise recognizes in the names already there or you type yourself. You approve each name before anything is renamed. While renaming a file, ⌥Esc offers the proposals for that one file.

- **Patterns** hold dates in several forms, also with month names in English, Dutch and German, the folder's name, a running number, optional parts and choices between parts. `{date}` is always the date of the file, and `{date:.}` writes it as `2026.12.26`.
- **Months, quarters, half years and weeks** follow the date: `{year}.{month:-1}` is the month before it, so a payroll return that arrives in January gets December of last year.
- **Folder templates** can hold patterns too: folders made from a template follow its patterns, in every year.
- **Saved patterns** in Settings > Names: pick one for a folder from the menu beside the pattern. A folder keeps the version it uses and is offered a newer one when you change it.
- **Add-ons** give the values a pattern needs. The free add-on reads the file's date and its current name, and recognizes the patterns of a folder's names. Paid add-ons will follow, with a one-time licence checked on your Mac.

### Privacy

- Add-ons run in a separate service that has no access to the internet and sees only the files it handles, one at a time; it never gets a path, only names and what it needs from the file.
- Treewise sends nothing about you or your files.

## Toolbar

The toolbar has Back, Forward, Enclosing Folder, Refresh and search. Under the tab bar are the address bar and Explorer's command bar: *New* (New Folder), Cut, Copy, Paste, Rename, Share and Move to Trash, each enabled when its menu item is, *Sort* (column and direction), *View* (icons or list, row size, hidden files, file extensions), *Split View* and *Details*, the details pane at the right of the window. *Help > Treewise Website* opens the download page.

## Building from source

- macOS with Xcode 27.3 (the exact version is pinned in [`tools/versions.env`](tools/versions.env))
- [Homebrew](https://brew.sh)

```sh
tools/setup.sh          # checks Xcode; installs SwiftLint, shellcheck, xcbeautify, bash,
                        # the iOS test simulator, and the git hooks
tools/build.sh          # check + package tests + build both apps + macOS app tests
tools/build.sh run      # build and start the macOS app
tools/build.sh --help   # every command
```

`tools/setup.sh --no-simulator` skips the iOS Simulator runtime (several GB) when you only work on macOS.

`tools/build.sh verify` runs the checks and tests and builds both apps. `tools/build.sh ci` also runs the UI tests, which take over the screen.

## Layout

| Path | Contents |
|---|---|
| `Apps/TreewiseMac`, `Apps/TreewiseiOS` | The app shells |
| `Packages/TreewiseKit` | The shared modules: `TreewiseCore`, `TreewiseFileSystem`, `TreewiseUI`, `TreewiseTestSupport`, the add-on interface `TreewiseModuleInterface` and its XPC connection `TreewiseModuleXPC`, and the free add-on `TreewiseFileNamePatternsModule` |
| `Apps/TreewiseModuleHost`, `Packages/TreewiseModuleCatalog` | The service that runs the add-ons, and the list of add-ons it holds |
| `UITests/` | XCUITest smoke tests for the macOS app |
| `tools/` | Setup, build, and check scripts, pinned versions, git hooks |

Comments refer to `ADR NNNN` and `PLAN.md`: the project's internal decision log and plan, which are not part of this repository.

## License

The source is under the [Mozilla Public License 2.0](LICENSE). The name Treewise and its icon are not covered by that license: a fork needs its own name and icon.
