param(
    [ValidateSet("masterwork", "epic")]
    [string] $Tier = "masterwork"
)

$ErrorActionPreference = "Stop"

$sourceRoot = Join-Path $PSScriptRoot "Monumenta1.20.4\assets\minecraft\optifine\cit\architects_ring\$Tier"
$sourceModelsRoot = Join-Path $PSScriptRoot "Monumenta1.20.4\assets\minecraft\optifine\cit\source_models"
$targetRoot = Join-Path $PSScriptRoot "Monumenta"
$targetItemsRoot = Join-Path $targetRoot "assets\minecraft\items"
$targetModelRoot = Join-Path $targetRoot "assets\monumenta_reborn\models\item\architects_ring\$Tier"
$targetTextureRoot = Join-Path $targetRoot "assets\monumenta_reborn\textures\item\architects_ring\$Tier"
$targetSourceModelRoot = Join-Path $targetRoot "assets\monumenta_reborn\models\item\source_models"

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

        $key = $trimmed.Substring(0, $idx).Trim()
        $value = $trimmed.Substring($idx + 1).Trim()
        $props[$key] = $value
    }

    return $props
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
    $relative = $baseUri.MakeRelativeUri($pathUri).ToString()
    return [Uri]::UnescapeDataString($relative).Replace("/", "\")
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

function Convert-TextureRef {
    param(
        [string] $TextureRef,
        [string] $PropertyDirRel
    )

    if ([string]::IsNullOrWhiteSpace($TextureRef)) {
        return $null
    }

    $normalized = $TextureRef.Replace("\", "/")
    $normalized = $normalized -replace "^minecraft:", ""
    $normalized = $normalized -replace "^optifine/cit/", ""

    if ($normalized.StartsWith("architects_ring/$Tier/")) {
        return "monumenta_reborn:item/$normalized"
    }

    if ($normalized.StartsWith("./")) {
        $normalized = $normalized.Substring(2)
    }

    if (-not $normalized.Contains("/")) {
        $normalized = "$($PropertyDirRel.Replace('\', '/'))/$normalized"
    }

    return "monumenta_reborn:item/architects_ring/$Tier/$normalized"
}

function Convert-ModelTextureRefs {
    param(
        [object] $Node,
        [string] $PropertyDirRel
    )

    if ($null -eq $Node) {
        return $null
    }

    if ($Node -is [string]) {
        $value = $Node.Replace("\", "/")
        if ($value.StartsWith("optifine/cit/source_models/")) {
            return "monumenta_reborn:item/source_models/" + $value.Substring("optifine/cit/source_models/".Length)
        }
        if ($value.StartsWith("optifine/cit/architects_ring/$Tier/")) {
            return "monumenta_reborn:item/" + $value.Substring("optifine/cit/".Length)
        }
        if ($value.StartsWith("architects_ring/$Tier/")) {
            return "monumenta_reborn:item/$value"
        }
        if ($value.StartsWith("items/")) {
            return "minecraft:item/" + $value.Substring("items/".Length)
        }
        return $Node
    }

    if ($Node -is [System.Collections.IDictionary]) {
        $out = [ordered]@{}
        foreach ($key in $Node.Keys) {
            $out[$key] = Convert-ModelTextureRefs -Node $Node[$key] -PropertyDirRel $PropertyDirRel
        }
        return $out
    }

    if ($Node -is [System.Collections.IEnumerable] -and -not ($Node -is [string])) {
        $items = @()
        foreach ($item in $Node) {
            $items += Convert-ModelTextureRefs -Node $item -PropertyDirRel $PropertyDirRel
        }
        return ,$items
    }

    return $Node
}

function Convert-SourceModelFile {
    param([string] $SourceModelPath)

    $rel = Get-RelativePath -BasePath $sourceModelsRoot -Path $SourceModelPath
    $targetPath = Join-Path $targetSourceModelRoot $rel
    if (Test-Path -LiteralPath $targetPath) {
        return
    }

    $model = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $SourceModelPath | ConvertFrom-Json)
    $converted = Convert-ModelTextureRefs -Node $model -PropertyDirRel ""

    if ($converted.Contains("parent")) {
        if ($converted["parent"] -eq "item/generated") {
            $converted["parent"] = "minecraft:item/generated"
        }

        $parent = $converted["parent"]
        if ($parent -is [string] -and $parent.StartsWith("monumenta_reborn:item/source_models/")) {
            $parentRel = $parent.Substring("monumenta_reborn:item/source_models/".Length).Replace("/", "\")
            if (-not $parentRel.EndsWith(".json")) {
                $parentRel = "$parentRel.json"
            }
            $parentPath = Join-Path $sourceModelsRoot $parentRel
            if (Test-Path -LiteralPath $parentPath) {
                Convert-SourceModelFile -SourceModelPath $parentPath
            }
        }
    }

    Write-JsonFile -Path $targetPath -Value $converted
}

function Get-TextureMap {
    param(
        [hashtable] $Props,
        [string] $Item,
        [string] $PropertyDirRel
    )

    $textures = [ordered]@{}

    foreach ($key in $Props.Keys) {
        if ($key -eq "texture" -or $key.StartsWith("texture.")) {
            $value = Convert-TextureRef -TextureRef $Props[$key] -PropertyDirRel $PropertyDirRel
            if ($null -eq $value) {
                continue
            }

            if ($key -eq "texture") {
                $textures["layer0"] = $value
                continue
            }

            $suffix = $key.Substring("texture.".Length)
            if ($suffix -match "_overlay$") {
                $textures["layer1"] = $value
            } elseif ($suffix -eq $Item -or $suffix -match "^(leather|chainmail|iron|gold|diamond|netherite|turtle|elytra)_") {
                if (-not $textures.Contains("layer0")) {
                    $textures["layer0"] = $value
                }
            } elseif (-not $textures.Contains("layer0")) {
                $textures["layer0"] = $value
            }
        }
    }

    if (-not $textures.Contains("layer0") -and [string]::IsNullOrWhiteSpace($Props["model"])) {
        $baseName = [IO.Path]::GetFileNameWithoutExtension($script:currentPropertyPath)
        $textures["layer0"] = Convert-TextureRef -TextureRef $baseName -PropertyDirRel $PropertyDirRel
    }

    return $textures
}

function Get-SourceModel {
    param(
        [string] $ModelRef,
        [string] $PropertyDirRel,
        [hashtable] $Textures
    )

    if ([string]::IsNullOrWhiteSpace($ModelRef)) {
        return [ordered]@{
            parent = "minecraft:item/generated"
            textures = $Textures
        }
    }

    $modelPath = $ModelRef.Replace("/", "\")
    $modelPath = $modelPath -replace "^optifine\\cit\\source_models\\", ""
    if (-not $modelPath.EndsWith(".json")) {
        $modelPath = "$modelPath.json"
    }

    $fullPath = Join-Path $sourceModelsRoot $modelPath
    if (-not (Test-Path -LiteralPath $fullPath)) {
        return [ordered]@{
            parent = "minecraft:item/generated"
            textures = $Textures
        }
    }

    $sourceModel = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $fullPath | ConvertFrom-Json)
    $converted = Convert-ModelTextureRefs -Node $sourceModel -PropertyDirRel $PropertyDirRel

    if ($converted.Contains("parent") -and $converted["parent"] -eq "item/generated") {
        $converted["parent"] = "minecraft:item/generated"
    }

    if ($converted.Contains("textures")) {
        foreach ($textureKey in @($Textures.Keys)) {
            $converted["textures"][$textureKey] = $Textures[$textureKey]
        }
    } else {
        $converted["textures"] = $Textures
    }

    $converted.Remove("overrides")
    return $converted
}

function Write-JsonFile {
    param(
        [string] $Path,
        [object] $Value,
        [int] $Depth = 100
    )

    $dir = Split-Path -Parent $Path
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $json = $Value | ConvertTo-Json -Depth $Depth
    Set-Content -LiteralPath $Path -Value $json -Encoding UTF8
}

function ConvertTo-ItemModelMapping {
    param([object] $Model)

    if ($Model -is [string]) {
        return [ordered]@{
            type = "minecraft:model"
            model = $Model
        }
    }

    if ($null -eq $Model) {
        return $null
    }

    if ($Model -isnot [System.Collections.IDictionary]) {
        return $Model
    }

    if ($Model.Contains("type") -and $Model["type"] -eq "minecraft:select") {
        $cases = @()
        foreach ($case in @($Model["cases"])) {
            $normalizedCase = ConvertTo-OrderedHashtable -Value $case
            $normalizedCase["model"] = ConvertTo-ItemModelMapping -Model $normalizedCase["model"]
            $cases += $normalizedCase
        }

        $Model["cases"] = $cases
        $Model["fallback"] = ConvertTo-ItemModelMapping -Model $Model["fallback"]
    }

    return $Model
}

function Get-ExistingItemDefinition {
    param([string] $Item)

    $path = Join-Path $targetItemsRoot "$Item.json"
    if (Test-Path -LiteralPath $path) {
        $definition = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json)
        if ($definition.Contains("model")) {
            $definition["model"] = ConvertTo-ItemModelMapping -Model $definition["model"]
        }
        return $definition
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
                fallback = ConvertTo-ItemModelMapping -Model $definition["model"]
            }
        }
    }

    $cases = @($definition["model"]["cases"])
    $alreadyExists = $false
    for ($i = 0; $i -lt $cases.Count; $i++) {
        if ($cases[$i]["when"] -eq $Name) {
            $cases[$i]["model"] = [ordered]@{
                type = "minecraft:model"
                model = $Model
            }
            $alreadyExists = $true
        }
    }

    if (-not $alreadyExists) {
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

if (-not (Test-Path -LiteralPath $sourceRoot)) {
    throw "Source folder not found: $sourceRoot"
}

Get-ChildItem -Recurse -File -LiteralPath $sourceRoot -Include *.png,*.mcmeta | ForEach-Object {
    $rel = Get-RelativePath -BasePath $sourceRoot -Path $_.FullName
    $target = Join-Path $targetTextureRoot $rel
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $target -Force
}

$converted = 0
$skippedArmor = 0
$skippedNoName = 0

foreach ($propertyFile in Get-ChildItem -Recurse -File -LiteralPath $sourceRoot -Filter "*.properties") {
    $script:currentPropertyPath = $propertyFile.FullName
    $props = Read-PropertiesFile -Path $propertyFile.FullName

    $isArmor = ($props["type"] -eq "armor")
    foreach ($key in $props.Keys) {
        if ($key -match "^texture\..*_layer_[12]") {
            $isArmor = $true
        }
    }
    if ($isArmor) {
        $skippedArmor++
        continue
    }

    $itemValue = $props["matchItems"]
    if ([string]::IsNullOrWhiteSpace($itemValue)) {
        $itemValue = $props["items"]
    }
    if ([string]::IsNullOrWhiteSpace($itemValue)) {
        continue
    }
    $items = @($itemValue -split "\s+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ -replace "^minecraft:", "" })
    if ($items.Count -eq 0) {
        continue
    }
    $item = $items[0]

    $name = $props["nbt.plain.display.Name"]
    if ([string]::IsNullOrWhiteSpace($name)) {
        $name = $props["nbt.display.Name"]
    }
    if ([string]::IsNullOrWhiteSpace($name)) {
        $skippedNoName++
        continue
    }

    $propertyDirRel = Get-RelativePath -BasePath $sourceRoot -Path $propertyFile.DirectoryName
    $modelRelNoExt = Join-Path $propertyDirRel ([IO.Path]::GetFileNameWithoutExtension($propertyFile.Name))
    $modelRelNoExt = $modelRelNoExt.Replace("\", "/")
    $modelId = "monumenta_reborn:item/architects_ring/$Tier/$modelRelNoExt"
    $targetModel = Join-Path $targetModelRoot ($modelRelNoExt.Replace("/", "\") + ".json")

    $textures = Get-TextureMap -Props $props -Item $item -PropertyDirRel $propertyDirRel
    $model = Get-SourceModel -ModelRef $props["model"] -PropertyDirRel $propertyDirRel -Textures $textures
    if (-not (Test-Path -LiteralPath $targetModel)) {
        Write-JsonFile -Path $targetModel -Value $model
    }

    foreach ($matchedItem in $items) {
        Add-ItemCase -Item $matchedItem -Name $name -Model $modelId
    }
    $converted++
}

Get-ChildItem -Recurse -File -LiteralPath $sourceModelsRoot -Filter "*.json" | ForEach-Object {
    $text = Get-Content -Raw -LiteralPath $_.FullName
    if ($text -match "optifine/cit/source_models/" -or $_.FullName -match "\\source_models\\(shields|crossbow_big_gun)") {
        Convert-SourceModelFile -SourceModelPath $_.FullName
    }
}

Write-Host "Tier: $Tier"
Write-Host "Converted item/icon CIT rules: $converted"
Write-Host "Skipped armor layer rules: $skippedArmor"
Write-Host "Skipped rules without names: $skippedNoName"
