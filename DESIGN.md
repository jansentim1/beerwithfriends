---
name: PubDates
description: One big drawn glass, swiped through families of drinks; tap it and your mates hear it; each glass empties in an hour, the row stays until you have seen it, then two hours.
colors:
  pint-amber: "#E68A00"
  pint-amber-dark: "#FFA733"
  amber-ink: "#A35A00"
  amber-ink-dark: "#FFA733"
  stout-ink: "#291700"
  amber-wash: "rgba(230, 138, 0, 0.14)"
  amber-wash-dark: "rgba(255, 167, 51, 0.18)"
  ground: "#F2F2F7"
  ground-dark: "#151517"
  surface: "#FFFFFF"
  surface-dark: "#262629"
  glass-on-black: "rgba(255, 255, 255, 0.18)"
  glass-outline: "rgba(0, 0, 0, 0.55)"
  glass-outline-dark: "rgba(255, 255, 255, 0.55)"
  glass-body: "linear-gradient(90deg, rgba(0, 0, 0, 0.10), rgba(0, 0, 0, 0.03), rgba(0, 0, 0, 0.12))"
  glass-body-dark: "linear-gradient(90deg, rgba(255, 255, 255, 0.10), rgba(255, 255, 255, 0.03), rgba(255, 255, 255, 0.12))"
  glass-highlight: "rgba(255, 255, 255, 0.35)"
  glass-highlight-dark: "rgba(255, 255, 255, 0.25)"
  glass-glint: "rgba(255, 255, 255, 0.30)"
  glass-glint-dark: "rgba(255, 255, 255, 0.20)"
  glass-shadow: "rgba(0, 0, 0, 0.10)"
  glass-shadow-dark: "rgba(0, 0, 0, 0.22)"
  liquid-meniscus: "liquid colour 12% toward white, at 60% (80% on still wine)"
  liquid-special: "#8C3808"
  liquid-special-dark: "#B85414"
  liquid-wine: "#731430"
  liquid-wine-dark: "#9E2145"
  liquid-bubbles: "#EDD180"
  liquid-bubbles-dark: "#F5DE94"
  liquid-cocktail: "#99CF8F"
  liquid-cocktail-dark: "#A8DE9E"
  liquid-whisky: "#BD701C"
  liquid-whisky-dark: "#D98A2E"
  liquid-milk: "#F5F0E0"
  liquid-milk-dark: "#EBE6D6"
  liquid-hazy: "#EDDB94"
  liquid-hazy-dark: "#F2E3A3"
  liquid-blond: "#F2C74C"
  liquid-blond-dark: "#F7D466"
  liquid-white: "#F0E6A8"
  liquid-white-dark: "#F2EBB8"
  liquid-rose: "#ED9EA8"
  liquid-rose-dark: "#F2ADB8"
  liquid-orange: "#E67326"
  liquid-orange-dark: "#F08538"
  liquid-clear: "#C7DBEB"
  liquid-clear-dark: "#B2C7DB"
  liquid-gold: "#E6BD5C"
  liquid-gold-dark: "#F0CC70"
  liquid-cola: "#3D1F0F"
  liquid-cola-dark: "#572E1A"
  liquid-water: "#B2D6F2"
  liquid-water-dark: "#9EC2E6"
  foam: "#FCFAF0"
  foam-dark: "#F0EBDE"
typography:
  wordmark:
    fontFamily: "SF Pro Rounded, -apple-system, system-ui, sans-serif"
    fontSize: "44pt (@ScaledMetric relative to largeTitle)"
    fontWeight: 800
    lineHeight: 1.1
    letterSpacing: "normal"
  display:
    fontFamily: "SF Pro Rounded, -apple-system, system-ui, sans-serif"
    fontSize: "largeTitle (34pt)"
    fontWeight: 700
    lineHeight: 1.2
  headline:
    fontFamily: "SF Pro Rounded, -apple-system, system-ui, sans-serif"
    fontSize: "title (28pt)"
    fontWeight: 700
    lineHeight: 1.2
  title:
    fontFamily: "SF Pro Rounded, -apple-system, system-ui, sans-serif"
    fontSize: "title2 (22pt)"
    fontWeight: 700
    lineHeight: 1.25
  hero-label:
    fontFamily: "SF Pro Rounded, -apple-system, system-ui, sans-serif"
    fontSize: "title3 (20pt)"
    fontWeight: 700
    lineHeight: 1.25
  row-title:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "headline (17pt)"
    fontWeight: 600
    lineHeight: 1.3
  body:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "body (17pt)"
    fontWeight: 400
    lineHeight: 1.3
  secondary:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "subheadline (15pt)"
    fontWeight: 400
    lineHeight: 1.3
  footnote:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "footnote (13pt)"
    fontWeight: 400
    lineHeight: 1.35
  label:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "caption (12pt)"
    fontWeight: 400
    lineHeight: 1.35
rounded:
  hero: "20pt"
  card: "16pt"
  chip: "12pt"
  pill: "9999px"
  circle: "50%"
spacing:
  xxs: "2pt"
  xs: "4pt"
  sm: "8pt"
  md: "12pt"
  lg: "16pt"
  xl: "20pt"
  xxl: "24pt"
components:
  button-hero:
    backgroundColor: "{colors.pint-amber}"
    textColor: "{colors.stout-ink}"
    typography: "{typography.hero-label}"
    rounded: "{rounded.hero}"
    height: "64pt"
    width: "100%"
  button-round-icon:
    backgroundColor: "{colors.amber-wash}"
    textColor: "{colors.amber-ink}"
    rounded: "{rounded.circle}"
    size: "56pt"
  pill-filled:
    backgroundColor: "{colors.pint-amber}"
    textColor: "{colors.stout-ink}"
    typography: "{typography.secondary}"
    rounded: "{rounded.pill}"
    padding: "0 14pt"
    height: "36pt"
  pill-tinted:
    backgroundColor: "{colors.amber-wash}"
    textColor: "{colors.amber-ink}"
    typography: "{typography.secondary}"
    rounded: "{rounded.pill}"
    padding: "0 14pt"
    height: "36pt"
  pill-quiet:
    backgroundColor: "rgba(118, 118, 128, 0.12)"
    textColor: "rgba(60, 60, 67, 0.6)"
    typography: "{typography.secondary}"
    rounded: "{rounded.pill}"
    padding: "0 14pt"
    height: "36pt"
  status-pill:
    backgroundColor: "rgba(118, 118, 128, 0.12)"
    textColor: "rgba(60, 60, 67, 0.6)"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    padding: "0 10pt"
    height: "28pt"
  avatar:
    backgroundColor: "{colors.amber-wash}"
    textColor: "{colors.amber-ink}"
    rounded: "{rounded.circle}"
    size: "44pt"
  drink-hero-disc:
    backgroundColor: "{colors.surface}"
    border: "2pt inside the edge, primary at 12% (18% dark)"
    pourGlow: "liquid colour of the drink at 22%, in over the pour, out over 600ms"
    rounded: "{rounded.circle}"
    size: "min((screen width - 32pt) x 0.56, 240pt); 192pt on a 375pt phone"
    glass: "0.62 of the diameter, centred"
  family-strip:
    textColor: "liquid colour of the drink on the disc for the current word, secondary label others"
    typography: "caption semibold, one line, 0.8 minimum scale"
    underline: "2pt capsule in the same liquid colour under the current word"
    height: "44pt"
  feed-glass-disc:
    backgroundColor: "{colors.amber-wash}"
    rounded: "{rounded.circle}"
    size: "56pt"
  map-pin:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.circle}"
    size: "60pt"
  field-card:
    backgroundColor: "{colors.surface}"
    typography: "{typography.body}"
    rounded: "{rounded.card}"
    padding: "0 14pt"
    height: "52pt"
---

# Design System: PubDates

## Overview

**Creative North Star: "The Glass on the Disc"**

PubDates is a native iOS consumer app played straight at the craft level of Instagram, Pinterest and Tikkie: system backgrounds, system type, system navigation, one committed accent. What owns the screen is one big drawn glass on a white disc with a dark ring under the large title. It starts on beer, at the pils; swiping left and right pages the families (beer, wine, spirits, cocktails, shots; the zero-alcohol drinks left the picker on 2026-12-21), up and down walks the drinks inside one (pils, witbier, blond, tripel and on). The glass rests empty; tapping it fills it to the brim, opens the camera, and the new row springs in at the top of the feed with the same glass full. Over the next hour that glass drains (15 minutes until 2026-12-23; Gijs: "kwartier is te snel"), on the disc, on the feed row and on the map pin; the row stays until you have seen it and two hours more, and it is the only row that person has: a new drink replaces the old one. The feed is who is drinking right now, not a timeline to scroll.

The material is flat and tonal. Nothing casts a shadow; depth comes from the grouped ground against a surface card, from amber washes that lift a control without lifting it off the page, and from system material blur over the map and the camera. Corners are large and continuous (20 pt hero, 16 pt card, 12 pt chip, capsules on every pill, a circle under the hero glass). Dark mode is first class: the accent, the wash, every liquid and the foam are re-tuned per scheme rather than dimmed, and the glasses read as the same drinks on white and on black.

The glasses are the only place in the app with colour beyond amber, and they are content, not chrome: burgundy is wine, pale gold is bubbles, near-black under a thick cream head is a stout. Chrome stays amber, ink and system neutrals. The voice is warm, short and Dutch-direct in English: "Tap a glass to log it", "Nobody to hear you yet", "Add a mate", "Claim it 🍺". Emoji (🍺 🍻 📸 👀 📍) sit inside labels next to words and never replace an icon that carries meaning on its own.

**Key Characteristics:**
- One accent (pint amber) re-tuned per scheme, split into a fill role and a text role; the drawn glasses are the only other colour, and they are content.
- The hero is one vector glass on a 192 to 240 pt surface disc with a 2 pt ring: families left and right, drinks up and down, a tap to pour; every logged drink carries its glass, emptying in an hour.
- Flat, tonal depth: ground vs. surface, amber wash for lift, material blur over map and camera, no shadows.
- SF Pro for reading, SF Rounded bold for everything that names or commands (large titles, empty-state headlines, the hero label, initials).
- Large continuous corners: 20 pt hero, 16 pt card, 12 pt chip, capsules and circles everywhere else.
- Native iOS canon throughout: five-tab bar, large collapsing titles, plain list on Home, inset grouped elsewhere, sheets with detents, swipe actions and context menus.
- Motion is a 350 ms pour on the glass level, a spring on row arrival, a once-a-minute drain tick (each glass empties in an hour), and a fade on the glass leaving the row; Reduce Motion cuts every one of them to a 180 ms state change.

## Colors

One accent on system neutrals, with two roles (fill and ink) so it stays legible in sunlight and dark bars; seven liquid colours that are drink content, not chrome.

### Primary
- **Pint Amber** (`pint-amber` light, `pint-amber-dark` dark): the fill accent. Carries the liquid in the pils glass, the filled "📸 View once" chip, Accept and Add pills when they are live, the "Use photo" and "Open Settings" capsules in the camera, the Share-place toggle, the tab bar tint, the Report swipe action, and the count badge on a map pin. Also the fill of `HeroButtonStyle` where it still ships (see Components). Tuned per scheme so it reads as the same beer on white and on black.
- **Stout Ink** (`stout-ink`): the ink on top of Pint Amber, always dark regardless of scheme (6.5:1 on the light fill, 8.9:1 on the dark fill). Hero labels, filled-pill labels, the pin count badge.
- **Amber Ink** (`amber-ink` light, `amber-ink-dark` dark): amber as words and glyphs. The checkmark in the All drinks sheet, the camera cell glyph, avatar initials, tinted-pill labels, the Settings list tint (row glyphs and link text), the "Not you? Sign out" link, the bell glyph on the notification footnote. Measured at 5.2:1 on white and 4.6:1 on the amber wash in light mode; identical to the fill in dark mode, where bright amber already clears the bar on black.
- **Amber Wash** (`amber-wash` light, `amber-wash-dark` dark): the 56 pt camera cell, the 56 pt disc around a feed glass, the disc under a map pin, every avatar, every tinted pill, and the 88 pt onboarding badge. It carries Amber Ink or a drawn glass, never Pint Amber text.

### Secondary: the liquids
Content colours: each drink is an explicit, scheme-aware liquid, lifted in dark mode so no glass reads as a hole. They appear only inside `DrinkGlassView`.
- **Pils**: Pint Amber itself (the house colour is a pint).
- **Special beer** (`liquid-special`, `liquid-special-dark`): deep amber, a dubbel or a bock.
- **Wine** (`liquid-wine`, `liquid-wine-dark`): burgundy.
- **Bubbles** (`liquid-bubbles`, `liquid-bubbles-dark`): pale gold, with three static white (75%) bubbles standing in the flute.
- **Cocktail** (`liquid-cocktail`, `liquid-cocktail-dark`): pale green in a martini cone.
- **Whisky** (`liquid-whisky`, `liquid-whisky-dark`): caramel in a tumbler.
- **Stein** (`pint-amber`): the house pils in a straight mug, the one glass whose decoration is a handle beside the body rather than a stem under it.
- **Pint** (`liquid-pint`): copper, a shade deeper than the house pils, in a nonic glass (straight sides, a bulge a hand's width down).
- **Stout** (`liquid-stout`): near-black with a red cast in a waisted tulip pint, under a head half again as thick as the other beers' (0.12 of the glass against 0.07).
- **Baby bottle** (`liquid-milk`, `liquid-milk-dark`): warm milk white in a feeding bottle; collar, teat and four measuring ticks stroked only, the milk stays in the body.
- **Foam** (`foam`, `foam-dark`): cream rather than pure white, the head on a pils or a special beer, so it reads on both grounds.
- **Glass outline** (`glass-outline`, `glass-outline-dark`): the system label colour at 55%, stroked at 2.8% of the glass height (2 pt at 72 pt, 1.2 pt at 44 pt), round caps and joins. **Glass body** (`glass-body`, `glass-body-dark`): label at 5%, the fill of the empty cavity.

### Neutral
- **Ground** (`ground` / `ground-dark`): `systemGroupedBackground`. Behind inset grouped lists, onboarding, the QR sheet and the change-username sheet.
- **Surface** (`surface` / `surface-dark`): `secondarySystemGroupedBackground`. Inset grouped cards, the rounded field card, the hero disc, the disc under a map pin. Home is a plain list, so its rows sit directly on the system background.
- **Label / Secondary / Tertiary label**: system `.primary`, `.secondary`, `.tertiary`. Copy, row titles, relative times, glass captions, footnotes, the chevron on the Username row.
- **Tertiary fill**: `tertiarySystemFill` behind quiet pills, status pills and the drink counter.
- **Glass on black** (`glass-on-black`): white at 18% for the "👀 View once" pill and the close circle in the photo viewer; the camera uses `systemUltraThinMaterialDark` behind cancel, flip and Retake. The map's empty-state card uses `regularMaterial`.
- **System red, green, orange**: destructive tint (Block, Delete account, Remove mate, "Taken"), "Available 🍻", and an unverifiable check. Semantics, not brand.

### Named Rules
**The Fill-Or-Ink Rule.** Pint Amber is a fill; Amber Ink is a word. Any amber that carries text or a glyph on a light background uses `amber-ink`, never `pint-amber` (2.3:1 on white). Settings tints its list with `amber-ink` and its toggle with `pint-amber` for exactly this reason. If a control has amber on both sides, the label is Stout Ink.

**The Content Colour Rule.** Colour beyond amber lives only inside a drawn glass. Burgundy, gold, green, caramel and milk white are liquids; they never become a badge, a chart, a tint or a second accent. The one exception is the hero, where the drink on the disc lends its liquid to the family strip's current word and underline and to the one-shot wash and drops of a pour. The pils liquid is the accent, which is what makes the house beer and the chrome read as one family.

**The Wash Ceiling Rule.** Amber Ink on Amber Wash clears WCAG AA at 4.6:1 with thin headroom. Do not darken the wash, lighten the ink, or stack a wash on a wash; when a state needs more presence, step up to a filled pill with Stout Ink.

## Typography

**Display Font:** SF Pro Rounded, bold (system sans fallback)
**Body Font:** SF Pro Text (the system text styles, unchanged)
**Label Font:** SF Pro Text caption (regular under the glasses, semibold in pills and eyebrows)

**Character:** A friendly consumer pairing. Rounded bold for the things that name or command (the wordmark, every large title, the empty-state headlines, the hero label, initials, the pin count); regular SF Pro for everything you read. Every face is bound to a Dynamic Type text style, so the ramp scales as one; fixed sizes exist only inside fixed circles (initials at 40% of the diameter, the 11 pt pin count) and in the UIKit camera layer.

### Hierarchy
- **Wordmark** (rounded heavy, 44 pt scaled with largeTitle, one line, 0.5 minimum scale): "PubDates" on the sign-in screen only.
- **Display** (rounded bold, `.largeTitle`): navigation large titles ("PubDates", "Mates", "Map", "Settings") via the nav bar appearance installed at launch, and "Pick your username". Inline titles ("Add with QR") are rounded semibold headline.
- **Headline** (rounded bold, `.title`): the profile-unavailable title.
- **Title** (rounded bold, `.title2`): empty-state headlines on Home and Map, the Settings profile name, the QR sheet's @username, a map callout's place name, "New username" on the change sheet, camera-denied notices.
- **Hero label** (rounded bold, `.title3`): the label inside `HeroButtonStyle`.
- **Row title** (`.headline` semibold): names on feed rows, mate and request rows, callout rows, the photo viewer.
- **Body** (`.body`): onboarding copy, text fields, Settings rows, camera-denied copy.
- **Secondary** (`.subheadline`): relative time and place on a row, usernames, empty-state explanations, the drink name in a callout; semibold inside pills.
- **Footnote** (`.footnote`): "Tap a glass to log it", field hints, the sign-in reassurance, the once-a-day note, the version footer, callout times.
- **Label** (`.caption`): the family strip under the hero (semibold, one line, 0.8 minimum scale, Amber Ink on the current family, secondary on the rest); semibold in status pills; semibold, uppercase, 0.6 pt tracking in the Mates eyebrows.

### Named Rules
**The Rounded-Names Rule.** SF Rounded is reserved for things that name or command: wordmark, large titles, empty-state and sheet headlines, the profile name, the hero label, initials, the pin count. Row text, copy, hints, captions and pills stay in SF Pro Text so the rounded face keeps its meaning.

**The Text-Style Rule.** Every font is a system text style or a `@ScaledMetric` relative to one. A raw point size is allowed only inside a fixed circle or in the UIKit camera layer.

## Layout

Single-column iPhone layouts inside native containers. Every tab is a `NavigationStack` with a large title that collapses on scroll; the floating tab bar carries five items (Beers, Feed, Mates, Map, Groups); Settings is behind the profile button on Home.

- **Home** is two tabs over one feed since 2026-12-23 (Tim: "je ziet niet welke je nog open hebt staan ... nu moet je scrollen, dat is niet duidelijk", then "ik wil liever wel die lijstview, misschien nieuwe tab?"). **Beers** (`.plain` list): no logo row, the plus and the search/profile pill overlay the hero's top corners (hero padded 28 pt at the top); under the hero the map card (the mates strip of the morning of 23-12, "MATES NOW · n TO VIEW" with a disc per mate, went the same day: Tim, "moet dat er nog in?"; the Feed tab's badge carries the count, the Feed rows carry the who; on the map card an amber "n photos to view" pill in the top-left corner opens the Feed, and the pins of mates with a sealed photo wear the same 3 pt amber ring as the photo chip) filling everything to the bottom edge under the floating tab bar (Tim, 2026-12-23: "de map mag nu groter tot onderaan"; the Beers tab is a ScrollView sized to the viewport, so it is the same picture on every width and scrolls only on the smallest phones at large type; the coaster sits 48 pt under the top so its arc clears the search/profile pill at 78 % width): a real Apple map again since 2026-12-23 (dark, muted, no points of interest, under a 45 % green wash; pins and your dot drawn above the wash via MapReader; a tap opens the Map tab). The sketched streets of 21-12 are gone: made-up streets and a decorative block that read as a UI element (Gijs). **Feed** (second tab, `text.bubble`, an amber count badge for photos still to view; the only tab with the "Quiet round" / "Nobody to hear you yet" empty states since 2026-12-23): title "Feed" in the large display face, a line "3 out · 1 photo to view", then the rows with photo chip, replies, cheers and the swipe actions. Both are `HomeView` in `.hero` or `.feed` mode over the one `HomeViewModel` the tab shell owns. Older text follows. The hero lives inside the list so the title collapses natively, with row insets 4 pt top, 16 pt sides, 20 pt bottom. Top to bottom: the disc (192 pt on a 375 pt phone), 8 pt, the drink name in the hero label face, 10 pt, the family strip (44 pt), 4 pt, the quiet "All drinks" pill centred, then at 8 pt one footnote "Tap the glass, snap your drink". About 370 pt at default type, so the first feed row shows on a 375 × 812 phone. The feed follows with no eyebrow: one row per drink at 10 pt vertical, 16 pt horizontal insets; 56 pt glass disc, name over time, then chip, reply pills and cheers pill on the trailing edge at 8 pt. At accessibility Dynamic Type sizes the trailing controls drop under the name into a leading-aligned column, and the family strip breaks into two rows of three. The empty state sits top-aligned under the hero with 24 pt insets: a title, one line and one tinted pill, all in the first viewport.
- **All drinks** (sheet, `.medium` and `.large`): one inset grouped section per family, each row a bare 44 pt glass in a 56 pt frame, the name, and a checkmark in Amber Ink on the drink the disc shows. The whole row is the button; a tap pours that row's glass for 250 ms, then the sheet closes and the disc pours and opens the camera as a tap would.
- **Mates and Settings**: `.insetGrouped` lists. Rows use 12 pt between avatar and text, 2 pt between name and username, 4 to 6 pt vertical row padding. Settings opens with a centred header (72 pt avatar, name, @username, drink counter at 12 pt spacing, 12 pt vertical padding, no section header) and then an "Account details" group whose Username row is label, secondary value and a tertiary chevron at a 44 pt minimum height.
- **Groups** (`.insetGrouped`): "My groups" and "Tonight's round · Thu 10 Sep", with the two membership actions (filled "Create a group", tinted "Join with code") in a clear transparent row between them so the cards keep their corners. Groups rank by who is out, never by how much anyone drank (App Store guideline 1.4.3): most members out today, then the group whose first member went out earliest, then name. One anatomy for every row: a 30 pt rank marker (the crown and the amber only for a group with someone out), the name over "3 mates · 12 total", "3 out" (or "Nobody out") in a Status pill on the trailing edge; a group of mine is marked by an Amber Ink name, never a washed row. With nothing to rank, one Home-style empty state claims half the viewport and both sections stay away.
- **Group detail** (sheet, `.large`): counters as Status pills, then the join code (members only: tap to copy, ShareLink below it), then four things in order — **Who's out**, the people in the group in the order they went out today (the crown means first one out), then everyone not out by name, each row the group row at one scale down: the rank marker in the leading slot instead of an avatar, name in Amber Ink when it is me, "@username · 7 total" under it and "Out since 19:12" in the pill (Amsterdam clock); someone not out gets no pill. Nobody out is a state, not a bug: everyone keeps a place and the footer says "Nobody's out yet. First one opens the round." Then **Notes**, a line to the group ("wilde even meedelen dat er lekker wordt gejand op deze zaterdagmiddag"): a bare field with a trailing Send pill at the top of the section the way the Mates search sits, 140 characters with the counter appearing at 120, then every note newest first as name (Amber Ink when mine) over the text with a relative time on the trailing edge, mine deletable by swipe. The footer carries the server's rule up front — "Everyone in the group gets a push. One note a minute." Then the one-tap **"Add all 3 as mates"**, which skips me and anyone I'm already mates with and reports one summary line, never one alert per person; it hides itself when nobody is left to ask. Leave group closes the sheet.
- **Map**: the map fills the tab under the large title, flat standard style (the system swaps to the dark map itself), with the user-location button and compass as the only controls. The empty-state card floats at the centre on `regularMaterial`, 20 pt padding, 340 pt maximum width, 24 pt outer margin. Its words and its material let pans and pinches through; the one thing that catches a touch is the tinted "Put me on the map" pill, which turns on the place opt-in where the empty map explains why it is empty. With the switch already on, the pill goes and the copy says you will appear when you log. A tapped pin opens a sheet at `.fraction(0.25)` and `.medium` detents with a drag indicator, 16 pt horizontal and 20/16 pt vertical padding. With nothing to show the camera rests on the whole Netherlands (52.2, 5.3 at a 3.5° span); the first snapshot that carries pins springs the camera to the box around them plus a 40% margin, clamped to 0.03° at the tight end so a single drink opens on its neighbourhood and 6° at the wide end so mates in two countries still share a screen. That happens exactly once — after it, the camera is the user's.
- **Onboarding**: hero centred in the upper part of a scroll view (18% top spacer, 24 pt margins); the action stack pinned at thumb height with 20 pt sides, 8 pt top, 12 pt bottom. Sign in with Apple is 56 pt tall at the hero's 20 pt radius. The username form is a leading column at 24 pt spacing with 20 pt margins.
- **Sheets**: the change-username sheet at `.medium` with a drag indicator, 20 pt margins, 24 pt top; the QR sheet at `.large` with an inline title and a Done button.
- **Camera**: full-bleed black preview; 72 pt shutter (60 pt core, 4 pt ring) 24 pt above the safe area; 48 pt glass circles 12 pt down and 16 pt in; a 52 pt Retake / Use photo capsule pair in review, 20 pt from the edges.
- **Reaction picker**: a `.medium` sheet from a mate's row — six preset emoji in a three-wide grid of 60 pt wash tiles, then one field that takes any emoji or a few words, then Send. One reaction per mate per drink, so it closes on send.
- **Caption strip** (camera review): a flat black band at 50% across the full width of the photo, no radius, no blur, no margin — Snapchat's band, not a system material. White `.title3` semibold, centred, 12 pt vertical and 20 pt side padding, up to three lines and 80 characters. It starts at 62% down the photo, drags vertically within it, and rides above the keyboard while you type. Empty means no band. The band is drawn into the uploaded JPEG at the same fractions, so what you typed on is what your mates see.
- **Photo viewer**: carries one footnote pill at the bottom, white on white-at-18%, saying screenshots of it come out black; on an actual screenshot it swaps to the past tense and names the owner as having been told.
- **Photo viewer**: black, status bar hidden, a 16 pt-inset header (36 pt avatar, name, "👀 View once" pill, 44 pt close circle) over the image; tap or a 120 pt drag down dismisses.

**Spacing rhythm**: 2 (caption gap, name to username), 4, 6, 8, 10, 12, 16, 20, 24 pt. 8 pt between the cells of the hero row and between a row's trailing pills; 12 pt between an avatar or glass and its text; 16 pt is the list content inset; 20 to 24 pt is the screen margin on onboarding and sheets.

**Touch targets**: every tappable control declares a 44 pt minimum (or 44 × 44 for icons) even where the paint is 28, 36 or 36 pt; a map pin's 60 pt disc is its own hit circle (past the floor, because the pin has to read on a zoomed-out map); the glass cells are 66 × 96 pt.

### Named Rules
**The Glass-Under-Title Rule.** The primary action is the glass on the disc directly under the large title, inside the scroll content. The glass is the button. It is never a floating button, never in a toolbar, never behind a "+".

**The 44-Point Rule.** Visible height may be 28, 36 or 52 pt; the hit target is never under 44 pt.

## Elevation & Depth

Flat, with tonal layering and no shadows. Depth comes from four moves: the grouped ground against a surface card; the amber wash lifting a control, a glass or an initial off the surface; a surface disc under a wash under a glass on the map pin (a wash on a card); and material blur, `regularMaterial` for the map's empty card and `systemUltraThinMaterialDark` or white at 18% over the camera and the black photo viewer. Pressed states compress in place (0.97 on the hero, 0.94 on the round cell, 0.95 on pills, 0.88 on the shutter core) rather than casting anything. A glass never gets a drop shadow; its outline is what separates it from the wash.

### Named Rules
**The No-Shadow Rule.** Nothing casts a shadow. A control that needs to read as raised gets an amber wash, a surface card, or a material, in that order of preference. The one plate in the build with a shadow is the literal-white QR code surface, which cannot use tonal separation because scanners need black on white in both schemes; it is that plate's own exception, not a vocabulary.

## Shapes

Large, continuous (superellipse) corners, true capsules, and drawn glass silhouettes. The hierarchy: hero and Sign in with Apple, the QR plate and the QR viewfinder at 20 pt (`hero`); surface cards, the field card, the map's empty card and the QR aiming frame at 16 pt (`card`); chips at 12 pt (`chip`); every pill, chip, status badge, avatar, glass disc, pin and icon button a capsule or circle. No borders except the hero disc's 2 pt ring, the camera shutter's 4 pt white ring and the QR aiming frame's 3 pt white stroke; separators are hidden on Home and left to the system in grouped lists.

The glasses are geometry in a unit box scaled to the frame, so one set of numbers serves the 119 to 149 pt hero glass and 72, 44, 32 and 22 pt. Seventeen silhouettes serve every drink (vaasje, fluitje, nonic pint, stein, chalice, tulp, bolleke, teku, tulip, wine bowl, flute, martini, tumbler, baby bottle, weizen vase, shot glass, highball), each with its own width (0.40 of the height for the fluitje up to 0.78 for the stein with its handle). The house pils is the glass Gijs drew, a slender bowl on a short stem, with a two-finger head; the separate fluitje entry left the picker on 2026-12-22 ("pils moet met dat steeltje zijn, haal fluitje maar weg") and the vaasje silhouette stays in the set unused. Glasses are drawn to scale against each other (shot 0.37, tumbler 0.57, vaasje 0.80, wine 0.83 of the tallest; Tim, 2026-12-22), all standing on one floor line. They are illustrations, not line icons (Gijs: "mooiere glazen zoals ook bij BWM"): shaded, glossy, standing on a soft shadow; only the bowl holds liquid, and stems, feet, handles and the bottle's collar are stroked decoration.

Motion belongs with the shapes it moves. `Theme.pour` (cubic-bezier 0.22, 1, 0.36, 1 over 350 ms) animates a glass's liquid level: on the disc a tapped glass fills to the brim and stays: the glass then mirrors the logged drink and empties over fifteen minutes; a second tap within a minute shakes the glass instead of logging. `Theme.spring` (response 0.42, damping 0.78) is for arrivals and departures: a new row at the top of the feed, requests resolving, the map camera framing its first pins. `Theme.quick` (ease-out 180 ms) is press scale, enable/disable fades, availability lines. Feed and pin glasses drain on a 60 s `TimelineView` tick, so the level is a state change and the liquid animates on `pour`. On the hero a pour also settles the glass (scale 1.04 and back over 300 ms, anchored at the foot), foams the head to 1.5 times for 200 ms, washes the disc in the drink's own colour and sends seven drops of it up the glass (see Drink hero). Changing drink or family is the scroll view's own paging, clipped to a circle 0.72 of the disc so the glasses slide in and out through the paper's edge and never cross the lettered ring (Tim, 2026-12-24); the chevrons, the strip and the sheet move it on a spring (response 0.28, damping 0.86). Nothing loops. Under Reduce Motion every level change, swap and insertion runs on `quick` as a crossfade, the settle, the foam and the drops do not play, programmatic page moves run on `quick`, and the hero button's sweep becomes a full-height flash; the pour itself keeps its full 2.2 s and its sound there too since 2026-12-24 (it was 0.18 s: a glass full in a blink with the camera straight over it), because a rising level is a crossfade, not the movement the setting guards against.

## Components

### Drink glass (`DrinkGlassView`, signature)
The object the whole app is built around: never an image, always drawn, so it can fill on tap and empty in fifteen minutes.
- **Anatomy, back to front:** a ground shadow (`glass-shadow`, an ellipse 70% of the glass wide and 5% high, 2 pt blur); the body as a cylinder (`glass-body`, 10% at the left wall, 3% in the middle, 12% at the right); the liquid, clipped to the silhouette, as a vertical gradient from 12% toward white at the top to 15% toward black at the bottom, with a meniscus at the surface (`liquid-meniscus`, an ellipse 4% of the height) and a 1 pt lighter ring on stout and cola; six static bubbles in beer (white 35%) and three in the flute (white 75%); a darker band in the bottom tenth of a shot or tumbler for the heavy base; on beers the head as a cloud of six humps (cream, 7% of the height, 12% on the tulip, a 6% shadow 1 pt below it) and, at a full glass only, one drip down the right of the rim; two highlight stripes (`glass-highlight`, 10% of the width on the left third, 4% at half strength near the right wall, soft-edged); the outline in label at 55% (65% on amber, copper, blond and gold, so they separate from the amber wash) at 2.4% of the height with round caps; an inner glint (`glass-glint`, 1 pt, the left half only); the stein's handle carries the body gradient under its line, the bottle's teat a soft blue-white fill. Under 50 pt the shadow, the glint and the beer bubbles are left out.
- **Level:** 0 is empty, 1 is the brim. Unlogged glasses rest at 0 (Tim: "all glasses should be empty unless filled"). A logged drink starts at 1 and drains linearly to 0 over an hour (15 minutes until 2026-12-23); the row and the pin stay until you have seen them, then two hours more.
- **Sizes:** 0.62 of the disc on the hero (119 pt on a 192 pt disc), 44 pt in the All drinks sheet and on a feed row inside a 56 pt Amber Wash disc, 32 pt on a callout row, 38 pt on a map pin.
- **Accessibility:** decorative by itself; the containing row carries the label ("Tim is having Wine, glass 60 percent").

### Drink hero (`DrinkHeroView`, signature)
One glass on a Surface disc with a 2 pt ring inside its edge (`primary` at 12%, 18% in dark; the Beer With Me reference, 2026-12-20), the drink name under it, then the family strip and the "All drinks" pill. Families run beer, wine, spirits, cocktails, shots, zero; drinks follow the catalogue order inside each.
- **Disc:** min((screen width - 32) × 0.56, 240) pt, clipped to the circle. Where a drink has its Cycles renders (`Glasses.xcassets`, `glass-<id>-000` to `-100` in steps of 20, transparent PNGs with the shadow baked in), the disc, the feed circle, the map and the sheet show those, crossfading between the two nearest fills; otherwise the drawn glass. The SceneKit glass below is switched off (`DrinkGlass3DView.enabled`). The glass on it is rendered 3D (`DrinkGlass3DView`, SceneKit, Tim: "ik wil gerenderde 3d") in a square 0.70 of the disc, the glass about 80% of that: the 2D silhouette revolved around its axis, clear physically based glass (18% opaque, roughness 0.04), the liquid at 92% (78% for clear spirits and water) with a lighter top, a cluster of flattened foam spheres on beers, a key light from the upper left (900) and a fill from the right (300) over a procedural studio sky, a baked radial ground shadow, camera at 28 degrees looking 12 degrees down. It renders only while a pour or its bubbles move. Without Metal (some CI simulators) the 2D glass stands in. Feed rows, map pins and the All drinks sheet stay 2D. Secondary chevrons at the top and bottom are 44 pt buttons that step the drink; each hides at its end of the list.
- **Paging:** two nested paging scroll views inside the disc, so UIKit arbitrates the touches: across, one page per family; inside each, one vertical page per drink. Finger left, next family; finger up, next drink. The system's own paging motion, edge bounce and no wrap; a light haptic as each page lands. The drink pages share an axis with Home's list: the inner scroll takes the drag first and hands the rest to the feed at its first or last drink. `DrinkHeroView.verticalSwipe` disables the vertical pages for a device test, which hands vertical drags back to the feed. Chevrons, strip and sheet move the pages on a spring (response 0.28, damping 0.86).
- **Family strip:** six words across the width at caption semibold, the current one in the liquid colour of the drink on the disc over a 2 pt underline in the same colour that slides between words. A tap jumps to that family, at the page it was left on.
- **Tap:** `.success` haptic and the pour sound, the glass pours full on `pour` and the camera opens; the glass then stays full, emptying with the drink over fifteen minutes. With the pour the glass settles, the head foams, the disc glows in the drink's liquid at 22% over the pour (2.2 s since 2026-12-24, a shot 1.7 s; the camera comes 0.2 s after the glass is full and the 2.8 s sound runs on under it: Tim, "het schenkgeluid mag doorgaan als camera al open is") and lets go over 600 ms, and seven drops of the liquid (4 to 7 pt, a fixed pattern) rise from the foot to just under the rim over 600 ms. A tap within a minute of a log shakes the disc instead (warning haptic, a VoiceOver announcement). While a photo uploads the disc dims to 50%.
- **Pour (drawn glass):** 2.2 s (a shot 1.7 s) on a near-linear bezier (0.4, 0.38, 0.75, 1.0): the 21 fill frames play in order, floor to rim, crossfaded linearly (a smoothstep in build 90 held each drawing and showed as steps: Tim, "je ziet echt de frames"), so the surface ellipse, head, ice and ticks are drawn right at every 5 % and blur upward in between (until 2026-12-24 the full frame was revealed under a flat mask, a straight cut through liquid drawn in perspective: Tim, "je houdt geen rekening met dat de tekening 3d is"); then over 1.8 s (ease-out) the tall-head frame fades into the normal full one, so the head sinks. The settle, the wash and the drops follow the pour (drops from 300 ms). The sheet's row pour walks the level frames in 0.5 s on the same curve.
- **Memory:** the disc comes back to the drink last picked (not last paged to), per family.
- **Accessibility:** the disc is one button ("I'm having a witbier", value "Beer, 2 of 9"), adjustable for the drinks, with "Next family" and "Previous family" actions; the strip and chevrons are hidden from VoiceOver.

### Camera cell (`RoundIconButtonStyle`)
A 56 pt Amber Wash circle with an Amber Ink camera glyph at 36% of the diameter, semibold, captioned "Photo" in secondary caption. Light haptic on tap; pressed scale 0.94. Its label says what it does: "Log a drink with a photo" using the last glass picked.

### Feed row (signature)
The story of one drink: the drawn glass at 44 pt in a 56 pt wash disc, headline name ("You" for your own), a subheadline line of relative time and, when shared, "· 📍 place" (the place truncates, the time never). On the trailing edge: the photo chip (filled "📸 View once", quiet "Seen", or nothing), reply pills (emoji and count, only when non-zero), and the cheers control (tinted "🍻 n" you can tap, quiet once cheered; a status pill on your own row, and only when there is a count). Swipe actions Block (red) and Report (Pint Amber); a context menu with quick replies first. New rows spring in at the top; a log fires `.success`, a cheers or reply fires `.light`.

### Buttons
Tactile and confident: they press down, they never glow.
- **Hero (`HeroButtonStyle`):** full width, 64 pt minimum, Pint Amber fill, Stout Ink label in the rounded title3 face, 20 pt corners. On each tap a white-at-28% highlight sweeps bottom to top over 350 ms on the pour curve and fades over 250 ms; `isBusy` holds it steady. It no longer lives on Home: it ships on the onboarding "Claim it 🍺" and "Try again", and on the change-username sheet's "Save". Disabled dims to 50 to 70% rather than recolouring.
- **Sign in with Apple:** the system button, 56 pt, clipped to the 20 pt hero radius; black in light mode, white in dark.
- **Camera (UIKit):** 72 pt shutter with a 4 pt white ring and 60 pt white core; 48 pt ultra-thin dark material circles for cancel and flip; a 52 pt capsule pair for Retake (material) and Use photo (Pint Amber, Stout Ink, headline text style). "Open Settings" on the denied state is the same amber capsule.

### Chips
Pills (`PillButtonStyle`) carry every secondary action and reaction: subheadline semibold, 14 pt horizontal padding, 36 pt visible height inside a 44 pt target, capsule, pressed 0.95.
- **Filled:** Pint Amber with Stout Ink. "📸 View once", Accept, Add when the field holds a name.
- **Tinted:** Amber Wash with Amber Ink. "🍻 n", Add a mate, Invite a mate, Add with QR, Share your link, Unblock, Open Settings (QR).
- **Quiet:** tertiary fill with secondary label. Decline, an already-cheered drink, Add on an empty field, the test sign-in.
- **State:** the same pill changes emphasis with state on `quick`; the label never changes colour independently of its background.

### Status pill (`StatusPill`)
Non-interactive: caption semibold, secondary label, 10 pt horizontal padding, 28 pt, tertiary fill capsule. "Seen", reply tallies, "🍻 n" on your own row, "n drinks logged" in the Settings header. On black (photo viewer) the same shape is white at 18% with white text.

### Avatar (`AvatarView`)
Up to two uppercase initials in rounded bold at 40% of the diameter, Amber Ink on an Amber Wash circle; a 🍺 glyph with no name. Sizes in use: 36 (blocked rows, photo viewer), 44 (mates, requests, callout rows), 56 (QR sheet), 72 (Settings header). Hidden from VoiceOver; the row carries the name. No photos of people, only of drinks.

### Map pin (signature)
A 48 pt surface disc with an Amber Wash overlay and the newest drink's glass at 30 pt, draining with the drink; a 20 pt Pint Amber count badge (12 pt rounded bold, Stout Ink) at the top-trailing corner when several mates share a place, overhanging the disc by 6 pt; the disc is its own hit circle; light haptic on tap, then a callout sheet listing everyone there with avatar, name, drink, "📍 place", time and a 32 pt glass. The pin was 36/22/18 pt until testers lost it on a map zoomed past a city ("embleempje mag wat groter", 2026-10-03); the proportions are the old ones scaled. The callout's time is the feed's own format — "just now", "9 min", "2 h", "1 d" — never the system's spelled-out "5 hrs, 50 min".

### Cards / Containers
- **Corner Style:** 16 pt continuous (`card`); inset grouped rows inherit the system radius; the map's empty card and the QR aiming frame share 16 pt.
- **Background:** Surface on Ground; `regularMaterial` when floating over the map.
- **Shadow Strategy:** none (see Elevation & Depth).
- **Border:** none.
- **Internal Padding:** 14 pt horizontal in the field card; 20 pt in the map card; 4 to 8 pt vertical inside list rows.

### Inputs / Fields
- **Style:** username, display-name and new-username fields sit in a Surface card at 16 pt, 52 pt minimum, body text, 14 pt horizontal padding, the username prefixed with a secondary "@". The Mates search is a bare field in a grouped row with a secondary magnifying glass and a trailing Add pill.
- **Focus:** system caret and keyboard; no border shift or glow.
- **Validation:** a footnote under the field switches on `quick` between a secondary hint, "Checking…" with a spinner, green "Available 🍻", red "Taken — try another.", secondary "That's you already.", and orange for an unverifiable check.

### Navigation
- **Large titles** in rounded bold via `Theme.installNavigationBarAppearance()`, inline titles in rounded semibold headline; default bar background; titles collapse on scroll.
- **Tab bar:** five items with filled SF Symbols (mug, person.2, map, trophy, gearshape), labels "Beers", "Mates", "Map", "Groups", "Settings", tinted Pint Amber.
- **Dark mode (decided 2026-09-11, Tim delegated):** kept, but lifted off system black. Ground #151517, cards #262629; every List hides the system scroll background and paints `Theme.ground`, every grouped Section paints `Theme.surface` on its rows (Menno: "heel donker" on the old pure black). Bars keep the system blur.
- **Lists:** Home is `.plain` with hidden separators, pull-to-refresh, swipe actions and context menus; Mates and Settings are `.insetGrouped`. Settings tints with Amber Ink; its Username row is a plain-styled button so the label stays primary and the value secondary.
- **Sheets and dialogs:** full-screen covers for camera and photo viewer; detented sheets for the map callout, change username and QR; system confirmation dialogs for Report, Block, Remove mate, and the double Delete account confirm.

### Eyebrow (`Eyebrow`)
The section header above groups in the Mates list: caption semibold, 0.6 pt tracking, uppercase, secondary ("ADD A MATE", "REQUESTS", "MATES"). Used only as a grouped-list section header, never as a kicker above a headline. Settings uses system `Section` headers, which iOS 17 renders in title case; both are in the build.

### Reaction picker: switching (1.0.9)
One reaction per mate per drink, but it can be changed (Tim, 25-12-2026: "ik kan niet wisselen als ik heb gereageerd, dat moet kunnen"). The tile you sent is filled accent and quiet, the footnote says "You reacted 😂. Tap another to switch.", every other tile and the custom field stay live and replace it. Cheers stays a one-off. Rules allow `update` on `replies/{uid}` in the `reaction` shape, never delete; `onReplyUpdated` mirrors the change without a push.

### Invite (1.0.9)
Growth is invites, not search (25-12-2026: 24 downloads, 23 accounts, one group). Three places hand out the same mate link (`MateLink.link`): `InviteMatesSheet` once, right after the username claim (two full glasses on the coaster, the link in a pill, a hero "Invite mates" ShareLink, a tinted "Make a group for the crew", a quiet "Later"); the Feed's empty states, where "Invite mates" is the filled pill and "Add a mate" the tinted one; and a row-shaped card above the feed while there are fewer than three mates ("One mate hears you · A round needs a crew"). Groups under three members say "Just you so far" / "Just the two of you" in the row and in the detail's eyebrow, with the invite as the filled pill; a group you just created opens its detail at once. Phone-number matching was considered and dropped: nobody in PubDates has a phone number.

### Share card (1.0.9, `DrinkShareCard`)
Your drink as a 1080 x 1920 image (360 x 640 pt at 3x via `ImageRenderer`) for a story or a group chat: the PUBDATES badge, the coaster with the full glass, "<name> is having <pushPhrase>" in rounded heavy 30 pt, place and time in 17 pt, and the mate link on an accent capsule. Fixed point sizes: it is an image, not a screen. Opened from the share pill or the context menu on your own feed row; `ShareCardSheet` shows the render and one hero "Share" ShareLink.

### Photo viewer
Black, status bar hidden. Header: 36 pt avatar, headline name in white, "👀 View once" in a white-18% capsule, a 44 pt white-18% close circle. The image and its chrome dim to 50% as a drag runs on; release past 120 pt dismisses, otherwise it snaps back. A screenshot fires a receipt to the owner.

## Do's and Don'ts

### Do:
- **Do** use `Theme.accent` only for fills and `Theme.accentInk` for any amber text or glyph on a light background (the Fill-Or-Ink Rule).
- **Do** draw every drink with `DrinkGlassView` empty when unlogged, full when just logged, and `fillLevel(now:)` while it drains; never a static icon or emoji in its place.
- **Do** keep colour beyond amber inside the glasses; chrome is amber, ink and system neutrals.
- **Do** bind every font to a text style (`Theme.displayLarge`, `.headline`, `.subheadline`, `.caption`) or a `@ScaledMetric`, and let rows re-stack vertically at accessibility sizes.
- **Do** give every tappable control a 44 pt minimum target and a VoiceOver label that says what happens ("I'm having a glass of wine", "Log a drink with a photo", "View photo once").
- **Do** animate a glass level with `Theme.pour`, arrivals with `Theme.spring`, state with `Theme.quick`, and drain on the 60 s timeline; branch on Reduce Motion to `quick`.
- **Do** keep copy short and warm: "beer" is the brand noun (app name, Beers tab), "drink" is the logged thing when the kind matters ("log a drink", "n drinks logged", "Report this drink"), "mates", "cheers", "view once"; emoji inside labels beside words.

### Don't:
- **Don't** put Pint Amber text on white or on the amber wash; it fails contrast at 2.3:1.
- **Don't** add shadows, borders or gradients to lift a control; use a wash, a surface card or a material.
- **Don't** introduce a second chrome accent or use system blue; destructive stays system red, availability uses system green and orange, and nothing else gets a colour outside a glass.
- **Don't** reshuffle the catalogue or promote a favourite by position; the disc comes back to your last pick where it stands.
- **Don't** use a photo of a person anywhere; avatars are initials on amber.
- **Don't** put a repeating animation in a glass; bubbles are static, the drain ticks once a minute.
- **Don't** use "post", "like", "followers" or "friends" in the UI; the words are drink, log, cheers, mates.
- **Don't** float the primary action or hide it in a toolbar; the glass on the disc lives under the large title.
- **Don't** use the Eyebrow as a kicker above a title or outside a list section header.

<!-- Not canonized: the app icon is a generated placeholder (two pints on amber) and is not part of this system; the map pin, its callout sheet and the change-username sheet have no simulator capture yet, so their values above are from code; the review screenshots predate the picker's scrollTransition fade and the camera caption's baseline fix, which are recorded from code; the QR plate's drop shadow is the one shadow in the build and is left as that plate's exception rather than a vocabulary; Settings' title-case system section headers and Mates' uppercase Eyebrow are both in the build and the split is left open rather than recorded as a rule; Amber Ink on Amber Wash is recorded at its measured 4.6:1 with the thin headroom stated, not rounded up. -->

## Drink pushes: one per drinker (1.0.10)

The server keeps one live drink per person and deletes the older ones when they log again, but every log pushed every mate, and the pushes stacked: three rounds in an evening left three "Gijs is having a pils" on the lock screen, two of them pointing at drinks that no longer existed. Cheers or On my way on those wrote nowhere and said nothing (Tim, 2026-12-31: "als je meerdere open hebt van iemand, meerdere updates, dan gaat er wat fout").

- Every drink push carries `apns-collapse-id` and `thread-id` `beer-<ownerUid>` (also on the FCM path): a newer round replaces the older notification instead of joining it.
- The push data names the drinker (`ownerUid`, `ownerName`) next to `beerId`. A notification action looks up that person's live drinks first (`FirebaseBeerService.liveBeers`), then `ReactionTarget.resolve`: the named drink when still live, else their newest, else `.gone`.
- `.gone` posts a local notification, "<name>'s drink is gone · Too late for that one. You'll hear about the next.", because the tap came from the lock screen and the app may never come forward. Pushes from before 1.0.10 carry no owner and write blind, as they did.
