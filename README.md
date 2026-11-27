# QuickMacros

A World of Warcraft Forever addon that makes character-specific macros in a couple of clicks, so you don't have to type macro conditionals yourself.

## Usage

Type `/qm` to open the window.

1. **Pick a spell** on the left. It lists your spellbook, with a search box. Ranks collapse into one entry, because `/cast` uses your best rank.
2. **Pick a template.** It suggests one automatically: Heal for helpful spells, Attack for damage spells.
3. **Check the preview.** You can edit the name or the macro text before saving.
4. Click **Create macro**, or **Create & put on cursor** to save it and pick it up so your next click on an action bar slot places it.

Macros are saved under your **character-specific** macros, with the question-mark icon so `#showtooltip` shows the spell's own icon and cooldown. If a macro with that name already exists, the button changes to **Update macro**.

## Templates

| Template | Macro |
|---|---|
| **Heal / help** | `#showtooltip`<br>`/cast [@mouseover, help, nodead] [help, nodead] [@player] Chain Heal` |
| **Attack** | `#showtooltip`<br>`/cast Flame Shock`<br>`/startattack` |
| **Mouseover attack** | `#showtooltip`<br>`/cast [@mouseover, harm, nodead] [] Flame Shock`<br>`/startattack` |
| **Interrupt** | `#showtooltip`<br>`/stopcasting`<br>`/cast Earth Shock` |
| **Self cast** | `#showtooltip`<br>`/cast [@player] Lightning Shield` |
| **Plain** | `#showtooltip`<br>`/cast Ghost Wolf` |

## Commands

| Command | What it does |
|---|---|
| `/qm` | Open or close the window |
| `/qm <template> <spell>` | Make one straight from chat, e.g. `/qm heal Chain Heal` or `/qm attack Flame Shock` |

Template names for the chat command: `heal`, `attack`, `mouseattack`, `interrupt`, `self`, `plain`.

## Notes

- Macros can't be created or changed in combat.
- Character macro slots are limited; the window shows how many you've used. The **Open /macro** button opens the game's macro window if you need to delete some.

## Install

Copy the `QuickMacros` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then fully restart the game.
