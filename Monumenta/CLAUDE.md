# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is the Monumenta resource pack for Minecraft 1.21.11, a custom server resource pack that transforms standard Minecraft items into custom items with unique models and textures. The pack uses Minecraft's component-based model system for dynamic rendering based on item NBT data.

## Key Architecture

### Resource Pack Structure
- **Standard Minecraft Overrides**: `assets/minecraft/` - modifies vanilla item models
- **Custom Content**: `assets/monumenta_reborn/` - namespace for Monumenta-specific items and textures
- **Item Configuration**: `need/` - 14 properties files that map vanilla items to custom models

### Configuration System
The `need/` directory contains `.properties` files that define item transformations:
- **Simple Mapping**: Direct vanilla-to-custom item mappings
- **Conditional Logic**: Complex models using Minecraft's component system
- **NBT-Based Rendering**: Items can have different models based on their display names

### Model System
- Uses Minecraft 1.21's new component-based models
- Models inherit from vanilla parents (e.g., `minecraft:item/handheld`)
- Textures reference the `monumenta_reborn:` namespace for custom content
- Conditional rendering supported via `minecraft:select` components

## Development Workflow

### Pack Installation
1. Place in Minecraft's resourcepacks directory
2. Select in-game via "Resource Packs" menu
3. No compilation or build process required

### Adding New Items
1. Create model JSON in `assets/monumenta_reborn/models/item/[path]/`
2. Add texture PNG in `assets/monumenta_reborn/textures/item/[path]/`
3. Create properties file in `need/` directory with:
   - `type=item`
   - `matchItems=[vanilla item]`
   - `model=[model path]`
   - `nbt.plain.display.Name=[display name]`

### Conditional Models
For items with multiple variants, use component-based models:
```json
{
  "model": {
    "type": "minecraft:select",
    "property": "minecraft:component",
    "component": "minecraft:custom_name",
    "cases": [
      {
        "when": "Item Name",
        "model": {
          "type": "minecraft:model",
          "model": "monumenta_reborn:item/path/to/model"
        }
      }
    ],
    "fallback": {
      "type": "minecraft:model",
      "model": "minecraft:item/vanilla_item"
    }
  },
  "oversized_in_gui": true
}
```

## File Organization

### By Location
- `monumenta/gui/depths/steelsage/` - Depths region Steelsage class items
- `architects_ring/` - Architects Ring region items
- `celsian_isles/` - Celsian Isles region items
- `kings_valley/` - Kings Valley region items

### By Type
- Models: `.json` files in `assets/monumenta_reborn/models/item/`
- Textures: `.png` files in `assets/monumenta_reborn/textures/item/`
- Configurations: `.properties` files in `need/`

## Technical Details

### Pack Format
- Version: 75 (Minecraft 1.21+)
- Min/Max format: 75
- No backward compatibility with older versions

### Namespace Usage
- `minecraft:` - Standard Minecraft overrides
- `monumenta_reborn:` - Custom Monumenta content
- OptiFine CIT models supported via `optifine/cit/` prefix

### Model Inheritance
All custom models inherit from vanilla parents:
- `minecraft:item/handheld` - Tools and weapons
- `minecraft:item/generated` - Basic items
- Custom parents as needed for specific item types
