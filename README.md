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

## Archivos

- `QuestBang.toc`
- `Core.lua`: detección, iconos, eventos y comandos.
