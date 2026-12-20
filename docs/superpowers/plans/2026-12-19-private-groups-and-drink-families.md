# Private groups, and drinks in families (2026-12-19)

Source: Tim's voice memo to himself on WhatsApp, 2026-12-19 17:39, transcribed
locally (faster-whisper medium, Dutch). Lightly cleaned, nothing added:

> Als je als nieuwe gebruiker PubDates gaat gebruiken, dan zie je ook de andere
> groepen die zijn aangemaakt door andere personen en dat is misschien iets te
> persoonlijk. Dus misschien moet je inzetten dat je alleen een groep kan zien
> als je daarvoor wordt uitgenodigd of als je de groep zelf hebt gemaakt.
>
> Daarnaast moet je misschien doen dat je gewoon verschillende categorieën drank
> hebt. Dus bier, wijn, sterk, cocktails, shots, noem maar op. En dat je vanuit
> daar omhoog en omlaag kan swipen naar andere versies van die drank. Dus
> witbier, blond bier, noem maar op. Ook van wijn kan je naar witte wijn, rode
> wijn, oranje wijn, et cetera. En shots kan je van sambuca naar tequila naar
> vodka, noem maar op. Zoals bij Beer With Me dat ook gebeurt.
>
> En misschien moet dan het openingsscherm ook zijn dat je een grote ronde
> afbeelding hebt van een glas. Begin bij bier. Vanaf dat glas kan je omhoog of
> omlaag swipen naar verschillende soorten bier. Als je naar rechts swipet ga je
> naar wijn, nog een keer naar sterk, nog een keer naar stout, nog een keer naar
> shots. En bij elke soort drank ga je omhoog of omlaag naar andere versies van
> die soort drank.

Two separate releases. The first is small and fixes a privacy gap, so it goes
first and on its own.

## Release 1: private groups (1.0.5)

### What is wrong today

- `FirebaseGroupService.observeGroups` listens to the top-level `groups`
  collection (top 200 by `todayCount`) and merges in the `users/{uid}/groups`
  mirror only to flag `isMine`. The Groups tab then shows "Tonight's round"
  across every group in the app. A brand-new account sees strangers' group
  names, member counts and who is out.
- Tapping such a row opens the detail sheet with the members list (usernames
  and display names of people who are not your mates) and a Join button.
- `firestore.rules` allows any signed-in user to read `groups/{id}` and
  `groups/{id}/members/{uid}`. Notes are already members-only.
- Joining already goes through the `joinGroup` callable with the code; the app
  never reads a group by code itself. Rules can close without touching the join flow.

### Decisions

- A group is visible only to its members. No discovery, no global round.
- "Tonight's round" ranks my groups against each other. Same sort, same rank
  badge; `LeaderboardViewModel.others` goes away.
- The app reads my groups from the mirror, then one query per chunk of 30 ids:
  `groups where documentID in [...]` as a live listener. Nobody is in more than
  a few groups, so this is one listener in practice and keeps the live counts
  that `countDrinkForGroups` writes on the group doc.
- Rules: `groups/{id}` and `groups/{id}/members/{uid}` readable only when
  `exists(groups/{id}/members/{me})`. Writes stay server-only.
- Rollout order matters. The new rules break the all-groups listener in 1.0.3
  and 1.0.4 ("Couldn't load the groups."). So: ship 1.0.5, wait for approval,
  then deploy the rules and raise `config/app.minBuild` to the 1.0.5 build in
  the same minute. The forced-update screen takes care of the stragglers.
- Copy for What's new: "Groups are now private. You only see the groups you are in."

### Steps

1. BeerKit: `LeaderboardViewModel` drops `others`; `ranked`/`mine` stay.
   Tests in `GroupsTests.swift`: ranking with only my groups, rank numbering.
2. App: `observeGroups` rewritten around the mirror plus the `in` query
   (chunked, 30 per query). `isMine` is always true for what comes back; keep
   the field so the detail sheet code paths stay.
3. `GroupsView`: remove the strangers' paths that are now unreachable from the
   list (join section stays for a group opened from an invite link, if that
   path exists; check `join.html` and the URL handler first). Empty state text
   stays as is.
4. Rules + emulator test (`functions/test/emu/rules.test.ts`): member reads
   group and members; non-member is refused on both; notes unchanged.
5. Rig: `tools/rig/seed.mjs` already has "De Rivalen" with only Joost in it.
   The UI test asserts the seeded account does not see that row and snaps the
   Groups tab. Screenshot to Tim.
6. `ios-build` green, TestFlight build to Mates, Tim checks on device, then
   1.0.5 to App Review with notes that say groups became members-only.
7. After READY_FOR_SALE: `tools/deploy.sh --no-gates` (rules), then
   `minBuild` to the 1.0.5 build number. Verify in the console that the Groups
   tab on Tim's phone still loads.

### Definition of done

- Emulator rules test: non-member `get` on `groups/{id}` fails, member passes
  (two assertions, both in the run log).
- Emulator rules test: non-member `get` on `groups/{id}/members/{uid}` fails.
- BeerKit tests green (count reported).
- Rig screenshot of the Groups tab for the seeded account shows "De Kroeg" and
  not "De Rivalen".
- A fresh account in the rig (the walkthrough test) shows the groups empty
  state, no rows.
- `minBuild` in `config/app` equals the 1.0.5 build number, checked by a read
  after the write.
- Store listing doc and STATE.md carry the 1.0.5 entry.

### Edge cases

- A member of more than 30 groups: chunking covers it; one test with 31 ids.
- A group deleted while I am in it (last member left): the mirror doc goes with
  the leave transaction, so no dangling id. A stale mirror from before that
  logic would produce an id with no doc; the `in` query simply returns nothing
  for it, so no crash. Keep the old guard that drops summaries without a name.
- The review mate has no groups: the reviewer sees the empty state, which the
  review notes should say.

## Release 2: drinks in families (1.0.6)

### Decisions

- Two levels. A **family** is the horizontal axis: beer, wine, spirits,
  cocktails, shots, zero. A **drink** is the vertical axis inside a family.
  Tim named stout as a horizontal stop; it sits inside beer here, because the
  families are the thing you swipe between and stout is a beer. Easy to move
  if he disagrees.
- Starting catalogue (Tim edits this list; nothing is final):
  - beer: pils, witbier, blond, tripel, IPA, stout, pint, stein
  - wine: red, white, rosé, orange, bubbles
  - spirits: whisky, rum, gin, jenever, cognac
  - cocktails: cocktail, aperol spritz, gin tonic, mojito, margarita
  - shots: shot, tequila, sambuca, vodka, jägermeister
  - zero: baby milk, water, cola
- Wire format stays backwards compatible, so no forced update. The `drink`
  field keeps its ten pinned values and now means "which glass shape and
  colour family". A new `variant` field carries the exact drink id. Old apps
  read `drink` and fall back to pils on anything unknown (checked in
  `FirebaseBeerService`), so a 1.0.4 phone shows a sensible glass for a
  witbier logged from 1.0.6. New apps read `variant` first.
- Every drink maps to a glass shape. Reuse the ten existing shapes and add
  three: weizen (witbier), shot glass, highball (gin tonic, mojito, cola).
  Rosé is the wine glass in pink, IPA is the pint in amber, tripel is the
  special-beer chalice. Geometry checked with `tools/glassdraw.py` at 72 and 44
  pt like baby milk was.
- The hero on Home: one big glass on the amber disc (the `feed-glass-disc`
  token, larger), family name and drink name under it, dots for the family
  position. Swipe left/right pages families, swipe up/down inside the disc
  changes the drink, tap pours and opens the camera exactly as the row does
  now. Starts on the last drink you logged (per family, `AppStorage`).
- The row does not vanish: a small "All drinks" button under the hero opens a
  sheet with every family as a section. That is the VoiceOver path, the
  discoverability path, and the fallback if the swipe fights the feed scroll.
- Pushes say the drink: "Tim is having a witbier", "a glass of rosé", "a shot
  of tequila". `functions/src/pushes.ts` gets the phrase table keyed by variant
  with the old `drink` table as fallback.
- Rules: `variant` optional, must be in the pinned list (same shape as the
  `drink` enum check). The list lives in one place in `functions/src` and is
  mirrored into the rules by hand; a unit test compares both lists.
- Guideline 1.4.3 stays as it is: nothing counts or ranks how much anyone
  drank, the catalogue only names what is in the glass. Age rating unchanged.

### Steps

1. BeerKit: `DrinkFamily`, `Drink` (id, family, label, pushPhrase, shape,
   liquid colour token) and `DrinkCatalog` with the lists above. `Beer` gets
   `variant: Drink?` with `drink` kept. ModelTests: every drink has a label,
   phrase, shape and family; ids round-trip; the catalogue has no duplicates.
2. Glass drawing: three new shapes in `DrinkGlass.swift`, liquid tokens in
   `DESIGN.md`, geometry check with `tools/glassdraw.py`.
3. Hero: `DrinkHeroView` (paging families, vertical drink swipe, pour, tap).
   Keep `home.log` on the hero button and `home.drink.<variant>` identifiers
   in the sheet so the screenshot test still works. Gesture rule: the hero
   claims vertical drags only inside its own frame.
4. "All drinks" sheet.
5. Feed rows, Map pins and labels, reactions sheet copy read the variant.
6. Backend: rules enum, pushes table, `reviewMate` drink stays a pint, emulator
   tests for the rules and the push text.
7. Rig seed: Mila gets a shot of tequila (it is in her name), Joost's wine
   becomes red wine. UI test snaps the hero in three families.
8. TestFlight to Tim first. The swipe feel cannot be judged from the rig, so
   expect one fix round on device (batch the fixes per build).
9. Store: new screenshots (`tools/store-shots.py`), description bullet on
   drinks, What's new.

### Definition of done

- ModelTests: one test per invariant listed in step 1, all green.
- The rules enum, the functions list and `DrinkCatalog` hold the same ids:
  a test prints the three counts and they are equal.
- Emulator push test: a beer doc with `variant: witbier` produces a push body
  containing "witbier".
- Rig screenshots: hero in beer, wine and shots; the All drinks sheet; a feed
  row with a tequila glass.
- A 1.0.4 build (TestFlight, still installed) shows a witbier logged from
  1.0.6 as a pils glass with no error. Checked on Tim's phone.
- Tim has swiped the hero on device and said the gesture does not fight the
  feed.
- BeerKit, functions and emulator suites green, counts in STATE.md.

### Edge cases

- Vertical swipe inside the hero vs scrolling the feed: if it fights, the
  hero gets a fixed-height frame and the feed starts below it, and the sheet
  is the way to browse.
- Reduce Motion: paging without the pour animation, same as today.
- Dynamic Type at accessibility sizes: labels under the hero wrap to two
  lines; the sheet is the complete alternative.
- Someone on 1.0.6 picks a drink whose shape is new (shot glass): `drink` is
  written as the closest old value (whisky) so 1.0.4 draws something sane.

## Tim's answers (2026-12-19)

Tim: "ga, stout bij bier, babymelk naar zero, rij mag weg".

- Stout is a beer, not a family of its own.
- Baby milk moves into the zero family with water and cola.
- The horizontal row goes. The hero replaces it; the All drinks sheet stays as
  the list fallback.
- The starting catalogue stands until Tim edits it.

## Progress (2026-12-19 evening)

- Release 1 built and on TestFlight as build 46 (Mates). It was never created as
  a store version: Tim asked for the newest version to be finished, so the
  store goes straight to 1.0.6, which carries both changes. The rollout order
  from Release 1 still applies to 1.0.6: approval, then delete RULES_HOLD,
  deploy rules, raise minBuild to the 1.0.6 build.
- Release 2 built (commits b6a2f32, 4346b32): catalogue, hero, sheet, rules,
  pushes, rig. Impeccable critique of the first hero scored 26/40; the polish
  round applied every P1 to P3 and kept the vertical swipe (Tim's call) behind
  `DrinkHeroView.verticalSwipe`. Tim's additions: portrait-only photos, more
  motion on the hero. Builds 47 and 48 are on TestFlight for the Internal group.
- Open for 1.0.6: Tim's device test of the swipe against the feed scroll; store
  screenshots from the polished rig; the ASC version with build 48.

## Ideas parked from Gijs (2026-12-20, Tim agreed: "Goeie!", "Helemaal mee eens")

- Personal stats: how many places, continents, cities, at what times, how many in
  total, which kinds. Tension with product principle 4 (no personal numbers to
  chase) and with App Store guideline 1.4.3 (nothing that rewards how much you
  drink): shape it as places and kinds, not counts of drinks. A 1.0.7 topic.
- "Laten we hem echt perfectioneren dat men hem liever gebruikt dan Beer With
  Me": the glasses must read like the BWM reference (bright golden beer, thick
  white head, crisp highlights), both empty and full.
