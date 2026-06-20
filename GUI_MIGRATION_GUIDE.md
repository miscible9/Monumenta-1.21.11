# Monumenta GUI CIT Migration Guide

This guide records the rules used to migrate Monumenta GUI OptiFine CIT assets from the 1.20.4 pack into the 1.21.11 resource pack and the companion client mod.

## Scope

- Source pack: `Monumenta1.20.4/`
- Target pack: `Monumenta/`
- Source GUI CIT path: `Monumenta1.20.4/assets/minecraft/optifine/cit/monumenta/gui/`
- Target item definitions: `Monumenta/assets/minecraft/items/`
- Target item-atlas GUI models: `Monumenta/assets/monumenta_reborn/models/item/monumenta/gui/`
- Target item-atlas GUI textures: `Monumenta/assets/monumenta_reborn/textures/item/monumenta/gui/`
- Target block-atlas GUI models: `Monumenta/assets/monumenta_reborn/models/item/gui_block_atlas/`
- Target block-atlas GUI textures: `Monumenta/assets/monumenta_reborn/textures/block/monumenta/gui/`

Treat `Monumenta1.20.4/` as read-only.

## Target Namespace

The active pack uses the custom namespace `monumenta_reborn`.

Current target asset root:

```text
Monumenta/assets/monumenta_reborn/
```

Do not create new `yss:` references. `yss` was the old migration namespace and was replaced with `monumenta_reborn`.

Migration performed:

- Renamed `Monumenta/assets/yss/` to `Monumenta/assets/monumenta_reborn/`.
- Replaced model and texture references from `yss:item/...` and `yss:block/...` to `monumenta_reborn:item/...` and `monumenta_reborn:block/...`.
- Updated local migration scripts and this guide so future generated assets should use `monumenta_reborn`.
- Left `Monumenta1.20.4/` unchanged.

After namespace changes, validate:

```powershell
rg -n "yss:" Monumenta
rg -n "assets/yss|assets\\yss" .
```

Both searches should return no matches in the active pack and local migration docs/scripts. It is normal for unrelated historical notes outside the active workflow to mention old names only if they are explicitly marked historical.

Also verify that custom namespace references resolve:

```powershell
node -e "const fs=require('fs'),path=require('path'); const roots=['Monumenta/assets/minecraft/items','Monumenta/assets/monumenta_reborn/models']; const files=[]; function walk(d){ if(!fs.existsSync(d)) return; for(const e of fs.readdirSync(d,{withFileTypes:true})){ const p=path.join(d,e.name); if(e.isDirectory()) walk(p); else if(e.isFile()&&p.endsWith('.json')) files.push(p); } } roots.forEach(walk); const refs=[]; for(const f of files){ const s=fs.readFileSync(f,'utf8').replace(/^\uFEFF/,''); for(const m of s.matchAll(/\"monumenta_reborn:(item|block)\/([^\"#]+)\"/g)) refs.push([f,m[1],m[2]]); } const miss=[]; for(const [f,kind,id] of refs){ const tex=`Monumenta/assets/monumenta_reborn/textures/${kind}/${id}.png`; const mod=`Monumenta/assets/monumenta_reborn/models/${kind}/${id}.json`; if(!fs.existsSync(tex)&&!fs.existsSync(mod)) miss.push(`${f} -> monumenta_reborn:${kind}/${id}`); } if(miss.length){ console.log(miss.join('\n')); process.exit(1); } console.log('MONUMENTA_REBORN_REFERENCES_RESOLVE_OK '+refs.length);"
```

## CIT To Item Definition

For each `.properties` file, map the old OptiFine selector into a 1.21 item definition under `Monumenta/assets/minecraft/items/<item>.json`.

OptiFine examples:

```properties
type=item
items=light_gray_stained_glass_pane
model=spec_select_bg_l
nbt.Gui.texture=gui_class_3_l
```

1.21 item definition pattern:

```json
{
  "model": {
    "type": "minecraft:select",
    "property": "monumenta:custom_data",
    "path": "Gui.texture",
    "cases": [
      {
        "when": "gui_class_3_l",
        "model": {
          "type": "minecraft:model",
          "model": "monumenta_reborn:item/gui_block_atlas/monumenta/gui/class_selection/spec_select/spec_select_bg_l"
        }
      }
    ],
    "fallback": {
      "type": "minecraft:model",
      "model": "minecraft:item/light_gray_stained_glass_pane"
    }
  },
  "oversized_in_gui": true
}
```

Use these selector mappings:

- `nbt.Gui.texture=<value>` -> `property: monumenta:custom_data`, `path: Gui.texture`, `when: <value>`
- `nbt.Gui.Filler=<value>` -> `property: monumenta:custom_data`, `path: Gui.Filler`, `when: <value>`
- `nbt.Monumenta.Invisible=<value>` -> `property: monumenta:custom_data`, `path: Monumenta.Invisible`, `when: <value>`
- `nbt.plain.display.Name=<name>` -> `property: minecraft:component`, `component: minecraft:custom_name`, `when: <name>`

When multiple selectors are needed for one item, nest `minecraft:select` models through `fallback`.

## Model And Texture Paths

Simple generated GUI model:

```json
{
  "parent": "minecraft:item/generated",
  "textures": {
    "layer0": "monumenta_reborn:item/monumenta/gui/path/to/texture"
  }
}
```

Hand-authored legacy JSON models should be migrated into `Monumenta/assets/monumenta_reborn/models/item/monumenta/gui/...` and their texture references rewritten to `monumenta_reborn:item/...`.

Keep file and directory names lowercase snake_case. Preserve the legacy CIT folder shape when possible.

## Atlas Rule

Minecraft 1.21 item model baking does not allow one baked item model tree to use both the block atlas and item atlas.

Typical warning:

```text
Unable to bake item model: 'minecraft:brown_stained_glass_pane'
java.lang.IllegalStateException: Multiple atlases used in model,
expected minecraft:textures/atlas/blocks.png,
but also got minecraft:textures/atlas/items.png
```

The rule is:

- If the item definition fallback uses `minecraft:block/...`, all GUI custom models in that item definition must use block-atlas textures.
- If the item definition fallback uses `minecraft:item/...`, GUI custom models may use item-atlas textures.

For block-atlas GUI branches, create duplicated GUI models under:

```text
Monumenta/assets/monumenta_reborn/models/item/gui_block_atlas/...
```

and duplicated textures under:

```text
Monumenta/assets/monumenta_reborn/textures/block/...
```

Those models still live under `models/item`, but their texture references must use `monumenta_reborn:block/...`, for example:

```json
{
  "parent": "minecraft:item/generated",
  "textures": {
    "layer0": "monumenta_reborn:block/monumenta/gui/path/to/texture"
  }
}
```

## Fallback Model Rule

Do not guess fallback prefixes only from the item name.

Use the vanilla 1.21.11 item definition as the source of truth:

```text
assets/minecraft/items/<item>.json
```

Examples from vanilla 1.21.11:

- `beacon` -> `minecraft:block/beacon`
- `blue_concrete` -> `minecraft:block/blue_concrete`
- `barrel` -> `minecraft:block/barrel`
- `brown_stained_glass_pane` -> `minecraft:item/brown_stained_glass_pane`
- `light_gray_stained_glass_pane` -> `minecraft:item/light_gray_stained_glass_pane`
- `iron_chain` -> `minecraft:item/iron_chain`
- `prismarine_wall` -> `minecraft:block/prismarine_wall_inventory`
- `red_mushroom_block` -> `minecraft:block/red_mushroom_block_inventory`

This matters because some placeable blocks have item models, and some block items use special inventory block models.

Validation command for fallback mismatches can compare each custom item definition against the local 1.21.11 client jar.

## GUI Slot Order Fix

Some Monumenta GUI backgrounds are rendered as inventory slots. In 1.20.4 OptiFine CIT this worked visually, but in 1.21.11 the slot draw order can cause background slots to cover icons, skill points, or other foreground items.

Resource pack changes alone cannot fully solve slot-order problems without editing images. The companion Fabric client mod handles this by mixing into `HandledScreen.drawSlots`.

Current mod file:

```text
C:/Users/liqui/Desktop/UnofficialMonumentaMod-reborn/src/main/java/net/slientrain/monumenta/injection/mixins/gui/MixinHandledScreen.java
```

Current behavior:

- Read `DataComponentTypes.CUSTOM_DATA`.
- Read `Gui.texture`.
- If the value starts with `gui_class_` and ends with `_l` or `_r`, draw that slot first.
- Skip that same slot in the normal `drawSlots` loop.

This fixes class-selection background halves such as:

- `gui_class_1_l`, `gui_class_1_r`
- `gui_class_2_1_l`, `gui_class_2_1_r`
- `gui_class_2_2_l`, `gui_class_2_2_r`
- `gui_class_3_l`, `gui_class_3_r`
- `gui_class_4_l`, `gui_class_4_r`
- `gui_class_5_l`, `gui_class_5_r`

If another GUI has the same problem, add its background `Gui.texture` values to the mod predicate instead of changing PNG transparency.

## Common Mistakes

- Do not edit PNGs to create transparent holes unless explicitly required. It hides the real slot-order problem and makes future updates harder.
- Do not mix `minecraft:block/...` fallback with item-atlas GUI textures in the same item definition.
- Do not assume every block item fallback is `minecraft:block/<id>`. Check vanilla 1.21.11 item definitions.
- Do not assume every block model is named exactly after the item. Some use inventory variants, such as wall or mushroom block inventory models.
- Do not save `monumentareborn.mixins.json` with a UTF-8 BOM. Mixin/Gson can fail before Minecraft starts with `Expected BEGIN_OBJECT but was STRING at line 1 column 1`.
- Do not register a mixin class only in code. It must also be added to `src/main/resources/monumentareborn.mixins.json`.
- Do not use `Monumenta1.20.4/` as an output directory.
- Do not blindly round-trip item definitions through PowerShell `ConvertFrom-Json` / `ConvertTo-Json`. In Windows PowerShell, single-element JSON arrays can come back as a plain object and then be written as:

```json
"cases": {
  "when": "Example",
  "model": {
    "type": "minecraft:model",
    "model": "monumenta_reborn:item/example"
  }
}
```

Minecraft expects arrays for fields such as `cases`, `tints`, `entries`, and `models`. If one of these is written as an object, the log shows errors like:

```text
Couldn't parse item model 'minecraft:arrow': Not a json array: {"when":"Volley",...}
Couldn't parse item model 'minecraft:potion': Not a json array: {"type":"minecraft:potion","default":-13083194}
```

The correct shape is:

```json
"cases": [
  {
    "when": "Example",
    "model": {
      "type": "minecraft:model",
      "model": "monumenta_reborn:item/example"
    }
  }
]
```

After any scripted rewrite, explicitly preserve or restore these fields as arrays before saving.

## Validation

Parse modified item definitions:

```powershell
Get-ChildItem Monumenta\assets\minecraft\items -Filter *.json |
  ForEach-Object { Get-Content -Raw $_.FullName | ConvertFrom-Json > $null }
```

Check a specific item definition:

```powershell
Get-Content -Raw Monumenta\assets\minecraft\items\brown_stained_glass_pane.json | ConvertFrom-Json
```

PowerShell JSON parsing alone is not enough, because it can hide single-element array damage. Also check the raw JSON text:

```powershell
Select-String -Path "Monumenta\assets\minecraft\items\*.json" -Pattern '"cases"\s*:\s*\{' | Measure-Object
Select-String -Path "Monumenta\assets\minecraft\items\*.json" -Pattern '"tints"\s*:\s*\{' | Measure-Object
Select-String -Path "Monumenta\assets\minecraft\items\*.json" -Pattern '"entries"\s*:\s*\{' | Measure-Object
Select-String -Path "Monumenta\assets\minecraft\items\*.json" -Pattern '"models"\s*:\s*\{' | Measure-Object
```

Each count must be `0`.

If Node.js is available, run a structural check that verifies these fields are real JSON arrays:

```powershell
node -e "const fs=require('fs'),path=require('path'); const root='Monumenta/assets/minecraft/items'; const keys=new Set(['cases','tints','entries','models']); const bad=[]; function walk(x,p,f){ if(Array.isArray(x)){ x.forEach((v,i)=>walk(v,p+'['+i+']',f)); return; } if(x&&typeof x==='object'){ for(const [k,v] of Object.entries(x)){ const pp=p? p+'.'+k:k; if(keys.has(k)&&!Array.isArray(v)) bad.push(f+' '+pp); walk(v,pp,f); } } } for(const file of fs.readdirSync(root).filter(f=>f.endsWith('.json'))){ let s=fs.readFileSync(path.join(root,file),'utf8').replace(/^\uFEFF/,''); walk(JSON.parse(s),'',file); } if(bad.length){ console.log(bad.join('\n')); process.exit(1); } console.log('ITEM_MODEL_ARRAY_FIELDS_OK');"
```

Find GUI texture selectors:

```powershell
rg -n "Gui\.texture|gui_class_|gui_trade_|delve_" Monumenta\assets\minecraft\items
```

Build the companion mod:

```powershell
cd C:\Users\liqui\Desktop\UnofficialMonumentaMod-reborn
.\gradlew.bat build
```

The normal runtime jar is:

```text
C:\Users\liqui\Desktop\UnofficialMonumentaMod-reborn\build\libs\UnofficialMonumentaMod-reborn-0.16.1.jar
```

## Manual Test Checklist

- Start Minecraft with the target resource pack and mod.
- Open class main menu.
- Open skill selection.
- Open specialization selection.
- Open trigger/detail class pages.
- Open trade GUI.
- Check that background panes do not cover icons, skill points, or foreground items.
- Check logs for `Unable to bake item model` and `Multiple atlases used in model`.
