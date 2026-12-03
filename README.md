# QuestBang

![QuestBang: a yellow "!" next to the health bar of quest mobs](docs/banner.png)

Addon for **WoW Forever** (Interface 16001). It puts a **yellow "!"** to the left of the health bar on the mobs you need for your quests, so you know which ones to go for.

Nothing else on the nameplates changes: it works with Blizzard's default nameplates and also with Platynator.

## Where it gets the mobs from

1. **Manual list**: `/qb add` with the mob targeted.
2. **Questie** (if installed): kill-objective mobs and mobs that drop quest items.
3. **Polestar** (if installed): its quest database, by NPC id: kill-objective mobs and every mob that drops a quest item, including mobs that turn into another one (e.g. *Deep Strider* → *Zapped Deep Strider*).
4. **Quest log**: unfinished kill objectives whose text contains the mob's name.
5. **The game's own unit tooltip**: quest objective lines the client adds to it (read by line type, not by text).

Every source works by NPC id or by the client's own data, so it works the same with an English or a Spanish client.

The "!" disappears once that objective is done.

## Commands

| Command | What it does |
|---|---|
| `/qb` | Help and status |
| `/qb on` / `/qb off` | Enable / disable |
| `/qb add` / `/qb remove` | Add / remove the targeted mob from the manual list |
| `/qb list` / `/qb clear` | Show / empty the manual list |
| `/qb size N` | Icon size (default 18) |
| `/qb x N` / `/qb y N` | Move the icon (default x=-2, y=0) |
| `/qb show nameplate/target/both` | Where the "!" goes: nameplates (default), the target frame, or both (`placa` / `objetivo` / `ambos` also work) |
| `/qb tx N` / `/qb ty N` | Move the "!" on the target frame |
| `/qb questie on/off` | Use Questie's data or not |
| `/qb polestar on/off` | Use Polestar's quest database or not |
| `/qb test` | Shows the "!" on every mob so you can position it |
| `/qb why` | Explains why the targeted mob has (or hasn't) the "!" |
| `/qb errors` / `/qb errors clear` | Show / clear the errors QuestBang has caught |
| `/qb reset` | Default position and size |

## Errors

Everything QuestBang does runs protected: if something fails, the game keeps working and you get **one** chat line starting with `QuestBang: error`, so you know it comes from this addon. `/qb errors` lists the last ones (with where in the code they happened) to paste into a [bug report](../../issues/new?template=bug_report.yml). If errors keep coming, QuestBang pauses itself until `/reload` instead of flooding the chat.

In-game messages are in English, or in Spanish on esES / esMX clients.

## Installation

Download the zip of the latest version from [Releases](../../releases) and extract it into `_forever_\Interface\AddOns\`, so that you end up with `AddOns\QuestBang\QuestBang.toc`.

## Files

- `QuestBang.toc`
- `Core.lua`: detection, icons, events, commands and localization.
- `tests/run.lua`: out-of-game tests (`lua5.1 tests/run.lua`).
- `docs/banner.png`: README banner (not included in the Release zip).

## Feedback and contributing

QuestBang is still young, and feedback from players helps a lot:

- 🐞 **Found a bug?** Open a [bug report](../../issues/new?template=bug_report.yml) and include the output of `/qb why` with the mob targeted.
- 💡 **Have an idea?** Open a [feature request](../../issues/new?template=feature_request.yml).
- 🌍 **Play in another language?** Help [translate it](../../issues/new?template=translation.yml), no coding needed.
- 🔔 **Want to test new versions?** Click **Watch → Custom → Releases**.

Want to write code? Read [CONTRIBUTING.md](CONTRIBUTING.md). Issues in English or Spanish are welcome.

## Releasing a version

1. Bump `## Version:` in the `.toc` and add its section to `CHANGELOG.md`.
2. Create and push the tag: `git tag v1.0.1 && git push origin v1.0.1`.
   Alternatively, run the **Release** workflow manually from the Actions tab on `main`
   with the tag as input (`v1.0.1`); it creates the tag on the current `main` commit.
3. GitHub Actions runs the tests, builds the zip with its `.sha256` and publishes the Release.

MIT License.
