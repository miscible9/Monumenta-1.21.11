$ErrorActionPreference = "Stop"

$sourceRoot = Join-Path $PSScriptRoot "Monumenta1.20.4\assets\minecraft\optifine\cit\architects_ring"
$targetItemsRoot = Join-Path $PSScriptRoot "Monumenta\assets\minecraft\items"
$targetModelsRoot = Join-Path $PSScriptRoot "Monumenta\assets\monumenta_reborn\models\item"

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

    return [Uri]::UnescapeDataString(([Uri]$baseFull).MakeRelativeUri([Uri]$pathFull).ToString()).Replace("/", "\")
}

function New-ModelMapping {
    param([string] $ModelId)

    return [ordered]@{
        type = "minecraft:model"
        model = $ModelId
    }
}

function New-LegacyNameSelect {
    param([object] $Fallback)

    return [ordered]@{
        type = "minecraft:select"
        property = "monumenta:custom_data"
        path = "plain.display.Name"
        fallback_paths = @("display.Name")
        matches = @()
        cases = @()
        fallback = $Fallback
    }
}

function New-NameSelect {
    param([object] $Fallback)

    return [ordered]@{
        type = "minecraft:select"
        property = "minecraft:component"
        component = "minecraft:custom_name"
        cases = @()
        fallback = New-LegacyNameSelect -Fallback $Fallback
    }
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
        cases = @()
        fallback = $Fallback
    }

    if ($Path -eq "display.Lore") {
        $select["fallback_paths"] = @("plain.display.Lore")
        $select["matches"] = @()
    }

    return $select
}

function Is-HopeSelect {
    param([object] $Node)

    return ($Node -is [System.Collections.IDictionary] -and
        $Node.Contains("type") -and $Node["type"] -eq "minecraft:select" -and
        $Node.Contains("property") -and $Node["property"] -eq "monumenta:custom_data" -and
        $Node.Contains("path") -and $Node["path"] -eq "Monumenta.PlayerModified.Infusions.Hope.Infuser")
}

function Ensure-HopeSelect {
    param([System.Collections.IDictionary] $Definition)

    if (Is-HopeSelect -Node $Definition["model"]) {
        if (-not $Definition["model"].Contains("cases")) {
            $Definition["model"]["cases"] = @()
        }
        return $Definition["model"]
    }

    $Definition["model"] = [ordered]@{
        type = "minecraft:select"
        property = "monumenta:custom_data"
        path = "Monumenta.PlayerModified.Infusions.Hope.Infuser"
        matches = @()
        cases = @()
        fallback = $Definition["model"]
    }
    return $Definition["model"]
}

function Find-Case {
    param(
        [System.Collections.IDictionary] $Select,
        [string] $When
    )

    foreach ($case in @($Select["cases"])) {
        if ($case["when"] -eq $When) {
            return $case
        }
    }

    return $null
}

function Set-CaseModel {
    param(
        [System.Collections.IDictionary] $Select,
        [string] $When,
        [object] $Model
    )

    $cases = @($Select["cases"])
    for ($i = 0; $i -lt $cases.Count; $i++) {
        if ($cases[$i]["when"] -eq $When) {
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

function Add-Match {
    param(
        [System.Collections.IDictionary] $Select,
        [string] $Name
    )

    if (-not $Select.Contains("matches")) {
        $Select["matches"] = @()
    }

    $matches = @($Select["matches"])
    foreach ($match in $matches) {
        if ($null -eq $match) {
            continue
        }
        if ($match["value"] -eq $Name) {
            $Select["matches"] = $matches
            return
        }
    }

    $matches += [ordered]@{
        contains = $Name
        value = $Name
    }
    $Select["matches"] = $matches
}

function Is-LegacyNameSelect {
    param([object] $Node)

    return ($Node -is [System.Collections.IDictionary] -and
        $Node.Contains("type") -and $Node["type"] -eq "minecraft:select" -and
        $Node.Contains("property") -and $Node["property"] -eq "monumenta:custom_data" -and
        $Node.Contains("path") -and $Node["path"] -eq "plain.display.Name")
}

function Is-ComponentNameSelect {
    param([object] $Node)

    return ($Node -is [System.Collections.IDictionary] -and
        $Node.Contains("type") -and $Node["type"] -eq "minecraft:select" -and
        $Node.Contains("property") -and $Node["property"] -eq "minecraft:component" -and
        $Node.Contains("component") -and $Node["component"] -eq "minecraft:custom_name")
}

function Get-LegacyNameSelect {
    param([object] $Node)

    if (Is-LegacyNameSelect -Node $Node) {
        return $Node
    }

    $isComponentNameSelect = Is-ComponentNameSelect -Node $Node
    $hasLegacyFallback = ($Node -is [System.Collections.IDictionary] -and
        $Node.Contains("fallback") -and
        (Is-LegacyNameSelect -Node $Node["fallback"]))
    if ($isComponentNameSelect -and $hasLegacyFallback) {
        return $Node["fallback"]
    }

    return $null
}

function Add-NameCase {
    param(
        [System.Collections.IDictionary] $NameSelect,
        [string] $Name,
        [object[]] $ExtraConditions,
        [object] $RuleModel
    )

    if ($NameSelect.Contains("matches")) {
        Add-Match -Select $NameSelect -Name $Name
    }

    $nameCases = @($NameSelect["cases"])
    for ($i = 0; $i -lt $nameCases.Count; $i++) {
        if ($nameCases[$i]["when"] -eq $Name) {
            if ($ExtraConditions.Count -eq 0) {
                $nameCases[$i]["model"] = Set-BaseFallback -Model $nameCases[$i]["model"] -BaseModel $RuleModel
            } else {
                $nameCases[$i]["model"] = Add-ConditionModel -CurrentModel $nameCases[$i]["model"] -Conditions $ExtraConditions -RuleModel $RuleModel
            }
            $NameSelect["cases"] = $nameCases
            return
        }
    }

    $caseModel = if ($ExtraConditions.Count -eq 0) {
        $RuleModel
    } else {
        Add-ConditionModel -CurrentModel $NameSelect["fallback"] -Conditions $ExtraConditions -RuleModel $RuleModel
    }

    $nameCases += [ordered]@{
        when = $Name
        model = $caseModel
    }
    $NameSelect["cases"] = $nameCases
}

function Is-CustomDataSelectForPath {
    param(
        [object] $Node,
        [string] $Path
    )

    return ($Node -is [System.Collections.IDictionary] -and
        $Node.Contains("type") -and $Node["type"] -eq "minecraft:select" -and
        $Node.Contains("property") -and $Node["property"] -eq "monumenta:custom_data" -and
        $Node.Contains("path") -and $Node["path"] -eq $Path)
}

function Set-BaseFallback {
    param(
        [object] $Model,
        [object] $BaseModel
    )

    if ($Model -is [System.Collections.IDictionary] -and
        $Model.Contains("type") -and $Model["type"] -eq "minecraft:select" -and
        $Model.Contains("property") -and $Model["property"] -eq "monumenta:custom_data") {
        $Model["fallback"] = $BaseModel
        return $Model
    }

    return $BaseModel
}

function Add-ConditionModel {
    param(
        [object] $CurrentModel,
        [object[]] $Conditions,
        [object] $RuleModel
    )

    if ($Conditions.Count -eq 0) {
        return $RuleModel
    }

    $condition = $Conditions[0]
    if (Is-CustomDataSelectForPath -Node $CurrentModel -Path $condition.Path) {
        $select = $CurrentModel
    } else {
        $select = New-CustomDataSelect -Path $condition.Path -Fallback $CurrentModel
    }

    if ($select.Contains("matches")) {
        Add-Match -Select $select -Name $condition.Value
    }

    if ($Conditions.Count -eq 1) {
        Set-CaseModel -Select $select -When $condition.Value -Model $RuleModel | Out-Null
        return $select
    }

    $case = Find-Case -Select $select -When $condition.Value
    if ($null -eq $case) {
        $next = Add-ConditionModel -CurrentModel $select["fallback"] -Conditions $Conditions[1..($Conditions.Count - 1)] -RuleModel $RuleModel
        Set-CaseModel -Select $select -When $condition.Value -Model $next | Out-Null
    } else {
        $case["model"] = Add-ConditionModel -CurrentModel $case["model"] -Conditions $Conditions[1..($Conditions.Count - 1)] -RuleModel $RuleModel
    }

    return $select
}

function New-CrossbowMapping {
    param(
        [string] $BaseModelId,
        [string] $ModelRel
    )

    $states = @{}
    foreach ($suffix in @("standby", "pulling_0", "pulling_1", "pulling_2", "arrow", "firework")) {
        $stateModelId = "monumenta_reborn:item/architects_ring/$($ModelRel)_$suffix"
        $statePath = Join-Path $targetModelsRoot ("architects_ring\" + "$($ModelRel)_$suffix.json".Replace("/", "\"))
        if (Test-Path -LiteralPath $statePath) {
            $states[$suffix] = $stateModelId
        }
    }

    if ($states.Count -eq 0) {
        return New-ModelMapping -ModelId $BaseModelId
    }

    $standby = if ($states.Contains("standby")) { $states["standby"] } else { $BaseModelId }
    $pull0 = if ($states.Contains("pulling_0")) { $states["pulling_0"] } else { $standby }
    $pull1 = if ($states.Contains("pulling_1")) { $states["pulling_1"] } else { $pull0 }
    $pull2 = if ($states.Contains("pulling_2")) { $states["pulling_2"] } else { $pull1 }
    $arrow = if ($states.Contains("arrow")) { $states["arrow"] } else { $standby }
    $firework = if ($states.Contains("firework")) { $states["firework"] } else { $arrow }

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

function New-RuleMapping {
    param(
        [string] $Item,
        [string] $ModelId,
        [string] $ModelRel
    )

    if ($Item -eq "crossbow") {
        return New-CrossbowMapping -BaseModelId $ModelId -ModelRel $ModelRel
    }

    return New-ModelMapping -ModelId $ModelId
}

function Normalize-HopeSelectMatches {
    param([object] $Node)

    if ($null -eq $Node) {
        return
    }

    if ($Node -is [System.Collections.IDictionary]) {
        if (Is-HopeSelect -Node $Node) {
            if (-not $Node.Contains("matches")) {
                $Node["matches"] = @()
            }

            foreach ($case in @($Node["cases"])) {
                $when = [string]$case["when"]
                if (-not [string]::IsNullOrWhiteSpace($when)) {
                    Add-Match -Select $Node -Name $when
                }
            }
        }

        foreach ($key in @($Node.Keys)) {
            Normalize-HopeSelectMatches -Node $Node[$key]
        }
        return
    }

    if ($Node -is [System.Collections.IEnumerable] -and -not ($Node -is [string])) {
        foreach ($item in $Node) {
            Normalize-HopeSelectMatches -Node $item
        }
    }
}

function Add-HopeCase {
    param(
        [System.Collections.IDictionary] $Definition,
        [string] $Uuid,
        [string] $Name,
        [object[]] $ExtraConditions,
        [object] $RuleModel
    )

    $hope = Ensure-HopeSelect -Definition $Definition
    if (-not $hope.Contains("matches")) {
        $hope["matches"] = @()
    }
    Add-Match -Select $hope -Name $Uuid

    $uuidCase = Find-Case -Select $hope -When $Uuid

    if ($null -eq $uuidCase) {
        $nameSelect = New-NameSelect -Fallback $hope["fallback"]
        $uuidCase = [ordered]@{
            when = $Uuid
            model = $nameSelect
        }
        $cases = @($hope["cases"])
        $cases += $uuidCase
        $hope["cases"] = $cases
    } elseif (-not ($uuidCase["model"] -is [System.Collections.IDictionary]) -or
        -not $uuidCase["model"].Contains("type") -or
        $uuidCase["model"]["type"] -ne "minecraft:select" -or
        -not ((Is-ComponentNameSelect -Node $uuidCase["model"]) -or (Is-LegacyNameSelect -Node $uuidCase["model"]))) {
        $uuidCase["model"] = New-NameSelect -Fallback $hope["fallback"]
    } elseif (Is-LegacyNameSelect -Node $uuidCase["model"]) {
        $legacySelect = $uuidCase["model"]
        $uuidCase["model"] = [ordered]@{
            type = "minecraft:select"
            property = "minecraft:component"
            component = "minecraft:custom_name"
            cases = @()
            fallback = $legacySelect
        }
    }

    $nameSelect = $uuidCase["model"]
    Add-NameCase -NameSelect $nameSelect -Name $Name -ExtraConditions $ExtraConditions -RuleModel $RuleModel

    $legacyNameSelect = Get-LegacyNameSelect -Node $nameSelect
    if ($null -ne $legacyNameSelect) {
        Add-NameCase -NameSelect $legacyNameSelect -Name $Name -ExtraConditions $ExtraConditions -RuleModel $RuleModel
    }
}

$cache = @{}
$added = 0
$skipped = 0

foreach ($propertyFile in Get-ChildItem -LiteralPath $sourceRoot -Recurse -Filter "*.properties") {
    $props = Read-PropertiesFile -Path $propertyFile.FullName
    if (-not $props.Contains("nbt.Monumenta.PlayerModified.Infusions.Hope.Infuser")) {
        continue
    }
    if ($props["type"] -eq "armor") {
        $skipped++
        continue
    }

    $itemValue = $props["matchItems"]
    if ([string]::IsNullOrWhiteSpace($itemValue)) {
        $itemValue = $props["items"]
    }
    if ([string]::IsNullOrWhiteSpace($itemValue)) {
        $skipped++
        continue
    }

    $name = $props["nbt.plain.display.Name"]
    if ([string]::IsNullOrWhiteSpace($name)) {
        $name = $props["nbt.display.Name"]
    }
    if ([string]::IsNullOrWhiteSpace($name)) {
        $skipped++
        continue
    }

    $rel = (Get-RelativePath -BasePath $sourceRoot -Path $propertyFile.FullName) -replace "\.properties$", ""
    $modelRel = $rel.Replace('\', '/')
    $modelId = "monumenta_reborn:item/architects_ring/$modelRel"
    $items = @($itemValue -split "\s+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ -replace "^minecraft:", "" })

    $extraConditions = @()
    foreach ($path in @("BlockEntityTag.Items.count", "Monumenta.PlayerModified.RepeaterAmmo")) {
        $key = "nbt.$path"
        if ($props.Contains($key)) {
            $extraConditions += [pscustomobject]@{
                Path = $path
                Value = $props[$key]
            }
        }
    }
    if ($props.Contains("nbt.plain.display.Lore.*")) {
        $extraConditions += [pscustomobject]@{
            Path = "display.Lore"
            Value = $props["nbt.plain.display.Lore.*"]
        }
    }

    foreach ($item in $items) {
        if (-not $cache.Contains($item)) {
            $path = Join-Path $targetItemsRoot "$item.json"
            if (Test-Path -LiteralPath $path) {
                $cache[$item] = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json)
            } else {
                $cache[$item] = [ordered]@{
                    model = New-ModelMapping -ModelId "minecraft:item/$item"
                }
            }
        }

        $ruleModel = New-RuleMapping -Item $item -ModelId $modelId -ModelRel $modelRel
        Add-HopeCase -Definition $cache[$item] -Uuid $props["nbt.Monumenta.PlayerModified.Infusions.Hope.Infuser"] -Name $name -ExtraConditions $extraConditions -RuleModel $ruleModel
        $cache[$item]["oversized_in_gui"] = $true
        $added++
    }
}

foreach ($item in $cache.Keys) {
    Normalize-HopeSelectMatches -Node $cache[$item]["model"]
    $cache[$item] | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath (Join-Path $targetItemsRoot "$item.json") -Encoding UTF8
}

Write-Host "Restored architects_ring Hope cases: $added"
Write-Host "Touched item definition files: $($cache.Count)"
Write-Host "Skipped Hope rules: $skipped"
