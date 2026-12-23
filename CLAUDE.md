# Odin

Odin is a native iOS app for generating and editing fantasy worlds and the stories set in them. It will grow into a suite of world-building and story-writing tools, built out incrementally.

## Tech Stack

- **Language / UI:** Swift, SwiftUI
- **Project:** `Odin.xcodeproj` (scheme `Odin`); sources live in `Odin/` (file-system synchronized group, so new files in `Odin/` are picked up automatically)
- **Persistence:** SwiftData, synced to the user's private iCloud database through CloudKit (container `iCloud.com.jwinemiller.Odin`)
- **Bundle ID:** `com.jwinemiller.Odin`
- **Development device:** the physical iPhone Duo connected to this Mac (devicectl name `RHA`, identifier `00008160-000A035134C00036`). All builds are installed and tested there.

## Project Layout

- `Odin/Models/`: SwiftData models and `OdinStore` (the model container)
- `Odin/Features/<Feature>/`: screens, one folder per feature
- `Odin/Theme/`: the design system (see Visual Style)
- `Odin/Support/`: small shared helpers, such as `String.trimmed`
- `Odin/Mockups/`: design mockups, reference only
- `Tools/`: scripts, such as the icon generator

## Immutable Guidelines

### Data
- Local-first: everything is stored on the device, and the app works fully offline.
- Every file and project the user creates is saved to the user's iCloud, so nothing is lost if the device is lost. New data types must be included in iCloud backup from the start.
- iCloud is the only remote storage. No custom servers, third-party backends, or other cloud services.

## Data Model

Everything is grouped into **Worlds**, the top-level organizing unit.

```
World ──< Timeline ──< TimelineAge ──< TimelineEvent
World ──< WorldCalendar ──< CalendarUnit (nested through parent) ; TimelineAge >── WorldCalendar
                 └────────────────────< TimelineEvent >──< EventLink >──< TimelineEvent
World ──< Entity (character | group | faction | location) >──< Tie >──< Entity
World ──< WorldMap >── Entity (the location it shows; none for the whole world)
Entity ──< TimelineEvent (its important dates, through TimelineEvent.subject)
Event accounts and entity descriptions mention events (!name), locations (#name) and characters, groups and factions (@name)
```

- **World:** name, summary. Has many timelines (cascade delete).
- **Timeline:** name, summary. Belongs to one world. A world can have several, for different cultures, regions or parallel stories. Has many ages and many events (cascade delete). Every timeline has at least one age: the first is made with the timeline. Its `startYear`/`era`/`eraBeforeYear` fields are legacy, read only by `ensureAges` to build a first age for old timelines.
- **TimelineAge:** one age of a timeline with its own calendar: `name` (defaults to "The First Age", "The Second Age", …), `era` (label written with every year, e.g. "CE", "BC", "T.A."; empty means plain "Year N"), `eraBeforeYear` ("AD 1066" vs "1066 CE"), `countsDown` (years shrink as time passes, as with BC), `startYear` (defaults to 0; the first event defaults to it), `order`. Years restart in each age. Deleting an age deletes its events; the last age can't be deleted.
- **WorldCalendar** (`WorldCalendar.swift`, `CalendarFormat.swift`): a world's way of dividing a year, chosen per age (`TimelineAge.calendar`, nullified if the calendar is deleted). Its `CalendarUnit`s (seasons, months, …) nest to any depth through `parent`/`children`, ordered among siblings by `order` (reorder with `move(by:)`, add with `addUnit(under:context:)`). A unit with sub-units is as long as they are; otherwise it is `length` days (days are the smallest unit). Without units a year is `daysWithoutUnits`. `position(ofDay:)` finds the unit at each level for a day of the year, `dayOfYear(_:in:)` and `start(of:)` go the other way. `dateFormat` writes a day with tokens (`{year}`, `{day of year}`, `{unit}`, `{day of unit}`, `{unit 1}`, `{day of unit 2}`, an `nth ` prefix for "25th"; see `CalendarFormat`); empty uses the default ("{unit} {day of unit}", or "Day {day of year}"). Write dates with `write(day:year:)`, which puts the year first ("1066 CE · December 25") unless the format has `{year}`.
- **TimelineEvent:** title, summary, `year` (Int, may be negative), `dateDetail` (free text, such as "late autumn"), `day` (optional day of the year in its age's calendar; read `calendarDay`, which is nil without a calendar and kept within the year, and change it with `setDay`, which keeps the year's order), `isTurningPoint`. Belongs to one timeline and one age. `subject` is set when the event is an important date of an entity (see Important dates). Events sort by age `order`, then by year (descending when the age counts down), then by `orderInYear`: the hand-arranged order among events of the same year (fantasy calendars have no reliable months). Change an event's year through `moveToYear` and reorder through `moveInYear` / `TimelineEvent.renumber`, so `orderInYear` stays consistent.
- **Mentions:** free text (event accounts and entity descriptions, both `summary`) can mention any event in the same world as `!reference-name`, any location as `#reference-name` and any character, group or faction as `@reference-name`. `referenceName` is stored on the event or entity (`EntityKind.mentionKind`; `MentionKind.entityKinds` says which kinds a sign covers): the title or name lowercased, words joined by dashes, punctuation dropped; later ones with the same sign and name get `-2`, `-3`, … (so a character and a guild can't both be `@bob`). It's assigned when editing ends (`EventReferences.commitName`, `EntityReferences.commitName`; also when an entity is created by name), and renaming rewrites every mention of that kind across the world's accounts and descriptions (`World.rewriteMentions`). Stored names mean deleting one never renumbers another. Unlike events and locations, an `@name` that names no one (no character, group or faction) creates a blank character when the edit ends (`EntityReferences.createMentionedCharacters`), named from what was typed ("aldric-vane" → "Aldric Vane"); like mention links, only mentions added in that edit count (`MentionSnapshot`, taken when editing begins), so a deleted character isn't brought back. Parsing, completion and rewriting live in `References` (`MentionKind` gives each kind its sign); naming and lookup in `EventReferences` / `EntityReferences`. An entity's page lists the events whose accounts mention it (`Entity.mentioningEvents`, the Mentioned In panel, `EntityMentions.swift`), with each event's headline and date. Show free text through `MentionText` (links; `.mentionDestination` pushes the event, location or character page) or `References.plainText` (previews), never raw. A page editing free text puts `MentionSuggestions` in a bottom safe-area inset, watching the field's `TextSelection`.
- **EventLink:** links two events (`source`, `target`; shown in both events' **Lore** section). Made automatically when an account mentions an event (`isFromMention`, synced by `TimelineEvent.syncMentionLinks()` when editing ends), or by hand. Timing (`timingKind`, plus `timingYears` as the amount in `timingUnit`: hours, days, weeks, months or years) is stored from the source's side; always read and write it through `storedTiming(seenFrom:)` / `setTiming(_:seenFrom:)` / `timing(seenFrom:)`. Across timelines any span can be recorded. On a shared timeline only spans shorter than a year (hours to months) can be set; saving one moves the linked event into this event's age and year (`align(with:)`), and the recorded timing shows while both stay in that year; otherwise timing is computed from the years (`EventTiming.computed`).
- **Order within a year** (`YearTiming`): timed links between events of the same year give them relative times (months = 730 hours; for ordering only), and events with a calendar day are tied to one another by their days. The year's order must agree with those times; untimed events can sit anywhere. `YearTiming.place` puts an event just after the last timed event at or before its time. Every way of moving an event (`moveToYear`, `moveToAge`, `moveInYear`, Arrange drag + `YearTiming.correct`) keeps this true, so use them rather than setting `year`, `age` or `orderInYear` directly. Ending an edit links only the mentions newly added in it (`syncMentionLinks(newSince:)`), so a link the user removes stays removed. A mention link is dropped when neither account mentions the other any more, unless it has timing. The UI never shows how a link was made, and any link can be unlinked.
- Format years through `TimelineAge.formatYear` / `TimelineEvent.displayYear`, and full dates through `TimelineEvent.displayDate`, never by hand.
- **Entity:** a character, group, faction or location (`kind`); one model so they share one list, page and editor, and characters, groups and factions (`EntityKind.peoples`) can be tied to one another. Kept deliberately simple: `name`, a few basic facts per kind (`EntityBasics`: character Folk / Age / Home; group Kind / Based in; faction Kind / Seat; location Type, free text with no preset values; dates such as a founding are important dates, not facts), and `summary`, the free-text description where everything else goes. Basic facts are stored by key as JSON in `detailsJSON`; add one by adding it to `EntityBasics.fields`, and never rename or reuse a key. Read and write them with `detail(_:)` / `setDetail(_:for:)`, and show them with `value(of:)`. Fields marked `isLocation` (Home, Based in, Seat) are not stored as text but as a tie to a location (`LocationFields.swift`): set them with `setLocation(named:for:in:)`, which links the world's location of that name (ignoring case) or creates an empty one, or `setLocation(_:for:in:)`; an empty name clears the field. A location lists who names it (`namedHereBy`). `linkLocationFields` (run by `migrate`) links any text left in these fields. `epithet`, the first, detailed sketch's fields and the later Founded fact are retired: `foldRetiredDetails` (run by `migrate`) moves anything in them into the description. Belongs to one world (cascade delete with it).
- **Important dates** (`ImportantDates.swift`): an entity's dates (a birth, a founding) are ordinary timeline events whose `subject` is the entity (`Entity.importantDates`, read through `sortedDates`). Add one with `Entity.addImportantDate(titled:in:year:context:)`; new events in general come from `TimelineAge.addEvent`. Deleting the entity leaves its dates on their timelines (nullify); deleting a timeline removes them as usual. An important date's title is just what happened ("Born"); wherever events are listed away from the entity's page (timeline cards, Lore, Arrange, mention suggestions and links) show `headline`, which leads with the entity's name ("Bob — Born") unless the title already names it. Its reference name is made the same way (`referenceTitle`: `!bob-born`), and is updated when the entity is renamed.
- **WorldMap** (`WorldMap.swift`): a hand-drawn map of the whole world (`location` nil) or of one location; a place can have several. It starts as open sea, and `landData` holds the land drawn on it: JSON `LandStroke`s (`LandStroke.swift`: the brush's width and roughness, whether it's the eraser, and the points it went through; a river is a stroke too, with the points set for it and its `RiverStyle`; order matters) in external storage, read with `WorldMap.land(from:)` and saved with `setLand`. Points are on a fixed 800 × 800 page (`MapPage.size`; don't change it, saved land is in its coordinates). Only the strokes are saved; coasts are worked out from them by `Coastline`, so changing its numbers redraws every saved map. `ripples` (`RippleStyle`, stored as `rippleCount`, `rippleSpread` and `rippleGap`) sets the ripple lines off its coasts: how many (0 to 5), how far apart, and the gaps that break each one up. It's a setting for the whole map, never saved per stroke. `drawingData` is legacy: PencilKit ink from the first version, still shown over the land but not editable. Create with `World.addMap(of:context:)`. Deleting the location keeps its maps as maps of the whole world (nullify).
- **Tie:** a link between two entities (`source` → `target`). Relationships are one way and free text, with no fixed types: `label` is what the source's page says its relationship with the target is ("Father", "Sworn enemy"), and it shows only on the source's page (`Entity.relationships`). Create one with `Entity.relate(to:as:in:)`. A tie with `fieldKey` set fills the source's location field of that key with the target location (see Entity). A tie with `isNesting` instead says the source is part of the target (many-to-many, so a kingdom can be in an empire and a coalition at once). `EntityKind.nestingKinds` says what can be in what: groups and factions within each other, locations within locations (a hideout in a church in a city on a continent); characters don't nest. Nesting builds the outlines of the Factions and Locations lists (`listsAsOutline`). Create it with `nest(within:in:)` after checking `canNest(within:)` (allowed kinds only, no duplicates, no loops). Legacy fields: `kindRaw` and `note` (the first version's fixed kinds; `convertRetiredKind` turns them into labels or nesting) and `reverseLabel` (when relationships read both ways; `splitIntoOneWay` makes each into two one-way ties, and marks ties `isOneWay`, which new ones always are). `migrate` runs both, in that order.
- `OdinStore.migrate` runs at launch and brings older data up to the current model (currently: `Timeline.ensureAges`, `World.assignMissingReferenceNames`, `Entity.foldRetiredDetails`, `Entity.linkLocationFields`, `Tie.convertRetiredKind`, `Tie.splitIntoOneWay`). Don't re-run mention linking there: it would bring back links the user removed. Add future data fixes there.

Rules every model must follow so CloudKit can sync it:
- Every stored property has a default value or is optional.
- Every relationship is optional and declares its inverse.
- No `@Attribute(.unique)`.
- Register new models in `OdinStore.schema`.

### Testing
- Do not write unit tests or integration tests.
- Every change is built and installed on the iPhone Duo, where the user tests it by hand. Spend tokens and context on development, not testing.

### Scope
- Work only inside this directory. Never read or explore directories above it.

### Building Features
- Start simple. Build the smallest useful version of a feature first (for example: a name, a few basic facts and one free-text description), and add complexity only when the user asks for it.

### Code Organization
- Keep code organized and files focused.
- Move logic into helper functions when it is used more than once.
- Avoid nesting unless strictly necessary; prefer early returns and small functions.

## Screens

- **Worlds → World → a section's list → its pages** (Timelines → Timeline → Event, Characters / Groups / Factions / Locations → Entity, Calendars, Maps) on one `NavigationStack` (rooted in `WorldsView`, which registers the destinations).
- **World page** (`WorldDetailView`): kept compact, just the name and description over a grid of icons with counts (`WorldSectionGrid`), one per `WorldSection`. Nothing is listed on the page itself. A new part of a world gets a `WorldSection` case and its own list page, built on `OdinListPage` with a + in the toolbar.
- **Entity pages** (`Features/Peoples/`): the world page's Characters, Groups, Factions and Locations icons open `EntityListView` (cards; factions and locations as an outline of what is part of what). `EntityScreen` reads as a wiki entry (`WikiScaffold`: basic facts at a glance, then the description; Important Dates first in the side column, `EntityDates.swift`, each opening its event page, with Add an Important Date picking a title, timeline, age and year; then Mentioned In, the events whose accounts mention it) with Edit for the name, basic facts and description; links (`EntityTiesPanel`) are managed while reading: groups and factions have a Part Of panel (Place Within…, plus what they include), and every entity has Relationships, added by picking or naming someone and writing what the relationship is. A relationship shows only on the page it was written on. Locations are a name, a type and a description (the type shows wherever a location is listed: cards, outline rows, pickers, suggestions, and a location fact on another entity's page, through `descriptor` / `kindAndDescriptor` / `nameAndDescriptor`), and nest within other locations (Part Of panel, Place Within…), but have no relationships (`EntityKind.hasRelationships`); their page lists who names them in a location field (Named Here). Location fields in the editor (`LocationField`) suggest the world's locations while typing; a typed name links or creates a location when editing ends, and in view mode the fact links to the location's page. New entities open straight into editing.
- **Calendars** (`Features/Calendars/`): `CalendarListView` lists them; `CalendarEditor` edits one in place (name, an indented outline of units with a ••• menu each to move, divide or delete, days in a year when there are no units, and the format with token chips and sample days). Ages pick a calendar in the age form (`AgeFields`); the event editor then shows `EventDayField` (a unit and day within it, or day of the year).
- **Maps** (`Features/Maps/`): `MapListView` lists every map and a location's page lists its own (`MapGallery`: thumbnails, Draw a Map, long-press to delete). `MapEditor` opens full screen (so no back swipe competes with finger drawing): Coast Ripples, what the map is of and Done in the bar, the map (`MapCanvas.swift`), and a strip of `BrushControls` below (mode, tools, brush sliders, undo and redo). Two modes, toggled by icons: **Pan** (dragging moves the map) and **Draw** (dragging uses the selected tool); two fingers pan and zoom in both. Tools are `MapTool` cases shown as small map tiles (`MapToolIcon`); the landmass brush and the eraser, which share the Brush Size and Roughness sliders, and the river tool. The waves button in the bar opens the ripple settings (`RippleControls`: Lines, Vertical Distance between lines, Horizontal Distance between the pieces of a broken line). A sample of the brush shows over the map until a second after it last changed; don't tie it to the slider's `onEditingChanged` alone, which can report an end mid-drag. A blank map opens in Draw, others in Pan. It opens with the page covering the canvas and zooms out to the whole page on a margin.
  - `Landmass` (`Landmass.swift`) works the land out from its strokes in order, as one `CGPath`: the brush is a union, the eraser a subtraction. The coast is that path stroked beneath its own fill. `Coastline` makes each stroke's outline by moving it with noise that depends only on position, so a coast never shifts while it's being drawn; it outlines long strokes in pieces so only the last is redone.
  - **Rivers:** tap to set points, drag one to move it, then Finish (picking another tool or closing the map finishes it too). Touching the river between its points sets a new point there. With no river under way, tapping a finished one picks it up (`editRiver`) with its points and settings, to change or delete; finishing makes it the latest stroke, so no land drawn before the edit covers it, and `MapChange.river` undoes that. Tapping a point selects it, and Remove Point takes it out (a river keeps at least two). Settings changed while editing apply to that river only; those of a new river are remembered (`RiverSettings.saved`). The river under way (`MapCanvasController.riverSteps`) is drawn live, so its sliders reshape it: River Width and Bank Roughness in the strip, Meander in `RiverControls`, which floats over the foot of the map so the map isn't resized. A finished river is one eraser-like stroke, so it has real banks and land drawn over it covers it. `RiverCourse` works out where it runs: a smooth curve through the points, then straying and bends that both grow with the one Meander setting (kept gentle, with no loops or oxbow lakes, at the user's request), fixed by the river's `seed`. Changing its numbers redraws every saved river.
  - `CoastRipples` makes the ripple lines from the finished land, so they follow every coast, old or new, drawn or erased. They come from a simplified outline (full detail takes seconds) and are worked out off the main thread after each change; the number of lines and their gaps only restyle lines already made, while the spread makes them again.
  - The land is worked out off the main thread when a map opens; until then (`isReady`) it can't be changed. `MapCanvasController.stages` keeps the land after each of the last 30 strokes for quick undo, and works it out again beyond that.
  - The canvas is a plain `UIScrollView` that handles touches itself. A second finger early in a stroke turns it into a pinch and drops the stroke; after a short distance, or with the pencil, the stroke is certain and gestures are held off.
  - The top bar is a plain view: a navigation bar reacts to the canvas scrolling and sends the layout into an endless loop, so don't put the canvas in a `NavigationStack`. Nothing around the canvas should change its size while it's in use.
  - `MapCanvasController` holds the strokes and saves a second after drawing pauses, on leaving the app and on closing; a map left blank is discarded. Undo and redo cover every change to the map (`MapChange`), so give any new kind of change a case. Undo reaches back through strokes from earlier sessions too; redo lasts until the map is closed.
- **Event page** (`EventPage` / `EventScreen`): opens in view mode; the Edit button in the top-right toolbar switches to the editor (and back with the checkmark). On a phone the event is pushed as its own page; unfolded, `EventPage` fills the timeline's side panel and the Edit button sits in the timeline's toolbar. Following a mention pushes the linked event's page, so Back returns to the previous event. An important date's page links back to its entity under the title. `EventRoute` is also registered on the root stack, so any page can push an event with a `NavigationLink`. Events sharing a year are reordered from the timeline's ••• menu (Arrange Events, drag handles per year) or by long-pressing an event (Move Earlier/Later in Year). Typing `!` (events), `#` (locations) or `@` (characters, groups and factions) in the Account field, or in an entity's Description, shows matches in a strip above the keyboard; in view mode the mentions are links. Below the account, in view mode, the **Lore** section (`EventLore.swift`) lists linked events with their timing; links can be added, timed and removed there without entering edit mode.

## Visual Style

Fantasy-inspired with a Tolkien influence, like an illuminated manuscript or an old map, but with a clean, uncluttered layout. **Light mode only** for now (forced in Info.plist and through `.preferredColorScheme(.light)`).

All styling lives in `Odin/Theme/`. Use it; don't hard-code colours, fonts or one-off styles in views.

- **Colours** (`OdinColors.swift`): parchment background, vellum for cards, ink for text, forest green for primary actions and tint, gold for ornament and borders, ember for destructive actions. Use `Color.odin*` only.
- **Type** (`OdinTypography.swift`): the system serif (New York) through `Font.odin*`, so Dynamic Type works. Use `.odinEngraved()` for uppercase, widely tracked labels and buttons.
- **Surfaces** (`OdinSurfaces.swift`): `.odinBackground()` on every screen and `.odinCard()` for panels (double gold rule); `.mapPlateFrame()` around maps. Spacing comes from `OdinMetrics` and is kept tight: `cardSpacing` between cards, `sectionSpacing` between the parts of a page. Every grid of cards is an `OdinCardGrid`.
- **Ornaments** (`OdinOrnaments.swift`): `OdinEmblem` (the Yggdrasil emblem, tintable), `OrnamentDivider`, `OdinSectionHeader`.
- **Buttons** (`OdinButtonStyles.swift`): `.buttonStyle(.odinPrimary)` and `.buttonStyle(.odinSecondary)`.
- **UIKit chrome** (`OdinAppearance.swift`): navigation bar fonts and colours, applied at launch.
- **Layout** (`OdinLayout.swift`): every screen is designed for three widths through `AdaptiveLayout` / `LayoutClass`: `compact` (standard iPhone or folded Duo), `regular` (Duo unfolded, portrait) and `wide` (Duo unfolded, landscape). `FlowLayout` wraps chips.
- **Components** (`OdinComponents.swift`): `OdinPanel`, `OdinInfobox`, `OdinChip`, `OdinField`, `OdinMonogram`, `OdinLinkRow`, `OdinBulletList`, `TurningPointBadge`, `OdinYearField` (use it for every year entry: it can be emptied while typing and reports nil, and forms must not save without a year).
- **Wiki** (`OdinWiki.swift`): `WikiScaffold` (header, facts, article, related, laid out for compact / regular / wide, with a tappable contents sidebar when wide), `WikiSection`, `WikiProse`, `WikiTitleBlock`.
- **Scaffolds** (`OdinScaffolds.swift`): `OdinEmptyState`, `OdinListPage`, `OdinFormSheet`, `OdinEditToggle` (Edit / checkmark toolbar button for view and edit modes), `NameAndSummaryFields`, `NameAndSummarySheet`, `.odinReadableWidth()`.
- **Keyboard** (`OdinKeyboard.swift`): the Done seal, a checkmark pinned to the top-right corner of the field being edited, which scrolls with it and puts the keyboard away and saves. Mark every text field with `.odinTextInput()` and put it inside an `OdinField` (which shows the seal). Don't use SwiftUI's `.keyboard` toolbar placement.

## Design Reference

The design mockups are kept apart from the real app, as a reference for the user and for Claude:
- **In the app:** the palette button on the home screen opens Design Reference, which lists the Chronicle, Map Drawing, Character, Location and Event mockups.
- **In code:** `Odin/Mockups/`. Real features should follow these layouts and reuse their pieces. Move a piece into `Odin/Theme/` once a real feature uses it.
- **Gallery:** screenshots of all five at three sizes: https://claude.ai/artifact/WWd5AWKjyruuMsRfPraxua
- Launching a Debug build with `-snapshotMockups` renders each mockup at all three sizes into the app's `Documents/Mockups` folder.
- **Icon and emblem:** generated by `Tools/generate_icon.swift` (just the Yggdrasil tree, roots and crown: black on white for the app icon, white on clear for the tintable in-app emblem; no ring or circle). Edit the script and rerun `swift Tools/generate_icon.swift` from the repo root; don't edit the PNGs by hand.

## Git Workflow

- Commit and push every change.
- Do work on a feature branch (e.g. `feature/<name>`), not directly on `main`.
- When a feature is finished, merge its branch into `main` and push `main`. No manual review is needed; branches exist to keep work isolated.
- If a push fails (e.g. SSH key unavailable), continue working locally and tell the user. They will ask for a re-push when they are available.

## Build & Install

Build for the connected device and install it:

```sh
xcodebuild -project Odin.xcodeproj -scheme Odin -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath build \
  -allowProvisioningUpdates build

xcrun devicectl list devices            # find the physical iPhone's identifier
xcrun devicectl device install app --device 00008160-000A035134C00036 \
  build/Build/Products/Debug-iphoneos/Odin.app
```

Signing uses the paid Apple Developer team `UFE3UFZK58` (identity "Apple Development: Josh Winemiller (2F8TXNLZGQ)", profile "iOS Team Provisioning Profile: com.jwinemiller.Odin", managed automatically by Xcode). Entitlements are in `Odin.entitlements` (iCloud/CloudKit and push, which CloudKit sync needs). Do not use the free Personal Team (`DA5H8W2E6J`); it owns the old `com.joshwinemiller.Odin` ID, which is no longer used.
