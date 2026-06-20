# Repository Guidelines

## Project Structure & Module Organization

This workspace contains Minecraft resource packs rather than application source code. `Monumenta/` is the active target pack for Minecraft 1.21.11 (`pack_format` 75). `Monumenta1.20.4/` is the legacy/source pack used for migrations. Item definitions live in `Monumenta/assets/minecraft/items/`, while custom models and textures live under `Monumenta/assets/monumenta_reborn/models/item/` and `Monumenta/assets/monumenta_reborn/textures/item/`. Keep source-derived assets in matching paths, for example `monumenta/potions/<item_name>/`.

## Build, Test, and Development Commands

There is no build system. Validate changes with PowerShell and JSON parsing:

- `Get-Content -Raw Monumenta\assets\minecraft\items\potion.json | ConvertFrom-Json`
- `Get-ChildItem Monumenta\assets\monumenta_reborn\models\item -Recurse -Filter *.json`
- `rg -n "Item Name" Monumenta\assets`

Use the existing migration helpers only when their scope matches the change: `.\migrate_masterwork.ps1` and `.\migrate_tesseracts.ps1`.

## Coding Style & Naming Conventions

Use lowercase snake_case for asset directories and files, matching legacy CIT names such as `lucky_starbrew/lucky_starbrew.json`. JSON item definitions should use Minecraft's 1.21 item model format with `minecraft:select`, `minecraft:component`, and `minecraft:custom_name`. Prefer stable model IDs like `monumenta_reborn:item/monumenta/potions/lucky_starbrew/lucky_starbrew`. Keep generated JSON readable and avoid unrelated reformatting.

## Testing Guidelines

After edits, parse every modified JSON file with `ConvertFrom-Json`. For models, verify texture references resolve to files under `Monumenta/assets/monumenta_reborn/textures/item/`. For item migrations, confirm the display name appears in the correct item file, for example `splash_potion.json` for `items=splash_potion`.

## Commit & Pull Request Guidelines

This directory is not currently a Git repository, so no local history conventions are available. Use concise, imperative change summaries when exporting or committing elsewhere, such as `Migrate Monumenta potion assets`. PR descriptions should list changed item categories, source paths, and validation performed.

## Agent-Specific Instructions

Do not overwrite `AGENTS.md` if it already exists. Treat `Monumenta1.20.4/` as read-only source material and write migrated assets only into `Monumenta/`.

## Migration Pitfalls & Checks

When migrating legacy OptiFine CIT entries that match `nbt.Monumenta.PlayerModified.Infusions.Hope.Infuser`, wrap the active item definition with a `minecraft:select` on `monumenta:custom_data` path `Monumenta.PlayerModified.Infusions.Hope.Infuser`. Preserve the existing item model behavior as fallback and add Hope-specific cases by UUID.

Do not blindly rewrite every string in legacy model JSONs into `monumenta_reborn:item/...` model IDs. Some JSON string fields are enums or local references and must stay in their original form:

- `rotation.axis` must be `x`, `y`, or `z`.
- `gui_light` must be `front` or `side`.
- `cullface` must be a vanilla face direction such as `north`, `south`, `east`, `west`, `up`, or `down`.
- Face texture references such as `#0`, `#all`, or `#missing` must stay local `#...` references, not namespaced asset IDs.

For migrated models, every `#...` face texture reference must resolve to a key in the same model's `textures` object. Undefined local texture references can silently pull Minecraft's missing texture from the block atlas and then fail model baking with `Multiple atlases used in model`.

Keep atlas usage consistent inside each item definition. Ordinary item models should resolve textures from `minecraft:textures/atlas/items.png`. If an item definition mixes a vanilla special/block-atlas fallback with custom item-atlas models, Minecraft can throw `Multiple atlases used in model`; either keep that item tree entirely item-atlas or create block-atlas-compatible duplicate models/textures for the custom branches. `shulker_box.json` is a known case that needs block-atlas-compatible custom models because the fallback uses the shulker box special model.

Crossbow CIT migrations need extra care for held display transforms. Texture-only generated state models such as `_standby`, `_pulling_0`, `_pulling_1`, `_pulling_2`, `_arrow`, and `_firework` must inherit or copy the legacy source model's `display` object. If they are left as plain `minecraft:item/generated`, the skin will look correct in inventory but wrong in first/third person hand views.

After bulk migrations, run targeted scans in addition to JSON parsing:

- Search migrated models for bad enum rewrites: `axis`, `gui_light`, `cullface`, and `monumenta_reborn:item/.../#`.
- Check local `#...` texture references resolve in each model.
- For item definitions that previously failed baking, confirm all referenced custom models exist and use the expected atlas.
- For crossbow skins, confirm every referenced state model has a `display` object.
