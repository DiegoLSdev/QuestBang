# Changelog

All QuestBang versions. Each version's text is used as the GitHub Release notes.

## [Unreleased]

## [1.2.0] - 2026-12-03

- **Choose where the "!" goes**: `/qb show nameplate` (default), `/qb show target` (on the target frame, left of its health bar) or `/qb show both`. Spanish words work too: `placa`, `objetivo`, `ambos`.
- `/qb tx N` / `/qb ty N` move the "!" on the target frame on its own; `/qb reset` also resets them.
- The "!" on the target frame goes away when the target dies.
- Game tooltip quest lines: an objective with no "completed" flag is read from its "3/10" or "45%" (numbers, so any language).
- If you also turn on BetterBlizzFrames' own quest indicator, you will see its icon on the target frame too: turn one of them off.

## [1.1.0] - 2026-12-03

- **Polestar support**: mobs that drop quest items are now marked when Polestar's quest database is active (e.g. *Sea Spray* for *Fuel for the Zapping*, *Deep Strider* / *Zapped Deep Strider* for *Zapped Giants*). It goes by NPC id, so it works the same in English and Spanish.
- Reads the quest objective lines the game itself adds to unit tooltips, by line type (any language).
- A mob that turns into another one is checked again right away.
- **Error handling**: everything runs protected. An error never breaks the game or other addons; it is told once in chat as `QuestBang: error ...` and kept for `/qb errors` (with where it happened). After many errors QuestBang pauses itself until `/reload`.
- New commands: `/qb polestar on|off`, `/qb errors`, `/qb errors clear`.

## [1.0.0] - 2026-11-30

First release.

- **Yellow "!"** to the left of the health bar on the mobs you need for your quests. Nothing else on the nameplates changes. Works with Blizzard's nameplates and with Platynator.
- Detects mobs through **Questie** when installed: kill-objective mobs and mobs that drop quest items.
- Without Questie, uses the **quest log**: unfinished kill objectives.
- **Manual list**: `/qb add` / `/qb remove` with the mob targeted, `/qb list`, `/qb clear`.
- The "!" disappears once the objective is done.
- Adjustable position and size: `/qb x`, `/qb y`, `/qb size`, `/qb reset`. `/qb test` shows it on every mob to position it.
- `/qb why` explains why the targeted mob has (or hasn't) the "!".
- In-game messages in English, or in Spanish on esES / esMX clients.
