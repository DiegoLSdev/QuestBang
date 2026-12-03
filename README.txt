QuestBang - WoW Forever
https://github.com/DiegoLSdev/QuestBang

WHAT IT DOES
Puts a yellow "!" to the left of the health bar on the mobs you need
for your quests, so you know which ones to go for.
Nothing else on the nameplates changes.

It knows which mobs to mark from:
  - Your manual list: /qb add with the mob targeted.
  - Questie (if installed): kill-objective mobs and mobs that drop
    quest items.
  - Polestar (if installed): the same, from its quest database.
  - Your quest log: kill-objective mobs.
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
/qb show nameplate|target|both   where the "!" goes (default: nameplate)
/qb tx N | ty N     move the "!" on the target frame
/qb questie on|off  use Questie's data or not
/qb test            show the "!" on every mob to position it
/qb why             why the targeted mob has (or hasn't) the "!"
/qb polestar on|off use Polestar's quest database or not
/qb errors [clear]  errors QuestBang has caught (to report them)
/qb reset           default position and size

If QuestBang ever fails, the game keeps working and you get one chat
line starting with "QuestBang: error". /qb errors shows the details.

In-game messages are in English, or in Spanish on esES / esMX clients.

MIT License (c) DLS
