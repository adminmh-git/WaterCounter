# Water Counter

A tiny WoW: Forever addon that counts how much water your mage has conjured, since the day you
installed it. It counts per character and for the whole account. Conjured food is counted on the
side.

## Where you see it

- **Tooltip.** Hover conjured water or the Conjure Water spell, for example on your action bar:

  ```
  Water conjured: 12,340  (+240 this session)
  All characters: 15,000
  ```

  Food and Conjure Food show the food count the same way. On a character that doesn't conjure, the
  tooltip shows the account total.
- **Milestones.** Every 1,000 water you get a line in chat, for example "5,000 water conjured on
  Tilly!".
- **`/water`** shows this character's totals, this session, and the account total.

## Commands

| Command | What it does |
| --- | --- |
| `/water` | your totals, this session and the account total |
| `/water all` | every character on the account, most water first |
| `/water ranks` | this character's count per water and food rank |
| `/water tooltip` | tooltip line on or off |
| `/water milestone <number\|off>` | a chat line every N water (default 1,000) |
| `/water reset` | set this character back to 0 (type it twice to confirm) |

`/watercounter` works as well.

## How it counts

After every bag change the addon compares your bags with the bags before it. Conjured water or food
that appeared is added to your count. It needs no cast data, so it also counts in combat, where WoW
Forever hides spell IDs.

Water that could have come from someone else counts only if one of your own Conjure Water casts
vouches for it:

- water traded to you by another mage
- water taken out of the bank
- the bags loading during the first seconds after login or `/reload`

Conjuring with a trade window open still counts, for example with Water Dispenser's conjure
buttons.

The water and food items come from Water Dispenser's Forever list (ranks 1 to 8, including Mountain
Spring Water). If Blizzard adds a new water, the addon learns it the first time your Conjure Water
cast makes it, and tells you so in chat.

The count starts at 0 when you install the addon. The game keeps no history of conjured water, so
older water can't be counted.

## Install

Unpack the zip into `World of Warcraft\_forever_\Interface\AddOns\`. Restart the game: WoW only
finds new addon folders on start.

Saved data: `WTF\Account\<account>\SavedVariables\WaterCounter.lua` (one file for all characters).

## Development

```
pip install lupa luaparser
python -I tests/test.py        # syntax check + 2 runs against a WoW API mock
python -I install.py           # zip to dist/, install into the AddOns folder
python -I install.py --release # same, plus a GitHub release with the zip and release.json
```

## License

GPL-3.0, see LICENSE.
