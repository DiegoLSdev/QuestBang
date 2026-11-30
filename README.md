# QuestBang

Addon para **WoW Forever** (Interface 16001). Pone una **"!" amarilla** a la izquierda de la barra de vida de los mobs que necesitas para tus misiones, para saber a cuáles ir.

No cambia nada más de las barras: funciona con las de Blizzard por defecto y también si usas Platynator.

## De dónde saca los mobs

1. **Questie** (si está instalado): mobs de matar y mobs que sueltan objetos de misión.
2. **Registro de misiones**: objetivos de matar sin terminar cuyo texto contiene el nombre del mob.
3. **Lista manual**: `/qb add` con el mob seleccionado.

La "!" desaparece cuando terminas ese objetivo.

## Comandos

| Comando | Qué hace |
|---|---|
| `/qb` | Ayuda y estado |
| `/qb on` / `/qb off` | Activar / desactivar |
| `/qb add` / `/qb remove` | Añadir / quitar el mob seleccionado de la lista manual |
| `/qb list` / `/qb clear` | Ver / vaciar la lista manual |
| `/qb size N` | Tamaño del icono (por defecto 18) |
| `/qb x N` / `/qb y N` | Mover el icono (por defecto x=-2, y=0) |
| `/qb questie on/off` | Usar o no los datos de Questie |
| `/qb test` | Pone la "!" en todos los mobs para colocarla a gusto |
| `/qb why` | Dice por qué el mob seleccionado lleva (o no) la "!" |
| `/qb reset` | Posición y tamaño por defecto |

## Instalación

Descarga el zip de la última versión en [Releases](../../releases) y descomprímelo en `_forever_\Interface\AddOns\`, de forma que quede `AddOns\QuestBang\QuestBang.toc`.

## Archivos

- `QuestBang.toc`
- `Core.lua`: detección, iconos, eventos y comandos.
- `tests/run.lua`: tests fuera del juego (`lua5.1 tests/run.lua`).

## Publicar una versión

1. Sube `## Version:` en el `.toc` y añade la sección en `CHANGELOG.md`.
2. Crea y sube la etiqueta: `git tag v1.0.1 && git push origin v1.0.1`.
3. GitHub Actions pasa los tests, crea el zip con su `.sha256` y publica la Release.

Licencia MIT.
