# MAW Battle Map (test build)

A map-control battle against an AI in the **Control Center** (Enroth, `sci-fi.blv`).
You and the AI buy monsters with gold, the monsters fight on their own, and
holding more of the map earns more gold.

## Install

Download these two files and put them in your game's `Scripts\General` folder:

- `Scripts/General/zzzzzzzMaw_BattleMap.lua`
- `Scripts/General/zzzzzzzMaw_BattleMapUI.lua`

To remove it, delete the two files.

## How to play

- Go to the Control Center and click the computer terminal ("Battle Console"),
  or press **B** anywhere on that map, then **[Start battle]**.
- Your base is 9 Malevolent Boulders around where you stand, and Flag 1 drops at
  your feet. A flag is a spawn point you can carry or drop. Make more with **[New flag]**.
- Starting values: your party is worth 15 C-tier monsters at party level. The AI
  is worth the map's own monsters at half their price. Both sides get enough
  gold for 15 level-10 monsters, and the poorer side is topped up to match. Both
  sides' gold then turns into random monsters costing 2% of the total value each.
- **Income:** every 10 s each side earns gold for the share of the floor it
  controls (closest unit, within firing range), plus 10% interest on its gold.
- **The AI** buys a random monster every 15 s, and when one of your monsters
  dies near your units it spawns one there. The more of the map it holds, the
  less it spends.
- **Teams:** each battle, one side gets Unicorn, Acidic Ooze, Specter, Sapphire Ooze
  and Queen Medusa, the other Medusa Enchantress, Terror, Sylph, Juggernaut and
  Fire Spirit (picked at random). The ten form a ring where each has the edge over
  the next: Unicorn > Medusa Enchantress > Acidic Ooze > Terror > Specter > Sylph >
  Sapphire Ooze > Juggernaut > Queen Medusa > Fire Spirit > Unicorn. Each side has
  its own colours, so you can tell them apart, and no monster turns grey.
- Monsters with no ranged attack get 1.25× HP.
- When battle monsters hit each other, only the resistance of the attack's element
  counts (MAW otherwise applies physical resistance on top).
- Your monsters are friendly and have a small collision size so you can squeeze past.
- **Win:** hold 99% of the map, or kill every AI monster while the AI can't
  afford a new one. **Lose:** all your boulders fall.
- **If your party dies**, you go to the temple as usual and are sent straight
  back to your base with your battle gold.

## Panel (B or the terminal)

- **Buy:** monster (or Random), tier, level, count, spawn point (flags, party,
  random, near a random enemy, or a neutral area). The cost line warns when a
  monster belongs to the AI's set or would show grey.
- **Auto-spawn:** on by default. It buys a random monster for 75% of your gold
  every 10 s at the party. You can change the interval, budget and spawn point.
- **AI income %:** difficulty, 0 to 500% (default 100%).
- **[Surrender]** ends the battle.

## What it changes outside a battle

- **Monster stats:** HP, damage and level go through the battle map's code in
  every game, but they come out unchanged unless a monster belongs to a battle.
- **In the Control Center:** B opens the panel, and the terminal's hint reads
  "Battle Console". The terminal still does whatever it did originally.
- **After you run a battle on a save:**
  - The Control Center's own monsters give no XP or loot.
  - The map stays marked cleared, so there's no MAW clear reward for it afterwards.
  - Your real gold is set aside during a battle and given back when it ends or you leave the map.
- No XP or loot is gained while a battle runs.
- Not tested in multiplayer.

## Known issues

- It's a test build: the game has crashed a couple of times around party wipes
  during a battle. The death handling has been changed since, but that fix is
  not confirmed yet. Save before starting a battle.
