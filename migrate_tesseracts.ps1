param(
    [switch] $IncludeLoreSpecificRules
)

$ErrorActionPreference = "Stop"

$sourceCitRoot = Join-Path $PSScriptRoot "Monumenta1.20.4\assets\minecraft\optifine\cit"
$targetRoot = Join-Path $PSScriptRoot "Monumenta"
$targetItemsRoot = Join-Path $targetRoot "assets\minecraft\items"
$targetModelsRoot = Join-Path $targetRoot "assets\monumenta_reborn\models\item"
$targetTexturesRoot = Join-Path $targetRoot "assets\monumenta_reborn\textures\item"

$sourceRuleRoots = @(
    (Join-Path $sourceCitRoot "celsian_isles\unique\tesseracts"),
    (Join-Path $sourceCitRoot "celsian_isles\artifact\upgraded_tesseracts")
)

function Read-PropertiesFile {
    param([string] $Path)

    $props = [ordered]@{}
    foreach ($line in Get-Content -LiteralPath $Path) {
        $trimmed = $line.Trim()
        if ($trimmed.Length -eq 0 -or $trimmed.StartsWith("#")) {
            continue
        }

        $idx = $trimmed.IndexOf("=")
        if ($idx -lt 1) {
            continue
        }

        $props[$trimmed.Substring(0, $idx).Trim()] = $trimmed.Substring($idx + 1).Trim()
    }

    return $props
}

function ConvertTo-OrderedHashtable {
    param([object] $Value)

    if ($null -eq $Value) {
        return $null
    }

    if ($Value -is [System.Collections.IDictionary]) {
        $out = [ordered]@{}
        foreach ($key in $Value.Keys) {
            $out[$key] = ConvertTo-OrderedHashtable -Value $Value[$key]
        }
        return $out
    }

    if ($Value -is [pscustomobject]) {
        $out = [ordered]@{}
        foreach ($property in $Value.PSObject.Properties) {
            $out[$property.Name] = ConvertTo-OrderedHashtable -Value $property.Value
        }
        return $out
    }

    if ($Value -is [System.Collections.IEnumerable] -and -not ($Value -is [string])) {
        $items = @()
        foreach ($item in $Value) {
            $items += ConvertTo-OrderedHashtable -Value $item
        }
        return ,$items
    }

    return $Value
}

function Convert-ModelRefs {
    param([object] $Node)

    if ($null -eq $Node) {
        return $null
    }

    if ($Node -is [string]) {
        $value = $Node.Replace("\", "/")
        if ($value -eq "block/cube_bottom_top") {
            return "minecraft:block/cube_bottom_top"
        }
        if ($value -eq "item/generated") {
            return "minecraft:item/generated"
        }
        if ($value.StartsWith("optifine/cit/source_models/")) {
            return "monumenta_reborn:item/source_models/" + $value.Substring("optifine/cit/source_models/".Length)
        }
        if ($value.StartsWith("optifine/cit/")) {
            return "monumenta_reborn:item/" + $value
        }
        return $Node
    }

    if ($Node -is [System.Collections.IDictionary]) {
        $out = [ordered]@{}
        foreach ($key in $Node.Keys) {
            $out[$key] = Convert-ModelRefs -Node $Node[$key]
        }
        return $out
    }

    if ($Node -is [System.Collections.IEnumerable] -and -not ($Node -is [string])) {
        $items = @()
        foreach ($item in $Node) {
            $items += Convert-ModelRefs -Node $item
        }
        return ,$items
    }

    return $Node
}

function Write-JsonFile {
    param(
        [string] $Path,
        [object] $Value
    )

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    $Value | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Get-RelativePath {
    param(
        [string] $BasePath,
        [string] $Path
    )

    $baseFull = [IO.Path]::GetFullPath($BasePath)
    $pathFull = [IO.Path]::GetFullPath($Path)
    if (-not $baseFull.EndsWith([IO.Path]::DirectorySeparatorChar)) {
        $baseFull += [IO.Path]::DirectorySeparatorChar
    }

    $baseUri = [Uri]$baseFull
    $pathUri = [Uri]$pathFull
    return [Uri]::UnescapeDataString($baseUri.MakeRelativeUri($pathUri).ToString()).Replace("/", "\")
}

function Get-ExistingItemDefinition {
    param([string] $Item)

    $path = Join-Path $targetItemsRoot "$Item.json"
    if (Test-Path -LiteralPath $path) {
        return ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json)
    }

    return [ordered]@{
        model = [ordered]@{
            type = "minecraft:select"
            property = "minecraft:component"
            component = "minecraft:custom_name"
            cases = @()
            fallback = [ordered]@{
                type = "minecraft:model"
                model = "minecraft:item/$Item"
            }
        }
    }
}

function Add-ItemCase {
    param(
        [string] $Item,
        [string] $Name,
        [string] $Model
    )

    $definition = Get-ExistingItemDefinition -Item $Item
    if (-not $definition.Contains("model") -or $definition["model"]["type"] -ne "minecraft:select") {
        $definition = [ordered]@{
            model = [ordered]@{
                type = "minecraft:select"
                property = "minecraft:component"
                component = "minecraft:custom_name"
                cases = @()
                fallback = $definition["model"]
            }
        }
    }

    $cases = @($definition["model"]["cases"])
    $found = $false
    for ($i = 0; $i -lt $cases.Count; $i++) {
        if ($cases[$i]["when"] -eq $Name) {
            $cases[$i]["model"] = [ordered]@{
                type = "minecraft:model"
                model = $Model
            }
            $found = $true
        }
    }

    if (-not $found) {
        $cases += [ordered]@{
            when = $Name
            model = [ordered]@{
                type = "minecraft:model"
                model = $Model
            }
        }
    }

    $definition["model"]["cases"] = $cases
    $definition["oversized_in_gui"] = $true
    Write-JsonFile -Path (Join-Path $targetItemsRoot "$Item.json") -Value $definition
}

function Remove-ItemCase {
    param(
        [string] $Item,
        [string] $Name
    )

    $path = Join-Path $targetItemsRoot "$Item.json"
    if (-not (Test-Path -LiteralPath $path)) {
        return
    }

    $definition = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json)
    if (-not $definition.Contains("model") -or $definition["model"]["type"] -ne "minecraft:select") {
        return
    }

    $definition["model"]["cases"] = @($definition["model"]["cases"] | Where-Object { $_["when"] -ne $Name })
    Write-JsonFile -Path $path -Value $definition
}

function Add-YellowConfiguredTesseractCase {
    $classCases = @(
        @{ Name = "Alchemist"; Model = "yellow_tesseract_alchemist" },
        @{ Name = "Cleric"; Model = "yellow_tesseract_cleric" },
        @{ Name = "Mage"; Model = "yellow_tesseract_mage" },
        @{ Name = "Rogue"; Model = "yellow_tesseract_rogue" },
        @{ Name = "Scout"; Model = "yellow_tesseract_scout" },
        @{ Name = "Shaman"; Model = "yellow_tesseract_shaman" },
        @{ Name = "Warlock"; Model = "yellow_tesseract_warlock" },
        @{ Name = "Warrior"; Model = "yellow_tesseract_warrior" }
    )

    $cases = @()
    foreach ($case in $classCases) {
        $cases += [ordered]@{
            when = $case.Name
            model = [ordered]@{
                type = "minecraft:model"
                model = "monumenta_reborn:item/source_models/tesseracts/$($case.Model)"
            }
        }
    }

    $cases += [ordered]@{
        when = @("No Class", "???", "Classless")
        model = [ordered]@{
            type = "minecraft:model"
            model = "monumenta_reborn:item/source_models/tesseracts/yellow_tesseract_classless"
        }
    }

    $configuredModel = [ordered]@{
        type = "minecraft:select"
        property = "minecraft:custom_model_data"
        index = 0
        cases = $cases
        fallback = [ordered]@{
            type = "minecraft:model"
            model = "monumenta_reborn:item/source_models/tesseracts/yellow_tesseract_classless"
        }
    }

    $definition = Get-ExistingItemDefinition -Item "yellow_stained_glass"
    $outerCases = @($definition["model"]["cases"])
    $found = $false
    for ($i = 0; $i -lt $outerCases.Count; $i++) {
        if ($outerCases[$i]["when"] -eq "Tesseract of the Elements - Configured") {
            $outerCases[$i]["model"] = $configuredModel
            $found = $true
        }
    }

    if (-not $found) {
        $outerCases += [ordered]@{
            when = "Tesseract of the Elements - Configured"
            model = $configuredModel
        }
    }

    $definition["model"]["cases"] = $outerCases
    $definition["oversized_in_gui"] = $true
    Write-JsonFile -Path (Join-Path $targetItemsRoot "yellow_stained_glass.json") -Value $definition
}

function Copy-CitAssetTree {
    param([string] $RelativeCitPath)

    $sourcePath = Join-Path $sourceCitRoot $RelativeCitPath
    if (-not (Test-Path -LiteralPath $sourcePath)) {
        return 0
    }

    $count = 0
    foreach ($file in Get-ChildItem -Recurse -File -LiteralPath $sourcePath -Include *.png,*.mcmeta) {
        $relative = Get-RelativePath -BasePath $sourceCitRoot -Path $file.FullName
        $target = Join-Path $targetTexturesRoot ("optifine\cit\" + $relative)
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
        $count++
    }

    return $count
}

function Convert-SourceModel {
    param([string] $ModelRef)

    $rel = $ModelRef.Replace("/", "\")
    $rel = $rel -replace "^optifine\\cit\\source_models\\", ""
    if (-not $rel.EndsWith(".json")) {
        $rel = "$rel.json"
    }

    $sourcePath = Join-Path $sourceCitRoot ("source_models\" + $rel)
    $targetPath = Join-Path $targetModelsRoot ("source_models\" + $rel)
    if (-not (Test-Path -LiteralPath $sourcePath)) {
        return $null
    }

    $model = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $sourcePath | ConvertFrom-Json)
    $converted = Convert-ModelRefs -Node $model
    if ($converted.Contains("textures") -and -not $converted["textures"].Contains("particle") -and $converted["textures"].Contains("texture")) {
        $converted["textures"]["particle"] = $converted["textures"]["texture"]
    }
    Write-JsonFile -Path $targetPath -Value $converted

    if ($converted.Contains("parent") -and $converted["parent"] -is [string] -and $converted["parent"].StartsWith("monumenta_reborn:item/source_models/")) {
        Convert-SourceModel -ModelRef ("optifine/cit/source_models/" + $converted["parent"].Substring("monumenta_reborn:item/source_models/".Length)) | Out-Null
    }

    return "monumenta_reborn:item/source_models/" + $rel.Replace("\", "/").Replace(".json", "")
}

$copiedTextures = 0
$copiedTextures += Copy-CitAssetTree -RelativeCitPath "celsian_isles\unique\tesseracts"
$copiedTextures += Copy-CitAssetTree -RelativeCitPath "celsian_isles\artifact\upgraded_tesseracts"
$copiedTextures += Copy-CitAssetTree -RelativeCitPath "celsian_isles\skin\battle_pass\sketched_annilys"
$copiedTextures += Copy-CitAssetTree -RelativeCitPath "kings_valley\skin\battle_pass\sketched_crimson_contract"

$convertedRules = 0
$skippedLoreRules = 0
foreach ($root in $sourceRuleRoots) {
    foreach ($propertyFile in Get-ChildItem -Recurse -File -LiteralPath $root -Filter "*.properties") {
        $props = Read-PropertiesFile -Path $propertyFile.FullName
        $name = $props["nbt.plain.display.Name"]
        $hasLoreCondition = $false
        foreach ($key in $props.Keys) {
            if ($key -like "*Lore*") {
                $hasLoreCondition = $true
            }
        }

        $itemValue = $props["items"]
        if ([string]::IsNullOrWhiteSpace($itemValue)) {
            $itemValue = $props["matchItems"]
        }

        if ($hasLoreCondition -and -not $IncludeLoreSpecificRules) {
            if (-not [string]::IsNullOrWhiteSpace($name) -and -not [string]::IsNullOrWhiteSpace($itemValue)) {
                $itemsToClean = @($itemValue -split "\s+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ -replace "^minecraft:", "" })
                foreach ($item in $itemsToClean) {
                    Remove-ItemCase -Item $item -Name $name
                }
            }
            $skippedLoreRules++
            continue
        }

        if ([string]::IsNullOrWhiteSpace($name)) {
            if (-not $IncludeLoreSpecificRules) {
                $skippedLoreRules++
                continue
            }
            $name = $props["nbt.plain.display.Lore.*"]
        }

        if ([string]::IsNullOrWhiteSpace($name) -or [string]::IsNullOrWhiteSpace($props["model"])) {
            continue
        }

        $modelId = Convert-SourceModel -ModelRef $props["model"]
        if ([string]::IsNullOrWhiteSpace($modelId)) {
            continue
        }

        if ([string]::IsNullOrWhiteSpace($itemValue)) {
            continue
        }

        $items = @($itemValue -split "\s+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ -replace "^minecraft:", "" })
        foreach ($item in $items) {
            Add-ItemCase -Item $item -Name $name -Model $modelId
        }
        $convertedRules++
    }
}

Add-YellowConfiguredTesseractCase

Write-Host "Copied texture assets: $copiedTextures"
Write-Host "Converted Tesseract item rules: $convertedRules"
Write-Host "Skipped lore-only rules: $skippedLoreRules"
