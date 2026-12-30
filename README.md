# CastleGPS

A location-based game where you build a castle on the real map and keep its walls standing by walking them. See [docs/concept.md](docs/concept.md) for the full concept.

## Prototype step 1: walls you walk

- Shows an OpenStreetMap map with your live GPS position.
- **Place castle here** puts your castle where you stand.
- **Draw wall** records your walk. Walk a loop of at least 150 m around the castle and return to where you started; the loop becomes the wall, split into ~25 m segments.
- Walking within 15 m of a segment strengthens it (colored red → yellow → green). Walls lose strength every hour nobody walks them; when every segment reaches zero, the castle becomes a ruin and you can place a new one.
- Tracking keeps running with the screen off (Android foreground service with a notification).
- **Simulate** (debug): long-press the map to walk there in a straight line, for testing without walking. Press at each corner of your loop.

## Prototype step 2: regions, soldiers, sieges, hunting, restaurants

- **New region here** places a castle. Walk 25 m away, then walk a loop around it. When the wall closes you choose the region's type: **Farming** makes food, and **Military** trains soldiers (10 food each, plus food upkeep). You can build several regions, each at least 80 m apart, and change a region's type from its button. Bigger loops make more, and weak walls slow production down.
- **Garrison** soldiers defend your walls. **Escort** soldiers walk with you and fight in hunts. Move soldiers between them in the region panel.
- **Sieges:** 15 minutes after your first wall is built, and every 6 hours after that, a monster marches on the weakest wall segment across all your regions. Wall strength plus 5 per garrison soldier must beat its attack. If it breaks through, that segment drops to zero, half the garrison falls and some food is stolen.
- **Hunting:** monsters roam within a few hundred meters. Walk within 40 m and tap one to fight. Your strength is 22 plus 6 per escort, with some luck. Wins give monster parts; 3 parts fortify a region's walls by +30.
- **Restaurants:** real restaurants and cafes from OpenStreetMap (via the Overpass API) show as taverns. Walk into one for +15 food and 1.5x production for an hour. Each place can be collected again after 2 hours.
- In Simulate mode, **+1 h** skips time forward and **Siege now** starts a siege right away.

Tuning numbers live in `WallRules` (`lib/game/castle.dart`), `EconomyRules` (`lib/game/economy.dart`) and `CombatRules` (`lib/game/combat.dart`) and `BonusRules` (`lib/game/bonus.dart`).

## Gothic look, quests and treasure

- The map is drawn by the app itself: `lib/map/` loads OpenStreetMap data as vector tiles from [OpenFreeMap](https://openfreemap.org) and paints an ink-and-vellum map of slate roofs, spires and dark pines instead of a street map. Where OpenStreetMap has a house number but no building, it draws a small house there.
- **Quests** lead a new player through hunting, building, walking a wall and defending it. The card at the top shows the way, the distance and the reward (`lib/game/quests.dart`).
- **Treasure chests** lie on nearby streets. Walk within 25 m to open one.
- The first monster is a weak goblin close by. Monsters and chests are placed on walkable streets where the map knows them.
- Crowded restaurants are thinned out to one tavern per 90 m.
- Text is in Traditional Chinese on phones set to Chinese, and English otherwise.
- **Simulate** is the walking-person button.

Art credits are in [assets/README.md](assets/README.md).

## Run it

Requires the [Flutter SDK](https://docs.flutter.dev/get-started/install) and an Android phone with USB debugging on.

```sh
flutter pub get
flutter test        # game logic tests
flutter run         # install on the connected phone
```

No computer? Every push builds an installable APK. Open the latest **Android APK** run in the repo's Actions tab (signed in to GitHub) and download the `.apk` under Artifacts.

Map data comes from OpenFreeMap's free public server. A public release should host its own tiles (Protomaps, see the concept doc).

## License

[GNU Affero General Public License v3.0](LICENSE).
