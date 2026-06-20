param(
    [switch] $IncludeArmor,
    [switch] $CleanExistingArchitectsRingCases,
    [switch] $IncludeCharmPlaceholders
)

$ErrorActionPreference = "Stop"

$sourceCitRoot = Join-Path $PSScriptRoot "Monumenta1.20.4\assets\minecraft\optifine\cit"
$sourceRoot = Join-Path $sourceCitRoot "architects_ring"
$sourceModelsRoot = Join-Path $sourceCitRoot "source_models"
$targetRoot = Join-Path $PSScriptRoot "Monumenta"
$targetItemsRoot = Join-Path $targetRoot "assets\minecraft\items"
$targetModelsRoot = Join-Path $targetRoot "assets\monumenta_reborn\models\item"
$targetTexturesRoot = Join-Path $targetRoot "assets\monumenta_reborn\textures\item"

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

function Write-JsonFile {
    param(
        [string] $Path,
        [object] $Value
    )

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    $json = $Value | ConvertTo-Json -Depth 100
    Set-Content -LiteralPath $Path -Value $json -Encoding UTF8
}

function Convert-NamespacedRef {
    param([string] $Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $Value
    }

    $value = $Value.Replace("\", "/")
    if ($value.StartsWith("#")) {
        return $value
    }
    if ($value -eq "item/generated") {
        return "minecraft:item/generated"
    }
    if ($value -eq "item/handheld") {
        return "minecraft:item/handheld"
    }
    if ($value.StartsWith("items/")) {
        return "minecraft:item/" + $value.Substring("items/".Length)
    }
    if ($value.StartsWith("optifine/cit/source_models/")) {
        return "monumenta_reborn:item/source_models/" + $value.Substring("optifine/cit/source_models/".Length)
    }
    if ($value.StartsWith("optifine/cit/")) {
        return "monumenta_reborn:item/" + $value.Substring("optifine/cit/".Length)
    }
    if ($value.StartsWith("architects_ring/")) {
        return "monumenta_reborn:item/$value"
    }
    return $Value
}

function Convert-ModelRefs {
    param([object] $Node)

    if ($null -eq $Node) {
        return $null
    }

    if ($Node -is [string]) {
        return Convert-NamespacedRef -Value $Node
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

function Convert-TextureRef {
    param(
        [string] $TextureRef,
        [string] $PropertyDirRel
    )

    if ([string]::IsNullOrWhiteSpace($TextureRef)) {
        return $null
    }

    $normalized = $TextureRef.Replace("\", "/")
    $normalized = $normalized -replace "\.png$", ""
    $normalized = $normalized -replace "^minecraft:", ""
    $normalized = $normalized -replace "^optifine/cit/", ""

    if ($normalized.StartsWith("./")) {
        $normalized = $normalized.Substring(2)
    }

    if ($normalized.StartsWith("architects_ring/")) {
        return "monumenta_reborn:item/$normalized"
    }

    if ($normalized.StartsWith("source_models/")) {
        return "monumenta_reborn:item/$normalized"
    }

    if ($normalized.StartsWith("items/")) {
        return "minecraft:item/" + $normalized.Substring("items/".Length)
    }

    if (-not $normalized.Contains("/")) {
        $normalized = "$($PropertyDirRel.Replace('\', '/'))/$normalized"
    }

    return "monumenta_reborn:item/architects_ring/$normalized"
}

function Get-TextureMap {
    param(
        [hashtable] $Props,
        [string] $Item,
        [string] $PropertyDirRel,
        [string] $PreferredSuffix
    )

    $textures = [ordered]@{}
    $preferredKey = if ([string]::IsNullOrWhiteSpace($PreferredSuffix)) { $null } else { "texture.$PreferredSuffix" }

    if ($preferredKey -and $Props.Contains($preferredKey)) {
        $textures["layer0"] = Convert-TextureRef -TextureRef $Props[$preferredKey] -PropertyDirRel $PropertyDirRel
    } elseif ($Props.Contains("texture.$Item")) {
        $textures["layer0"] = Convert-TextureRef -TextureRef $Props["texture.$Item"] -PropertyDirRel $PropertyDirRel
    } elseif ($Props.Contains("texture")) {
        $textures["layer0"] = Convert-TextureRef -TextureRef $Props["texture"] -PropertyDirRel $PropertyDirRel
    }

    foreach ($key in $Props.Keys) {
        if (-not $key.StartsWith("texture.")) {
            continue
        }

        $suffix = $key.Substring("texture.".Length)
        if ($suffix -match "_overlay$") {
            $textures["layer1"] = Convert-TextureRef -TextureRef $Props[$key] -PropertyDirRel $PropertyDirRel
        }
    }

    if (-not $textures.Contains("layer0")) {
        if ([string]::IsNullOrWhiteSpace($Props["model"])) {
            $baseName = [IO.Path]::GetFileNameWithoutExtension($script:currentPropertyPath)
            $textures["layer0"] = Convert-TextureRef -TextureRef $baseName -PropertyDirRel $PropertyDirRel
        }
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
    $converted = Convert-ModelRefs -Node $sourceModel

    if ($converted.Contains("parent") -and $converted["parent"] -eq "item/generated") {
        $converted["parent"] = "minecraft:item/generated"
    }

    if ($converted.Contains("textures")) {
        foreach ($textureKey in @($Textures.Keys)) {
            $converted["textures"][$textureKey] = $Textures[$textureKey]
        }
        if ($Textures.Contains("layer0") -and $converted["textures"].Contains("particle")) {
            $converted["textures"]["particle"] = $Textures["layer0"]
        }
    } else {
        $converted["textures"] = $Textures
    }

    if ($converted.Contains("overrides")) {
        $converted.Remove("overrides")
    }

    return $converted
}

function Get-ExistingItemDefinition {
    param([string] $Item)

    if ($script:definitionCache.Contains($Item)) {
        return $script:definitionCache[$Item]
    }

    $path = Join-Path $targetItemsRoot "$Item.json"
    if (Test-Path -LiteralPath $path) {
        $definition = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json)
        $script:definitionCache[$Item] = $definition
        return $definition
    }

    $definition = [ordered]@{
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
    $script:definitionCache[$Item] = $definition
    return $definition
}

function New-CustomDataSelect {
    param(
        [string] $Path,
        [object] $Fallback
    )

    $select = [ordered]@{
        type = "minecraft:select"
        property = "monumenta:custom_data"
        path = $Path
    }

    if ($Path -eq "plain.display.Name") {
        $select["fallback_paths"] = @("display.Name")
        $select["matches"] = @()
    } elseif ($Path -eq "display.Lore") {
        $select["fallback_paths"] = @("plain.display.Lore")
        $select["matches"] = @()
    }

    $select["cases"] = @()
    $select["fallback"] = $Fallback
    return $select
}

function Get-SelectKind {
    param([hashtable] $Node)

    if (-not $Node.Contains("type") -or $Node["type"] -ne "minecraft:select") {
        return $null
    }
    if ($Node.Contains("property") -and $Node["property"] -eq "minecraft:component" -and $Node["component"] -eq "minecraft:custom_name") {
        return "component:custom_name"
    }
    if ($Node.Contains("property") -and $Node["property"] -eq "monumenta:custom_data") {
        $path = [string]$Node["path"]
        if ($path -eq "display.Name") {
            $path = "plain.display.Name"
        }
        return "custom_data:$path"
    }
    return $null
}

function Ensure-SelectModel {
    param(
        [object] $Model,
        [string] $Kind,
        [string] $Path
    )

    $modelHash = $Model
    if ($modelHash -is [System.Collections.IDictionary] -and (Get-SelectKind -Node $modelHash) -eq $Kind) {
        if (-not $modelHash.Contains("cases")) {
            $modelHash["cases"] = @()
        }
        return $modelHash
    }

    if ($Kind -eq "component:custom_name") {
        return [ordered]@{
            type = "minecraft:select"
            property = "minecraft:component"
            component = "minecraft:custom_name"
            cases = @()
            fallback = $Model
        }
    }

    return New-CustomDataSelect -Path $Path -Fallback $Model
}

function Ensure-Match {
    param(
        [hashtable] $Select,
        [string] $Value
    )

    if (-not $Select.Contains("matches")) {
        return
    }

    $matches = @($Select["matches"])
    foreach ($match in $matches) {
        if ($match["value"] -eq $Value) {
            $Select["matches"] = $matches
            return
        }
    }

    $matches += [ordered]@{
        contains = $Value
        value = $Value
    }
    $Select["matches"] = $matches
}

function Add-CaseToSelect {
    param(
        [hashtable] $Select,
        [object] $When,
        [object] $Model
    )

    $cases = @($Select["cases"])
    for ($i = 0; $i -lt $cases.Count; $i++) {
        $caseWhen = $cases[$i]["when"]
        if (($caseWhen -is [System.Collections.IEnumerable] -and -not ($caseWhen -is [string]) -and @($caseWhen) -contains $When) -or $caseWhen -eq $When) {
            $cases[$i]["model"] = $Model
            $Select["cases"] = $cases
            return $cases[$i]
        }
    }

    $case = [ordered]@{
        when = $When
        model = $Model
    }
    $cases += $case
    $Select["cases"] = $cases
    return $case
}

function Find-CaseInSelect {
    param(
        [hashtable] $Select,
        [object] $When
    )

    foreach ($case in @($Select["cases"])) {
        $caseWhen = $case["when"]
        if (($caseWhen -is [System.Collections.IEnumerable] -and -not ($caseWhen -is [string]) -and @($caseWhen) -contains $When) -or $caseWhen -eq $When) {
            return $case
        }
    }

    return $null
}

function Add-ConditionsToSelect {
    param(
        [hashtable] $Select,
        [object[]] $Conditions,
        [object] $Model
    )

    if ($Conditions.Count -eq 0) {
        return
    }

    $select = $Select

    for ($i = 0; $i -lt $Conditions.Count; $i++) {
        $condition = $Conditions[$i]
        if ($condition.Kind -eq "custom_data:plain.display.Name" -or $condition.Kind -eq "custom_data:display.Lore") {
            Ensure-Match -Select $select -Value $condition.Value
        }

        if ($i -eq $Conditions.Count - 1) {
            Add-CaseToSelect -Select $select -When $condition.Value -Model $Model | Out-Null
        } else {
            $next = $Conditions[$i + 1]
            $case = Find-CaseInSelect -Select $select -When $condition.Value
            if ($null -eq $case) {
                $fallback = $select["fallback"]
                $nested = New-CustomDataSelect -Path $next.Path -Fallback $fallback
                $case = Add-CaseToSelect -Select $select -When $condition.Value -Model $nested
            }
            $case["model"] = Ensure-SelectModel -Model $case["model"] -Kind $next.Kind -Path $next.Path
            $select = $case["model"]
        }
    }
}

function Add-RuleModelToModel {
    param(
        [object] $CurrentModel,
        [object[]] $Conditions,
        [object] $Model
    )

    if ($Conditions.Count -eq 0) {
        return $Model
    }

    $first = $Conditions[0]
    $currentIsSelect = ($CurrentModel -is [System.Collections.IDictionary] -and $CurrentModel.Contains("type") -and $CurrentModel["type"] -eq "minecraft:select")
    $currentKind = if ($currentIsSelect) { Get-SelectKind -Node $CurrentModel } else { $null }

    if ($currentKind -eq $first.Kind) {
        Add-ConditionsToSelect -Select $CurrentModel -Conditions $Conditions -Model $Model
        return $CurrentModel
    }

    if ($currentIsSelect -and $first.Kind -ne "custom_data:Monumenta.PlayerModified.Infusions.Hope.Infuser") {
        $CurrentModel["fallback"] = Add-RuleModelToModel -CurrentModel $CurrentModel["fallback"] -Conditions $Conditions -Model $Model
        return $CurrentModel
    }

    $select = Ensure-SelectModel -Model $CurrentModel -Kind $first.Kind -Path $first.Path
    Add-ConditionsToSelect -Select $select -Conditions $Conditions -Model $Model
    return $select
}

function Add-RuleModel {
    param(
        [hashtable] $Definition,
        [object[]] $Conditions,
        [object] $Model
    )

    $Definition["model"] = Add-RuleModelToModel -CurrentModel $Definition["model"] -Conditions $Conditions -Model $Model
}

function Get-Conditions {
    param([hashtable] $Props)

    $conditions = @()

    if ($Props.Contains("nbt.Monumenta.PlayerModified.Infusions.Hope.Infuser")) {
        $conditions += [pscustomobject]@{
            Kind = "custom_data:Monumenta.PlayerModified.Infusions.Hope.Infuser"
            Path = "Monumenta.PlayerModified.Infusions.Hope.Infuser"
            Value = $Props["nbt.Monumenta.PlayerModified.Infusions.Hope.Infuser"]
        }
    }

    if ($Props.Contains("nbt.Monumenta.PlayerModified.Infusions.Hexed.Level")) {
        $conditions += [pscustomobject]@{
            Kind = "custom_data:Monumenta.PlayerModified.Infusions.Hexed.Level"
            Path = "Monumenta.PlayerModified.Infusions.Hexed.Level"
            Value = $Props["nbt.Monumenta.PlayerModified.Infusions.Hexed.Level"]
        }
    }

    $name = $Props["nbt.plain.display.Name"]
    if ([string]::IsNullOrWhiteSpace($name)) {
        $name = $Props["nbt.display.Name"]
    }
    if (-not [string]::IsNullOrWhiteSpace($name)) {
        $conditions += [pscustomobject]@{
            Kind = "custom_data:plain.display.Name"
            Path = "plain.display.Name"
            Value = $name
        }
    }

    foreach ($path in @("CHARGES", "BlockEntityTag.Items.count", "Monumenta.PlayerModified.RepeaterAmmo", "Monumenta.Tier", "Monumenta.CharmPower")) {
        $key = "nbt.$path"
        if ($Props.Contains($key)) {
            $conditions += [pscustomobject]@{
                Kind = "custom_data:$path"
                Path = $path
                Value = $Props[$key]
            }
        }
    }

    if ($Props.Contains("nbt.plain.display.Lore.*")) {
        $conditions += [pscustomobject]@{
            Kind = "custom_data:display.Lore"
            Path = "display.Lore"
            Value = $Props["nbt.plain.display.Lore.*"]
        }
    }

    return $conditions
}

function New-ModelMapping {
    param([string] $ModelId)

    return [ordered]@{
        type = "minecraft:model"
        model = $ModelId
    }
}

function ModelContainsArchitectsRingRef {
    param([object] $Node)

    if ($null -eq $Node) {
        return $false
    }

    if ($Node -is [string]) {
        return $Node.StartsWith("monumenta_reborn:item/architects_ring/")
    }

    if ($Node -is [System.Collections.IEnumerable] -and -not ($Node -is [string]) -and -not ($Node -is [pscustomobject]) -and -not ($Node -is [System.Collections.IDictionary])) {
        foreach ($item in $Node) {
            if (ModelContainsArchitectsRingRef -Node $item) {
                return $true
            }
        }
        return $false
    }

    if ($Node -is [pscustomobject] -or $Node -is [System.Collections.IDictionary]) {
        $props = if ($Node -is [System.Collections.IDictionary]) { $Node.Keys | ForEach-Object { [pscustomobject]@{ Name = $_; Value = $Node[$_] } } } else { $Node.PSObject.Properties }
        foreach ($property in $props) {
            if (ModelContainsArchitectsRingRef -Node $property.Value) {
                return $true
            }
        }
    }

    return $false
}

function Remove-ArchitectsRingCases {
    param([object] $Node)

    if ($null -eq $Node) {
        return $null
    }

    if ($Node -is [System.Collections.IDictionary]) {
        if ($Node.Contains("type") -and $Node["type"] -eq "minecraft:select" -and $Node.Contains("cases")) {
            $keptCases = @()
            foreach ($case in @($Node["cases"])) {
                if ($case -isnot [System.Collections.IDictionary]) {
                    $keptCases += $case
                    continue
                }
                if (-not (ModelContainsArchitectsRingRef -Node $case["model"])) {
                    $case["model"] = Remove-ArchitectsRingCases -Node $case["model"]
                    $keptCases += $case
                }
            }
            $Node["cases"] = $keptCases
        }

        foreach ($key in @($Node.Keys)) {
            if ($key -ne "cases") {
                $Node[$key] = Remove-ArchitectsRingCases -Node $Node[$key]
            }
        }
        return $Node
    }

    if ($Node -is [System.Collections.IEnumerable] -and -not ($Node -is [string])) {
        $items = @()
        foreach ($item in $Node) {
            $items += Remove-ArchitectsRingCases -Node $item
        }
        return ,$items
    }

    return $Node
}

function New-BowMapping {
    param(
        [string] $BaseModelId,
        [hashtable] $StateModels
    )

    $entries = @()
    foreach ($state in @(
        @{ Suffix = "bow_pulling_1"; Threshold = 0.35 },
        @{ Suffix = "bow_pulling_2"; Threshold = 0.55 },
        @{ Suffix = "bow_pulling_3"; Threshold = 0.75 },
        @{ Suffix = "bow_pulling_4"; Threshold = 0.95 }
    )) {
        if ($StateModels.Contains($state.Suffix)) {
            $entries += [ordered]@{
                threshold = $state.Threshold
                model = New-ModelMapping -ModelId $StateModels[$state.Suffix]
            }
        }
    }

    $pulling0 = if ($StateModels.Contains("bow_pulling_0")) { $StateModels["bow_pulling_0"] } else { $BaseModelId }
    return [ordered]@{
        type = "minecraft:condition"
        property = "minecraft:using_item"
        on_false = New-ModelMapping -ModelId $BaseModelId
        on_true = [ordered]@{
            type = "minecraft:range_dispatch"
            property = "minecraft:use_duration"
            scale = 0.05
            entries = $entries
            fallback = New-ModelMapping -ModelId $pulling0
        }
    }
}

function New-CrossbowMapping {
    param(
        [string] $BaseModelId,
        [hashtable] $StateModels
    )

    $standby = if ($StateModels.Contains("crossbow_standby")) { $StateModels["crossbow_standby"] } else { $BaseModelId }
    $pull0 = if ($StateModels.Contains("crossbow_pulling_0")) { $StateModels["crossbow_pulling_0"] } else { $standby }
    $pull1 = if ($StateModels.Contains("crossbow_pulling_1")) { $StateModels["crossbow_pulling_1"] } else { $pull0 }
    $pull2 = if ($StateModels.Contains("crossbow_pulling_2")) { $StateModels["crossbow_pulling_2"] } else { $pull1 }
    $arrow = if ($StateModels.Contains("crossbow_arrow")) { $StateModels["crossbow_arrow"] } else { $standby }
    $firework = if ($StateModels.Contains("crossbow_firework")) { $StateModels["crossbow_firework"] } else { $arrow }

    return [ordered]@{
        type = "minecraft:select"
        property = "minecraft:charge_type"
        cases = @(
            [ordered]@{ when = "arrow"; model = New-ModelMapping -ModelId $arrow },
            [ordered]@{ when = "rocket"; model = New-ModelMapping -ModelId $firework }
        )
        fallback = [ordered]@{
            type = "minecraft:condition"
            property = "minecraft:using_item"
            on_false = New-ModelMapping -ModelId $standby
            on_true = [ordered]@{
                type = "minecraft:range_dispatch"
                property = "minecraft:crossbow/pull"
                entries = @(
                    [ordered]@{ threshold = 0.58; model = New-ModelMapping -ModelId $pull1 },
                    [ordered]@{ threshold = 1; model = New-ModelMapping -ModelId $pull2 }
                )
                fallback = New-ModelMapping -ModelId $pull0
            }
        }
    }
}

function Convert-CitRule {
    param([IO.FileInfo] $PropertyFile)

    $script:currentPropertyPath = $PropertyFile.FullName
    $props = Read-PropertiesFile -Path $PropertyFile.FullName

    if ($props["type"] -eq "armor" -and -not $IncludeArmor) {
        $script:skippedArmor++
        return
    }

    if ($props["type"] -eq "armor") {
        $script:skippedArmor++
        return
    }

    $itemValue = $props["matchItems"]
    if ([string]::IsNullOrWhiteSpace($itemValue)) {
        $itemValue = $props["items"]
    }
    if ([string]::IsNullOrWhiteSpace($itemValue)) {
        $script:skippedNoItem++
        return
    }

    $items = @($itemValue -split "\s+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ -replace "^minecraft:", "" })
    if ($items.Count -eq 0) {
        $script:skippedNoItem++
        return
    }

    $conditions = @(Get-Conditions -Props $props)
    if ($conditions.Count -eq 0) {
        $script:skippedNoCondition++
        return
    }

    $propertyDirRel = Get-RelativePath -BasePath $sourceRoot -Path $PropertyFile.DirectoryName
    if (-not $IncludeCharmPlaceholders -and $propertyDirRel.StartsWith("charm\placeholders")) {
        $script:skippedCharmPlaceholders++
        return
    }

    $modelRelNoExt = Join-Path $propertyDirRel ([IO.Path]::GetFileNameWithoutExtension($PropertyFile.Name))
    $modelRelNoExt = $modelRelNoExt.Replace("\", "/")
    $modelId = "monumenta_reborn:item/architects_ring/$modelRelNoExt"
    $targetModelPath = Join-Path $targetModelsRoot ("architects_ring\" + $modelRelNoExt.Replace("/", "\") + ".json")

    $baseTextures = Get-TextureMap -Props $props -Item $items[0] -PropertyDirRel $propertyDirRel -PreferredSuffix $null
    $model = Get-SourceModel -ModelRef $props["model"] -PropertyDirRel $propertyDirRel -Textures $baseTextures
    Write-JsonFile -Path $targetModelPath -Value $model

    $stateModels = @{}
    foreach ($state in @(
        "bow_pulling_0", "bow_pulling_1", "bow_pulling_2", "bow_pulling_3", "bow_pulling_4",
        "crossbow_standby", "crossbow_pulling_0", "crossbow_pulling_1", "crossbow_pulling_2",
        "crossbow_arrow", "crossbow_firework"
    )) {
        $textureKey = "texture.$state"
        $modelKey = "model.$state"
        if (-not $props.Contains($textureKey) -and -not $props.Contains($modelKey)) {
            continue
        }

        $stateRel = "$modelRelNoExt" + "_" + ($state -replace "^bow_", "" -replace "^crossbow_", "")
        $stateModelId = "monumenta_reborn:item/architects_ring/$stateRel"
        $stateModels[$state] = $stateModelId
        $stateTextures = Get-TextureMap -Props $props -Item $items[0] -PropertyDirRel $propertyDirRel -PreferredSuffix $state
        $stateModelRef = if ($props.Contains($modelKey)) { $props[$modelKey] } else { $props["model"] }
        $stateModel = Get-SourceModel -ModelRef $stateModelRef -PropertyDirRel $propertyDirRel -Textures $stateTextures
        Write-JsonFile -Path (Join-Path $targetModelsRoot ("architects_ring\" + $stateRel.Replace("/", "\") + ".json")) -Value $stateModel
    }

    $mapping = New-ModelMapping -ModelId $modelId
    if ($items[0] -eq "bow" -and ($stateModels.Keys | Where-Object { $_.StartsWith("bow_") }).Count -gt 0) {
        $mapping = New-BowMapping -BaseModelId $modelId -StateModels $stateModels
    } elseif ($items[0] -eq "crossbow" -and ($stateModels.Keys | Where-Object { $_.StartsWith("crossbow_") }).Count -gt 0) {
        $mapping = New-CrossbowMapping -BaseModelId $modelId -StateModels $stateModels
    }

    foreach ($item in $items) {
        $definition = Get-ExistingItemDefinition -Item $item
        Add-RuleModel -Definition $definition -Conditions $conditions -Model $mapping
        $definition["oversized_in_gui"] = $true
        $script:itemFiles[$item] = $true
    }

    $script:convertedRules++
}

if (-not (Test-Path -LiteralPath $sourceRoot)) {
    throw "Source folder not found: $sourceRoot"
}

$copiedAssets = 0
foreach ($file in Get-ChildItem -Recurse -File -LiteralPath $sourceRoot -Include *.png,*.mcmeta) {
    $rel = Get-RelativePath -BasePath $sourceRoot -Path $file.FullName
    $target = Join-Path $targetTexturesRoot ("architects_ring\" + $rel)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
    Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    $copiedAssets++
}

$convertedRules = 0
$skippedArmor = 0
$skippedNoItem = 0
$skippedNoCondition = 0
$skippedCharmPlaceholders = 0
$itemFiles = @{}
$definitionCache = @{}

if ($CleanExistingArchitectsRingCases) {
    foreach ($itemFile in Get-ChildItem -LiteralPath $targetItemsRoot -Filter "*.json") {
        $definition = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $itemFile.FullName | ConvertFrom-Json)
        $definition["model"] = Remove-ArchitectsRingCases -Node $definition["model"]
        $definitionCache[[IO.Path]::GetFileNameWithoutExtension($itemFile.Name)] = $definition
    }
}

foreach ($propertyFile in Get-ChildItem -Recurse -File -LiteralPath $sourceRoot -Filter "*.properties") {
    Convert-CitRule -PropertyFile $propertyFile
}

foreach ($item in $itemFiles.Keys) {
    Write-JsonFile -Path (Join-Path $targetItemsRoot "$item.json") -Value $definitionCache[$item]
}

Write-Host "Copied architects_ring texture assets: $copiedAssets"
Write-Host "Converted architects_ring item rules: $convertedRules"
Write-Host "Touched item definition files: $($itemFiles.Count)"
Write-Host "Skipped armor rules: $skippedArmor"
Write-Host "Skipped rules without items: $skippedNoItem"
Write-Host "Skipped rules without supported nbt conditions: $skippedNoCondition"
Write-Host "Skipped charm placeholder rules: $skippedCharmPlaceholders"
