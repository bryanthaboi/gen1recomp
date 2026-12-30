# RFC 0022: API 3 hooks that match API 2

## Status

Proposed.

## Motivation

API 3 wraps hooks at the mod boundary. In three places that wrapper changes
the outcome, so the same mod works as API 2 and not as API 3:

| Hook | API 2 | API 3 |
| --- | --- | --- |
| `ui.start_menu.items` | Another mod's row gets what the game passes, e.g. `onSelect(game, session)` | Once any API 3 mod wraps the hook, it gets nothing |
| `ui.party.submenu` | Another mod's row gets the game's Pokemon | Once any API 3 mod wraps the hook, it gets an API 3 view of it |
| `encounter.fishing` on Gold, Silver, Crystal | Edited rows keep the cartridge's chances | The chances become equal, since the cartridge's lists end on 255 and the wrapper wants 256 |
| Any hook with table arguments, e.g. `encounter.roll` | `next(myTable, ctx)` passes the mod's table on | The mod's table is written into the game's own |

## The decision it extends

The cross-generation API 3 boundary in `src/mods/UnifiedCallbacks.lua`. There
is no D-number to amend.

## Exact API delta

No new names, fields or payloads.

- Rows that came from the game or from other mods are left as they are. Rows
  an API 3 mod adds or replaces are called as before.
- Fishing chances that end on 255 are accepted, like those that end on 256.
- A new table handed to `next()` goes on as a copy. Edits to the table the mod
  was given still reach the game.

## Backward compatibility

API 1 and 2 mods do not go through this wrapper. `mods/example_mew_starter`
loads unchanged.

## Migration

Nothing.

## Tests

`tests/modkit/cases/unified_hook_parity.lua` runs the same mods as API 2 and as
API 3 on Red, Gold and FireRed, and with no mod.
