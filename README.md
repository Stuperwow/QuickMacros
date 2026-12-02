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

## Heal options: skip totems and NPCs

With the **Heal / help** template picked, two checkboxes appear under it:

- **Mouseover: group only** heals only the party or raid member under your mouse. Totems, friendly NPCs and strangers are skipped, and the heal falls through to your target or yourself.
- **Target: group only** heals your target only if they're in your party or raid, otherwise it heals you. Leave it off if you still want to heal a stranger or NPC you've deliberately targeted.

With both ticked you get:

```
#showtooltip
/cast [@mouseover, help, nodead, raid] [help, nodead, raid] [@player] Chain Heal
```

The game has no macro check for "is a player". The closest is `raid`, which is true for anyone in your party or raid and for their pets. So group members' pets can still be healed, and when you're solo the macro just heals your target or you.

Your choice is remembered, and `/qm heal <spell>` uses it too.

## Warriors: stance dancing

On a warrior you also get:

- **Stance swap** template, picked automatically for abilities that need a stance. If you're in the right stance it casts the ability; if not, it switches you into the right stance, and pressing it again casts it. (WoW needs two presses to swap stance and use an ability.)
  ```
  #showtooltip Overpower
  /cast [stance:1] Overpower; Battle Stance
  /startattack
  ```
  QuickMacros knows which stance each ability needs: Overpower, Charge and Thunder Clap need Battle; Taunt, Revenge and Shield Wall need Defensive; Intercept, Whirlwind and Pummel need Berserker; Execute and Hamstring work in Battle or Berserker; Rend and Shield Bash in Battle or Defensive. The **Use in** checkboxes show it and can be changed. The macro swaps to the **first** ticked stance, so for Execute, untick Battle to make it swap to Berserker instead.
- **Ready-made combos** at the top of the spell list:
  - **Charge / Intercept**: Charge in Battle Stance, Intercept in Berserker, and Defensive swaps to Battle.
    `/cast [stance:1] Charge; [stance:3] Intercept; Battle Stance`
  - **Shield Bash / Pummel**: Pummel in Berserker, Shield Bash otherwise.
    `/cast [stance:3] Pummel; Shield Bash`

## Commands

| Command | What it does |
|---|---|
| `/qm` | Open or close the window |
| `/qm <template> <spell>` | Make one straight from chat, e.g. `/qm heal Chain Heal` or `/qm attack Flame Shock` |

Template names for the chat command: `heal`, `attack`, `mouseattack`, `interrupt`, `self`, `plain`, and on warriors `stance` (e.g. `/qm stance Overpower`).

## Notes

- Macros can't be created or changed in combat.
- Character macro slots are limited by the game (30 on current clients); the window shows how many you've used. The **Open /macro** button opens the game's macro window if you need to delete some.

## Install

Copy the `QuickMacros` folder into `World of Warcraft\_forever_\Interface\AddOns\`, then fully restart the game.
