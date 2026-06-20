$ErrorActionPreference = "Stop"

$sourceRoot = Join-Path $PSScriptRoot "Monumenta1.20.4\assets\minecraft\optifine\cit\architects_ring"
$targetItemsRoot = Join-Path $PSScriptRoot "Monumenta\assets\minecraft\items"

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

function New-NameSelect {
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

function Is-NameSelect {
    param([object] $Node)

    return ($Node -is [System.Collections.IDictionary] -and
        $Node.Contains("type") -and $Node["type"] -eq "minecraft:select" -and
        $Node.Contains("property") -and $Node["property"] -eq "monumenta:custom_data" -and
        ($Node["path"] -eq "plain.display.Name" -or $Node["path"] -eq "display.Name"))
}

function Ensure-Match {
    param(
        [hashtable] $Select,
        [string] $Name
    )

    $matches = @($Select["matches"])
    foreach ($match in $matches) {
        if ($match["value"] -eq $Name) {
            $Select["matches"] = $matches
            return
        }
    }
    $matches += [ordered]@{ contains = $Name; value = $Name }
    $Select["matches"] = $matches
}

function Add-NameCase {
    param(
        [hashtable] $Definition,
        [string] $Name,
        [string] $ModelId
    )

    if (-not (Is-NameSelect -Node $Definition["model"])) {
        $Definition["model"] = New-NameSelect -Fallback $Definition["model"]
    }

    $select = $Definition["model"]
    Ensure-Match -Select $select -Name $Name
    $cases = @($select["cases"])
    for ($i = 0; $i -lt $cases.Count; $i++) {
        if ($cases[$i]["when"] -eq $Name) {
            $cases[$i]["model"] = [ordered]@{ type = "minecraft:model"; model = $ModelId }
            $select["cases"] = $cases
            return
        }
    }

    $cases += [ordered]@{
        when = $Name
        model = [ordered]@{ type = "minecraft:model"; model = $ModelId }
    }
    $select["cases"] = $cases
}

$cache = @{}
$added = 0
$skipped = 0

foreach ($propertyFile in Get-ChildItem -LiteralPath $sourceRoot -Recurse -Filter "*.properties") {
    $rel = Get-RelativePath -BasePath $sourceRoot -Path $propertyFile.FullName
    if ($rel.StartsWith("charm\placeholders\")) {
        $skipped++
        continue
    }

    $props = Read-PropertiesFile -Path $propertyFile.FullName
    if ($props["type"] -eq "armor") {
        $skipped++
        continue
    }

    $nbtKeys = @($props.Keys | Where-Object { $_.StartsWith("nbt.") })
    if ($nbtKeys.Count -ne 1 -or (-not $props.Contains("nbt.plain.display.Name") -and -not $props.Contains("nbt.display.Name"))) {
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

    $modelRel = ($rel -replace '\.properties$', '').Replace("\", "/")
    $modelId = "monumenta_reborn:item/architects_ring/$modelRel"
    $items = @($itemValue -split "\s+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_ -replace "^minecraft:", "" })

    foreach ($item in $items) {
        if (-not $cache.Contains($item)) {
            $path = Join-Path $targetItemsRoot "$item.json"
            if (Test-Path -LiteralPath $path) {
                $cache[$item] = ConvertTo-OrderedHashtable -Value (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json)
            } else {
                $cache[$item] = [ordered]@{
                    model = [ordered]@{ type = "minecraft:model"; model = "minecraft:item/$item" }
                }
            }
        }
        Add-NameCase -Definition $cache[$item] -Name $name -ModelId $modelId
        $cache[$item]["oversized_in_gui"] = $true
        $added++
    }
}

foreach ($item in $cache.Keys) {
    $cache[$item] | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath (Join-Path $targetItemsRoot "$item.json") -Encoding UTF8
}

Write-Host "Added simple architects_ring name cases: $added"
Write-Host "Skipped rules: $skipped"
