QuestBang - WoW Forever
https://github.com/DiegoLSdev/QuestBang

WHAT IT DOES
Puts a yellow "!" to the left of the health bar on the mobs you need
for your quests, so you know which ones to go for: on the nameplates
and on the target frame. It works on its own, no quest addon needed.
Nothing else on the bars changes (Blizzard frames and nameplates,
BetterBlizzFrames / BetterBlizzPlates, Platynator).

It knows which mobs to mark from:
  - Its own quest database (by NPC id, any language): mobs to kill
    and mobs that drop quest items, from pfQuest (MIT, see
    LICENSE-DATA.txt).
  - Your manual list: /qb add with the mob targeted.
  - Questie (optional): kill-objective mobs and mobs that drop
    quest items.
  - What it learns from your kills and loot: a mob whose kill or loot
    made an objective go up is remembered (item drops too).
  - Your quest log: kill-objective mobs, English and Spanish plurals
    included ("Winterfall Pathfinders", "Rastreadores ...").
  - The game's own tooltip quest lines.
The "!" disappears once that objective is done.

INSTALLATION
Extract the zip into _forever_\Interface\AddOns\ so that you get:
  _forever_\Interface\AddOns\QuestBang\QuestBang.toc

COMMANDS
/qb                 help and status
/qb on | off        enable or disable
/qb add | remove    add or remove the targeted mob from the list
/qb list | clear    show or empty the manual list
/qb size N          icon size (default 18)
/qb x N | y N       move the icon (default x=-2, y=0)
/qb show nameplate|target|both   where the "!" goes (default: both)
/qb tx N | ty N     move the "!" on the target frame
/qb questie on|off  use Questie's data or not
/qb test            show the "!" on every mob to position it
/qb why             why the targeted mob has (or hasn't) the "!"
/qb quests          objectives QuestBang reads from your quest log
/qb learned [clear] mobs learned from your kills and loot
/qb errors [clear]  errors QuestBang has caught (to report them)
/qb reset           default position and size

If QuestBang ever fails, the game keeps working and you get one chat
line starting with "QuestBang: error". /qb errors shows the details.

In-game messages are in English, or in Spanish on esES / esMX clients.

MIT License (c) DLS
