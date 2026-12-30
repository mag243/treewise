# Changelog

What is new in each version of Treewise, as you notice it when you use the app.
Versions follow [Semantic Versioning](https://semver.org/); every change, down to
the smallest, is in the commits.

## [Unreleased]

### New
- **iPad and iPhone: Go to Folder.** Type a piece of a name above your favorites and locations, or press ⇧⌘G, and open any folder in your locations. Folders you opened last and favorites come first.
- **Home and Go to Folder at the bottom of every folder** on the iPhone, and on an iPad with its sidebar hidden. From iOS 26 on, the iPhone has Search there too. After Cut or Copy, Paste joins them, so you can go to another folder and paste there.
- **iPad and iPhone: search in subfolders, with filters** for kind, date and size. Each result says which folder it is in. Show in Enclosing Folder in its menu takes you there, and Back returns to your results.
- **iPad and iPhone: search a cloud drive while you type.** Treewise keeps a list of the names in your cloud drives on your device, for Search in subfolders and Go to Folder. The first time it takes a while to read a large drive; results show as they are found. Settings ▸ General shows how many folders it has read.
- **iPad and iPhone: marks on folders** that follow a template or have a name pattern, as on the Mac. Turn them off in Settings ▸ General.
- **iPad and iPhone: Info** in the menu of files and folders says what kind they are, how large, from when and where. For a folder it also shows its name pattern and the template it follows.
- **iPad and iPhone: folders for a new year.** Open an empty 2027 beside 2026, and a bar offers to create the same folders. It also tells you which folders a year lacks, and when two names look alike. ✕ closes it, for this folder or for all beside it.
- **iPad and iPhone: offer a template for new folders** in a folder, with a switch when you create folders from the template.
- **iPad and iPhone: name patterns in a template.** Settings ▸ Templates shows each folder's name pattern. Tap a folder to change its name or its pattern.
- **iPad and iPhone: one pattern for more folders.** Change a folder's pattern in Suggest Names, and Treewise asks whether to save it in the template too, or in the same folder of other years.
- **iPad and iPhone: Follow Template** in the Folder Structure menu lets a folder you already have follow a template, together with the folders beside it that fit. When the template's name patterns change, these folders change along. No files are renamed. Stop Following takes the place of Made from ▸ Forget.

### Fixed
- **iPad and iPhone:** the fixes of 1.7.1, among them the one for very long numbers.
- **A folder with a locked or protected file in it, moved to another drive,** could be left half empty. Treewise now tells you which file can’t be moved before it changes anything.
- **Undo after copying a locked file** works, and brings back the file it replaced.
- **A copied folder can’t be pasted into itself.** Treewise tells you so.
- **Undo goes on when one item can’t go back.** The others still do, and Treewise tells you why that one didn’t.
- **Undo after moving a favorite folder** brings the favorite back too.
- **Stop when a name is taken** keeps what you cut on the clipboard, and leaves no Undo that does nothing.
- **Pasting twice while a long move is still running** no longer asks to replace a file with itself.
- **New Folders from Template that stops partway** can be undone.
- **iPad and iPhone: Treewise says why** a template doesn’t take a new name or folder, can’t be saved, or can’t make its folders. In Edit Folder, what you typed stays.
- **iPad and iPhone: Suggest Names says so when renaming stops halfway,** as on the Mac.
- **iPad and iPhone: a year’s folder that is itself a location** can be filled from a template, and Rename in All Years works in it.
- **iPad and iPhone: two questions about a name that is taken** no longer answer each other.
- **iPad: closing a window that asks about a name that is taken** stops that copy or move, instead of leaving it waiting.
- **iPhone: the progress of a copy** also shows on the first screen.
- **iPad and iPhone: a copy or move goes on for a while** when you leave Treewise, as long as iOS allows, and continues when you come back.
- **iPad and iPhone: the number of selected items** no longer counts those a search hides.
- **iPad and iPhone: reading a folder in Dropbox leaves no copies** of the apps and other packages in it, such as `Name (2).app`.
- **Suggest Names doesn’t save a pattern it can’t read,** as `{date` without its closing brace.
- **iPad and iPhone:** a pattern typed in Suggest Names counts right away, also without Return.
- **Changing a folder of a template that was just deleted on another device** could make Treewise quit.
- **New names show in the sidebar right away** after Suggest Names and Rename in All Years.

## [1.7.1] - 2026-12-29 (Mac only)

A repair release: Undo no longer makes Treewise quit, and Treewise copes better when something unexpected happens.

### Improved
- **Undo at the bottom of the window, and Undo Rename after Suggest Names,** only take back what they stand next to. Once you do something else, also in another window, they disappear.

### Fixed
- **Undo could make Treewise quit** after Follow Template, Stop Following or saving a pattern to a template, and after closing the window in which you moved or renamed something.
- **Very long numbers,** of 19 digits or more, in a name pattern or in file names could make Treewise quit or stop its name suggestions.
- **Robustness fixes** for moving, copying, replacing and renaming files, changing archives, name patterns in Settings and Smart Filing.

## [1.7.0] - 2026-12-28

Any folder a few letters away, search that finds files in subfolders too, one name pattern for a folder in every year, and a calmer, more consistent look.

### New
- **Go to Folder:** press ⇧⌘G and type a piece of a name, as “invoices 26”. Your recent folders come first, then the others on your Mac, in the cloud and on other drives. Return opens the folder, ⌘Return opens it in a new tab.
- **The address bar finds the same folders:** click beside the path, or press ⌘L, and type a piece of a name or a path. Paths may start from the folder you are in, as `../2025`, and Tab fills in the folder that is marked. Go to Folder takes paths too.
- **Months, quarters, half years and weeks in file names:** `{month}` is the month of the date in the name, else of the file. `{month:-1}` is the month before it, so a payroll return that arrives in January gets December, with last year. Suggest Names recognizes from your file names which one fits, and tells you when a month is there already.
- **Shorter patterns:** `{date:.}` writes `2026.12.26`, and `:c` and `:f` are short for `:content` and `:file`, as in `{date:c:.}`.
- **Move to and Copy to show what goes along and where to,** side by side. Check more or less before you go on, find the folder by typing, and press Return. You stay in your folder, with Go to and Undo at the bottom of the window.
- **Choose a folder in Treewise itself** when you extract an archive, set where new windows open, or set up Smart Filing.
- **Search in subfolders:** click in the search field and turn on Subfolders. Every result shows the folder it is in. Right-click one and choose Show in Enclosing Folder to go there; Back returns to your results.
- **Search by kind, date and size,** in one folder or with its subfolders, with or without text.
- **Search words in any order:** “invoice 2025” also finds “2025-03 Invoice Acme”, and “*.pdf” finds every PDF.
- **One name pattern for every year:** folders made from a template follow its name patterns. Change a pattern in the template, and it counts for every year at once. A folder that needs its own keeps its own.
- **See and edit name patterns in a template,** in Settings ▸ Templates.
- **Save a pattern to the template from Suggest Names,** or go back to the template’s. For folders without a template, Treewise offers the same folder in your other years.
- **Let existing folders follow a template:** right-click a folder and choose Folder Structure ▸ Follow Template, for one folder or for all that fit.
- **A mark on folders that follow a template,** as on those with a name pattern. Point at it to read which template. Turn it off in Settings ▸ General.
- **Insert Field** beside every pattern shows what a pattern can hold.

### Improved
- **The same look everywhere:** buttons stand where you expect them, explanations are easier to tell apart, and a problem is always orange.
- **Suggest Names puts the pattern first:** over the whole width, and you edit it where it stands. A long pattern goes on a second line.
- **`{date}` is always the date of the file,** also with Advanced File Name Patterns. For the date in the document, write `{date:content}` or `{date:c}`.
- **Clearer and shorter texts,** and longer lists have one checkbox for all.

### Fixed
- The address bar shows only « for the folders that do not fit, without a stray text after it.
- Edit Folders… in Smart Filing opens with its folders in it, instead of empty at first.
- Settings ▸ Commands points at the right tab for choosing your terminal.
- A search that finds nothing no longer makes Treewise offer to fill a folder that is not empty.

### On the iPad and the iPhone
- **Folders follow the name patterns of their template,** as on the Mac.
- **Months, quarters, half years and weeks in file names,** as on the Mac.
- **Search words in any order,** and with “*”. Back returns to your search.

## [1.6.0] - 2026-12-23

Treewise creates the folders for your new year, and Suggest Names understands your file names better.

### New
- **Start a new year in one click:** make an empty folder `2027` beside `2026`, and Treewise offers to create the same folders in it. If a year lacks a folder that the year before has, Treewise offers to add it.
- **The same folders for every new client or project:** choose a template for a folder such as `Clients`, and Treewise offers it for each new folder you make there. Name patterns saved for the folders in the template come along.
- **See which folders have a name pattern:** a small mark on the icon, and the pattern in the details pane. Settings ▸ General turns the mark off.
- **Point at a marked icon** to read what its marks mean, git's too.
- **Series that count by a step,** as 10, 20, 30: `{seq:+10}`.
- **Contracts are recognized** as a kind of document, beside invoices, quotes, tax documents and letters.

### Improved
- **Better pattern recognition:** a misspelled name or an invoice number no longer leads Suggest Names astray.
- **A recognized pattern is kept** for the folder once you use it.
- **The details pane scrolls** when it holds more than fits.

### Fixed
- **Suggest Names no longer offers two files the same number,** or a number the folder already has.

### On the iPad and the iPhone
- **Suggest Names** has the same improvements.

## [1.5.1] - 2026-12-18

This version is mostly for the iPad and the iPhone. On the Mac it fixes one thing.

### Fixed
- **A folder with a folder for each year can be saved as a template:** the years become one `{year}` folder with the folders of them all.

### On the iPad and the iPhone
- **Sample files** to try Treewise with, from the start screen or Settings ▸ General.
- **Move to… and Copy to… show the folders as a tree,** and say which folder the file is in already.
- **Sheets on the iPad are as high as what they hold.**
- **Settings ▸ General lists your cloud drives** beneath the sync switch.

## [1.5.0] - 2026-12-17 (Mac only)

Treewise can take Finder's place for Show in Finder, and suggests names by example of the files you select.

### New
- **Show in Finder can open Treewise:** turn on Show files in Treewise instead of Finder in Settings ▸ Other Apps. Show in Finder in other apps then opens Treewise with the file selected; the menu item keeps its name.
- **Open folders from other apps:** drop a folder on Treewise's Dock icon and it opens in a new tab or a new window, as you choose.
- **Suggest names by example:** select at least three files with the names you want and choose Suggest Names ▸ By Example of Selection…. Treewise proposes names for the whole folder with their pattern.

### Improved
- **Cancel leaves the folder as it was:** changes to a folder's pattern and add-ons in Suggest Names are kept when you rename, or with Save Folder Settings.
- **Better pattern recognition:** simpler patterns in folders with mixed names, and a sender only where nearly all names share it.
- **Advanced File Name Patterns reads more documents:** the sender of a scanned PDF, the sender and number of an invoice, and forms in two columns.
- **Settings has an Other Apps tab,** with the terminal and git status, and each tab is as high as what it holds.
- **No two commands with the same name:** a new command gets a free name, and Settings says when a name is taken.

### Fixed
- **No sender or number twice in a proposed name.**
- **A name pasted from two lines stays on one line.**

## [1.4.1] - 2026-12-06

The Recognition window keeps its buttons in sight.

### Fixed
- **The Recognition window with a language's words unfolded:** the buttons at its foot stay whole, no room opens between the languages when one is folded again, the list of your words grows with the window, and the list on the left runs down to the bottom, with the buttons under the words.

## [1.4.0] - 2026-12-06

Smarter patterns and templates, repairs in Suggest Names, and a list that stays quick in large folders.

### New
- **Smarter recognition of names:** File Name Patterns finds more patterns in names: years, quarters after a Q, halves after an H and months after a year that continue a series, dates anywhere in a name and with month names, fixed words in the middle, and names that follow one of several patterns, with each candidate to pick from. It learns where a yearly series ends from a complete year, also from the same folder a year before, which Settings > Add-ons can turn off.
- **Templates recognize years, months and quarters:** Save Folder Structure as Template writes a year as `{year}`, and folders for each month, quarter or half as one folder that repeats, so the template makes any year's folders. Also on the iPad.
- **Keywords above the keyboard on the iPad and the iPhone:** in a name pattern or a template's folder name, the bar above the keyboard has a { } Keyword button; tap it and then a keyword, with today's example on each. Swipe the bar for more.
- **Repairs in Suggest Names:** a name that fits the folder's pattern but for a slip is shown above the line put right, with a bandage that says what it repairs: stray spaces, or its kind of document written otherwise than the folder writes it, as `Nota`, `Invoice` or `factuur` where the folder writes `Factuur`. Approve Repairs approves them all at once, and one you skip is not offered again. The word for a kind comes from the language most of the folder's names are in, whatever your Mac's language; Keep “Nota” as the Spelling in the Skip menu writes your own word into the folder's pattern instead.
- **A first look at names from your PDFs on the Mac:** Advanced File Name Patterns, which is not for sale yet and can be tried for 14 days, reads a PDF's date, sender, kind of document and number, so `scan0042.pdf` becomes `2026.03.14 Acme - Invoice 2026-0113.pdf`, and proposes one spelling for each sender. The text stays on your Mac. The first time the add-on is on, on each Mac, it says so once, with Keep On and Turn Off.

### Improved
- **No text twice in a row in a proposed name:** when a pattern puts two fields side by side, such as `{sender} {text}`, and the old name already starts with the sender, the sender no longer stands twice. A repetition you put in the pattern yourself, such as `{sender} - {sender}`, stays.
- **Open fields explained as they are:** when a proposed name leaves `{text}` open, the panel beside the list no longer says it was not found in the document, but asks you to type it in the name.
- **Rows easier to tell apart in Suggest Names:** every other row has a band behind it, as in the Finder's list.
- **Suggest Names stays quick in a large folder:** scrolling and typing stay smooth in a folder of hundreds of files while the proposals come in.
- **A pattern that cannot tell its fields apart says so:** a pattern whose two text fields have only a space between them shows a hint, as Treewise can't tell where one ends.
- **Move to Trash at the end of the context menu:** in a file's context menu it now comes last, on its own, so it is not clicked by accident right under Rename.

### Fixed
- **Suggest Names with long names:** rows of names that run onto a next line no longer overlap, and the list no longer jumps or springs back while you scroll.
- **Suggest Names with the names that already fit opened:** the rows keep their margins and round corners, and their ends stay in sight.
- **Warnings beside the list in Suggest Names:** a long warning runs onto a next line instead of up against the window's edge.

## [1.3.0] - 2026-11-30 (Mac only)

Your own commands in the terminal, and keywords that complete as you type.

### New
- **Your own commands on the Mac:** in Settings > Commands, keep commands such as `claude` or `zip -r {folder}.zip {selection}`, and run one from Commands in the context menu or the File menu, or the default one with ⌥⌃⌘T. Each opens a new window of your terminal in the folder, with your own shell, and keeps it open afterwards. Keywords fill in the folder, the selected items, the repository and the date, each quoted, so a name with spaces or quotes stays one word. A command shows only where it applies: for the folders and files whose names match its patterns, such as `*.png, *.jpg`, and only when its program is installed on this Mac. The commands sync between your Macs with your other settings; one that was added or changed on another Mac asks once before it runs, and Settings > Commands marks it with an orange dot, to approve it or put back the version this Mac knew. The terminal shows each command before it runs. For now they run in Terminal and iTerm.
- **Keywords complete as you type on the Mac:** type `{` in a command, a name pattern or a template's folder name, and a list shows the keywords that field takes, with what each is and today's example. Type to narrow it and press Return to take one; `{date}` comes as it is, and the row below it lets you choose a format.

### Improved
- **Sync tells you when it can't read another device's file:** Settings > General names the device, so you know its changes don't arrive. A damaged change from another device no longer removes a saved pattern or command here.

## [1.2.0] - 2026-11-29

Split View and file history on the Mac.

### New
- **Split View on the Mac:** show two folders side by side in one window with View > Show Split View or ⌃⌘\, or the command bar's Split View button. Each half has its own view and sort order, the toolbar, the address bar and the command bar act on the half you clicked last, and a window that was split comes back split. Open, Copy and Move on Other Side go to the other half, or to the other window when the window is not split. Window Beside (⌥⌘N) still opens a second window.
- **File history on the Mac:** in a git repository, Show History… in the File menu or the context menu opens a window with the commits of a file or folder, newest first, and what each one changed, line by line. Changes you have not committed yet come first, a file's history goes on past a rename, and a large change shows its first part with Show All for the rest. Copy a commit's hash or message from its context menu, or the hash with ⌘C. The details pane shows the last three changes under Last Changes; click one to open the history on it.

### Improved
- **Git status in the sidebar on the Mac:** folders in the tree inside a git repository show their state on their icons, as in the list, so you can follow a change or a conflict down the tree.

## [1.1.0] - 2026-11-26

Git status on the Mac, move and copy in fewer steps, and swipe on the iPad and the iPhone.

### New
- **Git status on the Mac:** in a git repository each file and folder shows its state on its icon: a dot for modified, a ring for new, a diamond for a conflict, and an ignored item is dimmed. A folder shows what it holds, so you can follow the changes down the tree. The Git column says it in words and sorts the changes to the top, the status bar shows the branch and how many commits are to push and to pull, and the sidebar marks each repository. Treewise only reads your repositories and never changes them. It uses the git of Apple's Command Line Tools or Homebrew; without one, Settings > General offers Install…, and Show Git status there turns it off.
- **Move to and Copy to with the folders you use:** the context menu (and on the Mac also the Edit menu) offers Move to and Copy to with the last five folders you moved or copied something into, by any way, at the top, then your favorites, then Choose Folder… to pick any other. On the iPad they are now there at every width, as on the iPhone.
- **Swipe a row on the iPad and the iPhone:** swipe left for Move to Trash, which a full swipe does at once, and More… with Share, Rename and the rest; swipe right for Cut, which a full swipe does at once, and Copy.

### Improved
- **Clearer file icons on the iPad and the iPhone:** each file shows its type at a glance, as a page with a coloured label and its extension: red for PDF, green for spreadsheets, blue for documents. Settings > General > File Icons offers two other looks and the system's own icons.

### Fixed
- Swiping a favorite away on the iPad or the iPhone, after its location was removed and added again, no longer ends the app.
- A folder structure template deleted on the iPad stays deleted.
- Move to Trash in On My iPad no longer hangs on iPadOS 27.
- A zip with a password is no longer now and then called damaged when you open or extract it on the Mac; Treewise says it needs a password.
- On the Mac, the details pane shows Made from for a folder you fill from a template while it is selected, without selecting another first.
- On the Mac, a folder in the sidebar shows its disclosure triangle as soon as Treewise makes folders in it, also when it is closed in the tree, and a folder that gained folders while its parent was closed shows it when the parent opens again.

## [1.0.0] - 2026-11-21

Treewise on the iPad, the iPhone and the iPhone Duo.

### New
- **Treewise for iPad, iPhone and iPhone Duo** in the App Store: the same folders, drag and drop, cut and paste, name suggestions and folder structure templates as on the Mac, with your settings shared through your cloud drives. On the iPhone the folder shows as a list; on the iPhone Duo, opened, as a table beside the sidebar.

### Improved
- **Whole names suggested:** when the files in a folder have the same text after their date, as `2026-07-12 Texel` and `2026-07-13 Texel`, Suggest Names and Rename with Suggestions now propose that text too, as `2026-07-15 Texel`, instead of leaving a part for you to fill in.

## [0.9.4] - 2026-11-21

Your folder settings, patterns and templates on every Mac.

### New
- **Your settings on every Mac:** the patterns of your folders, your saved patterns and your folder structure templates now follow you to your other Macs, and later your iPad, through your cloud drives: iCloud Drive, Dropbox, Nextcloud and the others in the sidebar. Treewise keeps them in a hidden `.treewise.settings` folder there; nothing goes anywhere else. Change different things on two Macs at once and both changes stay. Settings > General has the switch, which is on.
- **Nothing lost when two Macs change the same thing:** the newest change wins, and the one it replaced is kept for 30 days on its Mac, where Settings > General lists it with Restore.

## [0.9.3] - 2026-11-20

One folder renamed in every year, and a shorter context menu.

### New
- **Rename in All Years…** on a folder inside a year's folder, such as `2025/Tax`, gives that folder its new name in every year at once. A sheet shows each year first, leaves out a year that already has a folder with the new name, corrects the template the years were made from, and one Undo takes all of it back.
- **A misspelled folder found for you:** with Folder Structure Templates, the bar in a year's folder notices a folder of the year before that is nearly named as one there, such as `Belastingsdienst` beside `Belastingdienst`, and asks which name to keep in every year, or to add it anyway.
- **A folder remembers its template:** a folder made from a folder structure template keeps which one, shown as *Made from* in the details pane, with a button to forget it. Rename in All Years and Add to Template then offer that template, also when you have more than one for your years, and a template exported and imported on another Mac is still known as the same one.

### Improved
- **A shorter context menu:** it shows only what can be done with what you clicked, and groups compressing, folder structures and Suggest Names in a submenu each, the usual command first.

### Fixed
- On a disk that cannot keep Treewise's mark on a folder, such as some USB sticks, a folder's settings in Suggest Names and templates now stay with it when Treewise renames or moves it.

## [0.9.2] - 2026-11-19

Change a name that already fits from where it is.

### Improved
- **Another name for a file that already fits** starts from the name it has, as renaming in Finder does: press Return in Suggest Names and change what you need.

## [0.9.1] - 2026-11-19

Suggest Names leaves names that already fit alone, and the name add-ons get names that say what they do.

### New
- **Date Created and Date Added columns.** Right-click the list's column headers to show them, and sort by either.

### Improved
- **Suggest Names on selected files** keeps a name that already fits the pattern; what the add-ons propose for it is still there with the arrows.
- **Suggest Names on a folder** proposes names for the files in it, not a new name for the folder.
- **The name add-ons are called File Name Patterns** and Advanced File Name Patterns, as they name files. Your patterns, settings and licence carry over.
- **Stop ends a copy that waits for a file kept only online** to download, leaving nothing behind.

### Fixed
- **⌘-click selects several items** in the list view again; it kept only the item clicked last.

## [0.9.0] - 2026-11-16

Set up the same folders again in one go: for a new client, a new project or a new year.

### New
- **Folder templates.** Save a folder's structure, its folders without their files, as a template, and make it anywhere with New Folders from Template. You see every folder before it is made, folders already there are kept and filled, and one Undo takes them all away again.
- **Copy and paste a folder structure** without saving a template: Copy Folder Structure on one folder, Paste Folder Structure… on another.
- **Folder names that fill themselves in.** A template's names can hold the year, a number that counts on, today's date or a text you type when you make it. A folder can repeat for each month, quarter or half, so one template makes `01 January` to `12 December`.
- **Settings › Templates** to rename, edit, duplicate, import and export your templates.
- **The Folder Structure Templates add-on**, free to try for 14 days, makes one template from a year's folder that works for every year. When a new year's folder is empty or lacks folders of the year before, it offers to make them.
- **About Treewise** says what Treewise is, with links to the website, the source code and the privacy statement. Help › Acknowledgements lists the licences of the parts it uses.

### Improved
- **Faster in large folders.** Suggest Names proposes names in a folder with a thousand files several times faster, and the icon view makes only the thumbnails you see and uses less memory for them.
- **Suggest Names says why** it has nothing to propose, in a bar above the list.
- **Tidier Settings.** Add-ons are grouped under Names and Folders, every list has a right-click menu, and name patterns can be duplicated.
- **The sidebar** shows no disclosure triangle on a folder without subfolders, shows a long name in full when you point at it, and starts at a comfortable width in a new window.
- **A narrow list** makes its names narrower first and then scrolls sideways, as Finder does, instead of cutting off columns.

### Fixed
- The sidebar shows a new, renamed or removed folder at once, whether Treewise or another app changed it.
- After a restart, or a jump to a folder far down a long tree, the sidebar shows that folder in its middle instead of at its edge.
- Window Beside on a small screen no longer leaves a window partly off the screen.
- The command bar's menus show their icons again on macOS 27.
- An item dropped on a sidebar folder that opened while you held it over it lands in that folder.
- Compressing two items with the same name from different folders keeps both.
- An Undo that cannot be done says so.
- Settings › Add-ons no longer shows an add-on twice after it is dragged.

## [0.8.5] - 2026-11-13

### Added
- The Advanced Folder Pattern add-on learns a series that starts again each year from a complete year: where it ends, a list of numbers it skips, and how wide they are written, as `{seq:24:1}` or `{seq:5,10,15,20}`. In a folder per year it can read the names in the same folder a year before, as `Administration/2025/Tax` beside `Administration/2026/Tax`, so a new year's folder gets last year's pattern at once. Settings > Add-ons has Also read names in the same folder a year before, on by default; only names are read.
- Halves after an H, as `H1` and `H2`, continue as a series of two.

### Changed
- Settings > Add-ons shows each add-on as a card with its licence as a coloured badge and a switch. Selecting a card opens it and folds the others; the list fills the tab and scrolls to the card selected. What an add-on recognizes shows with an example of each field, as `{seq:4}` 1–4, coloured by kind.
- Advanced Folder Pattern learns a list from one complete year whose numbers step evenly, as 2, 4, 6, 8, and such a list comes before the months.
- The sidebar can be made wider, up to 400 points, and starts at 260. Each window keeps its sidebar's width, also after a restart, and a new window starts at the width last chosen. When the window is made narrower, the sidebar gives way first. The sidebar's button stands at the right over the sidebar, away from the window's buttons.

### Fixed
- The Settings window is titled by the tab chosen, instead of Untitled.

## [0.8.0] - 2026-11-13

### Added
- The Advanced Folder Pattern add-on comes with Treewise. It recognizes more in a folder's names than the free add-on: years, quarters after a Q and months after a year that continue a series, and names that follow one of several patterns. Try it for 14 days with Try for 14 Days in Settings > Add-ons or in the overview of proposed names; after that it works with a licence key, entered with Enter Licence Key…. It is not for sale yet.
- A licence key can have an end date; Settings then says until when it counts, and how many days are left in its last week.
- Settings > Add-ons says what each add-on does and what it recognizes in a folder's names.
- `{seq}` takes a range, a list or an open end: `{seq:2-4}`, `{seq:2,4,6,8}`, `{seq:5-}`, and its width by leading zeros or a second colon: `{seq:001-}`, `{seq:5-:3}`.
- `{year:yy}` writes the year in two digits, `{folder:2}` is the folder above the one that holds the file, and `:lower`, `:upper` and `:title` write a field's text in small letters, capitals or with a capital at each word.

### Changed
- A name fits a pattern with `{seq}` only when its number is one the series can give, so `Q5` no longer fits `Q{seq:4}`.
- The overview says when a folder has too few names to recognize a pattern in: it needs at least 3.

### Fixed
- The buttons at the foot of the overview of proposed names have room around them again, instead of touching the window's edge.

## [0.7.0] - 2026-11-12

### Added
- Extract All… unpacks zip, tar, `.tar.gz`, `.tar.bz2`, `.tar.xz`, 7z, rar, iso, cpio and xar archives to a new folder, from the command bar, the context menu and the File menu. Nothing lands in the destination unless the whole archive extracted.
- Compress to ZIP puts an archive next to the selection and starts renaming it; Compress to also makes 7z and `.tar.gz` files. A zip or 7z leaves out `__MACOSX`, `._` files, `.DS_Store` and extended attributes.
- Suggest Names for Whole Folder… in the context menu and the File menu, for a folder so full that a right click always lands on a file.
- A double click opens an archive as a folder, and the sidebar's tree unfolds it. Inside it you can browse, sort, search, preview with Quick Look and copy or drag files out; Extract All extracts that archive. Zip, tar and 7z archives can be changed like a folder: add, replace, rename, move, copy, make folders and delete, with undo. A failed change leaves the archive as it was, and the first change puts a copy of the original in the Trash. Rar, iso, cpio and xar stay read-only.
- The sidebar's tree opens down to the folder or archive a tab shows; Settings can turn this off.
- A Go menu with Back, Forward and Enclosing Folder, as in Finder.
- Edit > Spelling and Grammar checks the spelling of a name you are typing; checking while typing is off until you turn it on.

### Changed
- Treewise's windows, menus, toolbar, Settings and everything in them are built the way Mac apps build them, which keeps a menu held open while a change ends from closing Treewise on macOS 26.
- Settings are laid out as other Mac apps lay out theirs: labels on the left, checkboxes and menus on the right.
- Treewise always opens again with the windows and tabs it had when it quit, whatever the system's setting for keeping windows says.
- On macOS 26 the progress panel and the badge on a drag stand on Liquid Glass.

### Fixed
- The first window opens on the main screen, not on the screen another display happened to give it.
- Ending a drag over the sidebar no longer closes Treewise.
- A change to a folder made while Treewise was reading it shows up, and an older reading no longer replaces a newer one.
- Renaming no longer offers one-time codes from AutoFill, which on macOS 26 could take the keyboard away from the name, so that ⌥Esc and Escape seemed to do nothing.
- A new archive, an extracted folder, a new folder and a renamed item are scrolled into view, also when sorting puts them far from where you were working.

## [0.6.0] - 2026-11-09

### Added
- Suggest Names… proposes names for a folder's files from a pattern that Treewise recognizes in the names already there, or that you type; you approve each name before anything is renamed. While renaming one file, ⌥Esc offers its proposals.
- Patterns with dates in several forms, also with month names in English, Dutch and German, the folder's name, a running number per year, quarter or month, optional parts and choices between parts. A name that nearly fits the pattern is offered written right. Fixed text in an optional part, as `[ correction]`, goes into a proposal only when the file's name already has it.
- Saved patterns in Settings > Names, to pick for a folder from the menu beside its pattern. A folder keeps the version it uses, is offered a newer one, and can update the saved pattern.
- Add-ons give the values for a pattern, and run in a separate service without internet access. Settings > Add-ons turns them on or off and sets their order. The free add-on reads a file's date and its current name, and recognizes the patterns of a folder's names when most of its files fit one.
- Settings > Names can clear what Treewise keeps for each folder you suggest names in. The settings of a folder not seen for 30 days on an attached disk go by themselves.
- The address bar starts at your home folder or a cloud folder, shows This Mac as an icon, and puts the parts that do not fit in a menu.

### Changed
- Settings has tabs: General, Names and Add-ons.
- The home folder shows a blue house in the sidebar and the address bar, so it stands out from the folders around it.

### Fixed
- Copying a folder, or moving it to another volume, keeps the folder's Finder tags and other extended attributes.
- A file name with a dot but no extension, like `2026.04.28 Permit`, gets `copy` at its end when a name is taken.

## [0.5.3] - 2026-11-05

### Added
- About Treewise links to the website and to the source code, which is now open under the Mozilla Public License 2.0.

### Changed
- Downloads and updates now come from the `mag243/treewise` repository.

## [0.5.2] - 2026-11-04

### Changed
- The website is now at treewise.m-domain.me, and updates are read from there.

## [0.5.1] - 2026-11-04

### Fixed
- The Settings window fits its contents, without a scroll bar.

## [0.5.0] - 2026-11-04

### Added
- Open in Terminal: the File menu (⌃⌘T), the command bar and context menus open a new terminal window in the folder. Choose Terminal, iTerm, Ghostty, Warp, kitty or Alacritty in Settings.
- Context menus show an icon beside every command.

## [0.4.0] - 2026-11-04

### Added
- The About panel shows the copyright line.
- Your home folder is under This Mac in the sidebar, after the volumes and before the cloud folders.
- Favorites are your own: add a folder from its context menu or by dragging it between the rows, drag to reorder, and remove any favorite without touching its folder. Restore Default Favorites brings the original list back.
- A small cloud marks a file that is only online, in the list and the icon view, and a ring shows its progress while it downloads. Browsing a cloud folder downloads nothing.
- Dropbox, Nextcloud, OneDrive, Google Drive and other cloud folders appear under Locations. They, iCloud Drive and your home folder cannot be renamed, moved to the Trash, cut or copied from Treewise.

### Fixed
- Clicking a folder in the sidebar's tree keeps the selection there when the folder is also a favorite, and going back or up to such a folder selects it in the tree if the tree shows it.

## [0.3.3] - 2026-11-01

### Added
- This Mac, as This PC in Explorer: click it in the sidebar, or go up from a volume, to see the volumes. The address bar starts with it.
- Eject a volume from Treewise: the eject button beside it in the sidebar, Eject in its context menu, or File > Eject (⌘E).

### Fixed
- A volume ejected or mounted while Treewise runs now leaves or joins the sidebar at once, and a window showing a folder on an ejected volume goes to This Mac.

## [0.3.2] - 2026-10-31

### Changed
- The arrow between two folders in the address bar points down while its menu of subfolders is open, as in Explorer, and is a little larger.

## [0.3.1] - 2026-10-30

### Fixed
- New Tab (⌘T) while a window shows a message, such as a path the address bar can't find, could make Treewise quit. A window that shows a message takes no new tab and is not put beside another until the message is answered, as on every Mac.

## [0.3.0] - 2026-10-30

### Added
- Refresh (⌘R) in the toolbar reads the folder again.
- A details pane at the right of the window (View > Show Details, ⇧⌘P, or Details in the command bar): a Quick Look preview and the selection's kind, size, date and folder, or the count and total size of several items.
- The address bar on a row of its own under the tab bar, as in Explorer: the path as buttons that take drops, a menu of the subfolders behind each arrow, and a field to type a path in (click its empty part or press ⌘L) that suggests folder names once typing pauses. The path bar at the bottom is gone.
- The command bar is a row under the address bar, as in Explorer: New, the actions, Sort and View menus with a label, and Window Beside; in a narrow window the buttons show only their icons. The view buttons left the toolbar for the View menu and the status bar.
- The status bar shows the item count at the left and icon buttons for List and Icons at the right, as in Explorer.
- A click on the name of the selected item renames it after a short wait, as in Finder and Explorer, in the list and in the icon view.

### Changed
- Tabs are macOS's window tabs: ⌘T and the + button open one, a tab tears off into its own window and Window > Merge All Windows joins them, as in Finder. ⌃⇥ shows the next tab. A file can no longer be dropped on a tab.
- After a restart every window comes back with its tabs, each with its folder, sort order and view; before, only the window that changed last did.
- Cut in one window and paste in another moves the items, as between tabs.
- Split view is gone: Window > Window Beside (⌥⌘N) opens a second window and puts the two on the halves of the screen, as two Explorer windows. Open in Other Window, ⌥-double-click and ⌥⌘↓ open a folder in the most recently active other window, and the double-click setting chooses between this window and the other one.
- Edit > Copy to Other Window and Move to Other Window, also in the context menu, copy or move the selection into the folder of the other window, with undo.
- Undo and Redo are shared by all windows, as in Finder: ⌘Z in any window undoes the last move, copy, rename, new folder or trash, also after a drag from one window to another.
- A window can't be made so narrow that the folder no longer fits beside the sidebar.

### Fixed
- New Window (⌘N) opens a second window; in 0.2.0 Treewise quit. The toolbar can no longer be customized.

## [0.2.0] - 2026-10-29

### Added
- A command bar in the toolbar, as in Windows 11 File Explorer: New Folder, Cut, Copy, Paste, Rename, Share and Move to Trash. The toolbar can be customized.
- Help > Treewise Website opens the download page.

### Fixed
- A click on empty space in a pane, below its last row, makes that pane the active one.

## [0.1.2] - 2026-10-29

### Fixed
- Check for Updates… can be chosen; in 0.1.1 it stayed disabled. The setting for checking automatically shows whether it is on.
- Installing with Homebrew no longer warns about deprecated forms in the cask.

## [0.1.1] - 2026-10-29

The first beta: Treewise browses, copies and moves like Windows Explorer, signed and notarized so it opens without a warning.

### Added
- A disk image to install from: drag Treewise into Applications. Started from elsewhere, Treewise offers once to move itself there.
- Updates through Sparkle: Check for Updates… in the Treewise menu, and a daily check that can be turned off in Settings.
- Copying and moving by dragging onto the list, the sidebar, a tab, the path bar or empty space, with a "Move to"/"Copy to" badge that follows ⌥ and ⌘; dragging to and from Finder, and from Mail and other apps that drag promised files.
- Cut, copy and paste, also through the system pasteboard; ⌥⌘V moves what ⌘C copied. New folder, inline rename and Move to Trash, all undoable.
- A conflict dialog with Replace, Keep Both and Stop, and Apply to All.
- A progress panel for long transfers, in bytes and naming the file being copied, with Pause, Resume and Stop, also inside a large file.
- An icon view with thumbnails beside the list (⌘1 and ⌘2), Quick Look with Space, and context menus.
- Keyboard shortcuts for tabs, panes, opening and searching, listed in the README; split view is ⌥⌘\. Settings has a button to System Settings, where any menu item can get a key of its own.
- Settings (⌘,): hidden files, file extensions, row size, the start folder, and where a double-clicked folder opens.
- The last window's panes, tabs, sort order and view come back after a restart.
- The app icon.
- Browsing the disk on macOS: a sidebar with Favorites and a Locations tree from This Mac, tabs per pane, split view with two panes, a sortable list (Name, Date Modified, Size, Kind), a path bar and a status bar; folders update live when their contents change.
- Dutch and German, following the system language.
- The core model and rules: drag move-or-copy, "copy" names for conflicts, per-tab history, tabs and split panes, sorting, and date, size and kind formatting.

## [0.1.0] - 2026-10-26

First build: an empty Treewise window, with the project, tooling and release pipeline behind it.

### Added
- Project skeleton: the macOS and iOS app targets, the `TreewiseKit` package with its four modules, and one test per module.
- `tools/setup.sh` and `tools/build.sh` to set up the environment and to check, build, and test from the command line.
- swift-format and SwiftLint rules, and git hooks that run the checks and enforce the commit message rules.
- A CI workflow that runs on release tags and by hand.
- Build numbers from the build's date and time (`YYYY.MMDD.HHMMNN`), and a release workflow that publishes the zipped macOS app on a version tag.
