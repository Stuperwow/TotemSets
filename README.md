# TotemSets

A World of Warcraft Forever addon for shamans. The default totem bar only shows one totem set at a time. TotemSets shows all three at once, one row per set:

```
[Call of the Elements]  [Earth] [Fire] [Water] [Air]  [Totemic Recall]
[Call of the Ancestors] [Earth] [Fire] [Water] [Air]
[Call of the Spirits]   [Earth] [Fire] [Water] [Air]
```

## Usage

- **Left-click a Call button** to drop all four totems in that row.
- **Left-click a totem** to drop just that one.
- **Right-click a totem** to pick a different totem of that element for that set (out of combat). This changes the game's own totem bar, so the Call spells drop exactly what you see.
- Each button has a colored frame like the default bar: red for the Call spells, green Earth, orange Fire, blue Water, purple Air, and gold on the totem that's currently picked in the right-click menu.
- Rows only appear for Call spells you've learned. Empty slots show a faded question mark.
- To move the bar, hold left-click on the blue strip on its left edge and drag, or type `/tsets move` and drag the bar from anywhere.

## Commands

| Command | What it does |
|---|---|
| `/tsets` | Show or hide the bar |
| `/tsets move` | Turn the whole bar into a drag handle; type it again when done |
| `/tsets lock` | Lock or unlock moving |
| `/tsets scale <0.5-2.5>` | Resize the bar |
| `/tsets reset` | Put it back at the default spot and size |
| `/tsets all` | Also show rows for sets you haven't learned yet |

`/totemsets` works too.

## Notes

- Only loads on shamans.
- The bar can't be moved, shown or hidden during combat (a game restriction). Changes made in combat apply as soon as combat ends.
- You can turn off the default "Totem Bar" in Edit Mode if you don't want both.

## Install

Copy the `TotemSets` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then fully restart the game.
