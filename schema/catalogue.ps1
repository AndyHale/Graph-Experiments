param(
    [string]$Spec = (Join-Path $PSScriptRoot 'technical-core-schema.yaml'),
    [ValidateSet('core-only','core-plus-mainframe')]
    [string]$Model = 'core-only',
    [string]$MainframeSpec = (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml'),
    [switch]$Load
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module powershell-yaml -MinimumVersion 0.4.12 -ErrorAction Stop
. (Join-Path $PSScriptRoot '..\scripts\graph-helpers.ps1')

$Catalogue = 'code-schema:core'
$Container = 'code-schema-design'
$Database = 'code-schema'
$Identifier = '^[A-Za-z][A-Za-z0-9_]*$'
$Pattern = '^\(:([A-Za-z][A-Za-z0-9_]*)\)-\[:([A-Z][A-Z0-9_]*)\]->\(:([A-Za-z][A-Za-z0-9_]*)\)$'
$Types = @('string', 'boolean', 'integer', 'float', 'datetime', 'duration', 'list[string]')

function Assert-Fields($Value, [string[]]$Allowed, [string]$Context) {
    Assert ($Value -is [System.Collections.IDictionary]) "$Context must be a mapping"
    foreach ($key in $Value.Keys) {
        Assert ($key -is [string] -and $key -cin $Allowed) "Unknown field in ${Context}: $key"
    }
}

function Assert-Description($Value, [string]$Context) {
    Assert ($Value -is [System.Collections.IDictionary]) "$Context must be a mapping"
    Assert ($Value.Contains('description') -and $Value.description -is [string] -and
        -not [string]::IsNullOrWhiteSpace($Value.description)) "$Context requires a description"
}

function Assert-Properties($Value, [string]$Context) {
    Assert ($Value -is [System.Collections.IDictionary]) "$Context properties must be a mapping"
    foreach ($name in $Value.Keys) {
        Assert ($name -is [string] -and $name -cmatch $Identifier) "Invalid property: $Context.$name"
        $definition = $Value[$name]
        Assert-Description $definition "$Context.$name"
        Assert-Fields $definition @('type', 'description') "$Context.$name"
        Assert ($definition.Contains('type') -and $definition.type -cin $Types) "Unsupported type: $Context.$name"
    }
}

function Assert-YamlNode($Node) {
    if (-not $Node.Tag.IsEmpty) {
        throw "Explicit YAML tags are not supported: $($Node.Tag)"
    }
    if ($Node -is [YamlDotNet.RepresentationModel.YamlMappingNode]) {
        foreach ($pair in $Node.Children.GetEnumerator()) {
            Assert ($pair.Key -is [YamlDotNet.RepresentationModel.YamlScalarNode]) 'YAML mapping keys must be strings'
            Assert-YamlNode $pair.Key
            Assert-YamlNode $pair.Value
        }
    } elseif ($Node -is [YamlDotNet.RepresentationModel.YamlSequenceNode]) {
        foreach ($child in $Node.Children) { Assert-YamlNode $child }
    }
}

function Read-Spec([string]$Path) {
    $text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).Path, [System.Text.Encoding]::UTF8)
    $stream = [YamlDotNet.RepresentationModel.YamlStream]::new()
    $reader = [System.IO.StringReader]::new($text)
    try { $stream.Load($reader) } finally { $reader.Dispose() }
    Assert ($stream.Documents.Count -eq 1) 'Exactly one YAML document is required'
    Assert-YamlNode $stream.Documents[0].RootNode
    return ConvertFrom-Yaml -Yaml $text -Ordered
}

function Get-Patterns($Schema) {
    Assert-Description $Schema 'schema'
    Assert-Fields $Schema @('layer','kind','version','depends_on','description',
        'cardinality','node_defaults','relationship_defaults','roles','nodes',
        'relationship_families') 'schema'
    Assert ($Schema.layer -ceq 'core' -and $Schema.kind -ceq 'core' -and
        $Schema.version -is [int] -and $Schema.version -eq 1 -and
        $Schema.depends_on -is [System.Collections.IList] -and $Schema.depends_on.Count -eq 0) 'Unsupported schema layer or version'
    Assert ($Schema.nodes -is [System.Collections.IDictionary] -and $Schema.nodes.Count -gt 0) 'nodes must be a nonempty mapping'
    Assert ($Schema.roles -is [System.Collections.IDictionary]) 'roles must be a mapping'
    Assert-Properties $Schema.node_defaults 'node_defaults'
    Assert-Properties $Schema.relationship_defaults 'relationship_defaults'
    foreach ($category in @('nodes', 'roles')) {
        foreach ($name in $Schema[$category].Keys) {
            Assert ($name -is [string] -and $name -cmatch $Identifier) "Invalid $category name: $name"
            Assert (-not ($category -eq 'nodes' -and $Schema.roles.Contains($name))) "Node and role overlap: $name"
            $definition = $Schema[$category][$name]
            Assert-Description $definition $name
            Assert-Fields $definition @('description','display_name','properties','can_be','relationships') $name
            Assert-Properties $definition.properties $name
            if ($category -eq 'nodes') {
                foreach ($property in $definition.properties.Keys) {
                    Assert (-not $Schema.node_defaults.Contains($property)) "Node overrides common property: $name.$property"
                }
            }
            if ($definition.Contains('can_be')) {
                Assert ($definition.can_be -is [System.Collections.IList]) "Roles must be a list on $name"
                foreach ($role in $definition.can_be) {
                    Assert ($Schema.roles.Contains($role)) "Unknown role on ${name}: $role"
                }
            }
        }
    }
    $patterns = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $Schema.nodes.Keys) {
        $node = $Schema.nodes[$name]
        if (-not $node.Contains('relationships')) { continue }
        Assert ($node.relationships -is [System.Collections.IList]) "Relationships must be a list on $name"
        foreach ($rel in $node.relationships) {
            Assert-Description $rel "$name relationship"
            Assert-Fields $rel @('pattern','description','properties') "$name relationship"
            Assert ($rel.pattern -cmatch $Pattern) "Invalid relationship pattern on $name"
            $source, $kind, $target = $Matches[1], $Matches[2], $Matches[3]
            Assert ($source -ceq $name) "Relationship source must be $name"
            $props = if ($rel.Contains('properties')) { $rel.properties } else { @{} }
            $patterns.Add([pscustomobject]@{ Source=$source; Kind=$kind; Target=$target; Description=$rel.description; Properties=$props })
        }
    }
    foreach ($family in $Schema.relationship_families) {
        Assert-Fields $family @('sources','targets','types','properties') 'relationship family'
        Assert ($family.sources -is [System.Collections.IList] -and $family.sources.Count -gt 0 -and
            $family.targets -is [System.Collections.IList] -and $family.targets.Count -gt 0 -and
            $family.types -is [System.Collections.IDictionary] -and $family.types.Count -gt 0) 'Invalid relationship family'
        $props = if ($family.Contains('properties')) { $family.properties } else { @{} }
        foreach ($source in $family.sources) {
            foreach ($target in $family.targets) {
                foreach ($kind in $family.types.Keys) {
                    Assert ($kind -is [string] -and $kind -cmatch '^[A-Z][A-Z0-9_]*$') "Invalid relationship type: $kind"
                    $patterns.Add([pscustomobject]@{ Source=$source; Kind=$kind; Target=$target; Description=$family.types[$kind]; Properties=$props })
                }
            }
        }
    }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($rel in $patterns) {
        Assert (($Schema.nodes.Contains($rel.Source) -or $Schema.roles.Contains($rel.Source)) -and
            ($Schema.nodes.Contains($rel.Target) -or $Schema.roles.Contains($rel.Target))) "Unknown endpoint: $($rel.Source) $($rel.Kind) $($rel.Target)"
        Assert ($rel.Description -is [string] -and -not [string]::IsNullOrWhiteSpace($rel.Description)) 'Relationship requires a description'
        $key = "(:$($rel.Source))-[:$($rel.Kind)]->(:$($rel.Target))"
        Assert ($seen.Add($key)) "Duplicate pattern: $key"
        Assert-Properties $rel.Properties $key
        foreach ($property in $rel.Properties.Keys) {
            Assert (-not $Schema.relationship_defaults.Contains($property)) "Pattern overrides common property: $key.$property"
        }
    }
    Assert-Fields $Schema.cardinality @('default','unspecified') 'cardinality'
    Assert ($Schema.cardinality.default -ceq 'many' -and $Schema.cardinality.unspecified -is [System.Collections.IList]) 'Invalid cardinality metadata'
    $unspecified = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($item in $Schema.cardinality.unspecified) {
        Assert ($item -is [string] -and $seen.Contains($item) -and $unspecified.Add($item)) "Invalid unspecified cardinality: $item"
    }
    return ,$patterns.ToArray()
}

function Get-ConcreteTypes($Schema, [string]$Endpoint) {
    if ($Schema.nodes.Contains($Endpoint)) { return ,@($Endpoint) }
    $result = @($Schema.nodes.Keys | Where-Object {
        $node = $Schema.nodes[$_]
        $node.Contains('can_be') -and $Endpoint -cin $node.can_be
    })
    Assert ($result.Count -gt 0) "Role $Endpoint has no concrete types for visualization"
    return ,$result
}

function Get-MainframeGraph($Core, $CorePatterns, $Mainframe) {
    Assert-Description $Mainframe 'mainframe'
    Assert-Fields $Mainframe @('layer','kind','version','depends_on','description','core_extensions','labels','nodes','relationships','relationship_extensions') 'mainframe'
    Assert ($Mainframe.layer -ceq 'mainframe' -and $Mainframe.kind -ceq 'extension' -and
        $Mainframe.version -is [int] -and $Mainframe.version -eq 1 -and
        $Mainframe.depends_on -is [System.Collections.IList] -and $Mainframe.depends_on.Count -eq 1 -and
        $Mainframe.depends_on[0] -ceq $Core.layer) 'Invalid mainframe layer or dependency'
    Assert ($Mainframe.core_extensions -is [System.Collections.IDictionary] -and
        $Mainframe.labels -is [System.Collections.IDictionary] -and
        $Mainframe.nodes -is [System.Collections.IDictionary] -and
        $Mainframe.relationships -is [System.Collections.IList] -and
        $Mainframe.relationship_extensions -is [System.Collections.IList]) 'Invalid mainframe definitions'
    foreach ($base in $Mainframe.core_extensions.Keys) {
        Assert ($Core.nodes.Contains($base)) "Unknown extended core type: $base"
        $extension = $Mainframe.core_extensions[$base]
        Assert-Fields $extension @('properties') "extension $base"
        Assert-Properties $extension.properties "extension $base"
        foreach ($property in $extension.properties.Keys) {
            Assert (-not $Core.node_defaults.Contains($property) -and -not $Core.nodes[$base].properties.Contains($property)) "Core property overridden: $base.$property"
        }
    }
    foreach ($label in $Mainframe.labels.Keys) {
        $definition = $Mainframe.labels[$label]
        Assert ($label -is [string] -and $label -cmatch $Identifier -and -not $Core.nodes.Contains($label) -and -not $Core.roles.Contains($label) -and -not $Mainframe.nodes.Contains($label)) "Invalid mainframe label: $label"
        Assert-Description $definition "label $label"
        Assert-Fields $definition @('base_types','description','properties') "label $label"
        Assert ($definition.base_types -is [System.Collections.IList] -and $definition.base_types.Count -gt 0) "Missing base types: $label"
        Assert-Properties $definition.properties "label $label"
        $seenBases = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($base in $definition.base_types) {
            Assert ($base -is [string] -and $Core.nodes.Contains($base) -and $seenBases.Add($base)) "Unknown or duplicate base type: $label $base"
            foreach ($property in $definition.properties.Keys) {
                Assert (-not $Core.node_defaults.Contains($property) -and -not $Core.nodes[$base].properties.Contains($property) -and
                    (-not $Mainframe.core_extensions.Contains($base) -or -not $Mainframe.core_extensions[$base].properties.Contains($property))) "Inherited property overridden: $label.$property"
            }
        }
    }
    foreach ($name in $Mainframe.nodes.Keys) {
        Assert ($name -is [string] -and $name -cmatch $Identifier -and -not $Core.nodes.Contains($name) -and
            -not $Core.roles.Contains($name) -and -not $Mainframe.labels.Contains($name)) "Invalid mainframe node: $name"
        $definition = $Mainframe.nodes[$name]
        Assert-Description $definition "node $name"
        Assert-Fields $definition @('description','properties') "node $name"
        Assert-Properties $definition.properties "node $name"
        foreach ($property in $definition.properties.Keys) {
            Assert (-not $Core.node_defaults.Contains($property)) "Common node property overridden: $name.$property"
        }
    }

    $coreGraph = Get-Graph $Core $CorePatterns
    $nodes = [System.Collections.Generic.List[object]]::new()
    $edges = [System.Collections.Generic.List[object]]::new()
    $variants = @{}
    foreach ($node in $coreGraph.Nodes) {
        $variants[$node.Id] = [System.Collections.Generic.List[string]]::new()
        $variants[$node.Id].Add($node.Id)
        if ($Mainframe.core_extensions.Contains($node.Id)) {
            $props = ConvertFrom-Json -InputObject $node.Values.propertiesJson -AsHashtable
            foreach ($key in $Mainframe.core_extensions[$node.Id].properties.Keys) { $props[$key] = $Mainframe.core_extensions[$node.Id].properties[$key] }
            $node.Values.propertiesJson = ConvertTo-Json -InputObject $props -Depth 50 -Compress
        }
        $nodes.Add($node)
    }
    foreach ($label in $Mainframe.labels.Keys) {
        $definition = $Mainframe.labels[$label]
        foreach ($base in $definition.base_types) {
            $id = "${base}:${label}"
            $baseNode = @($nodes | Where-Object Id -CEQ $base)[0]
            $props = ConvertFrom-Json -InputObject $baseNode.Values.propertiesJson -AsHashtable
            foreach ($key in $definition.properties.Keys) { $props[$key] = $definition.properties[$key] }
            $nodes.Add([pscustomobject]@{ Id=$id; Label=$id; Values=[ordered]@{
                catalogueId=$Catalogue; id=$id; schemaIllustration=$true; name=$label
                displayName=$label; description=$definition.description
                propertiesJson=$(ConvertTo-Json -InputObject $props -Depth 50 -Compress)
                possibleRoles=$baseNode.Values.possibleRoles; roleDefinitionsJson=$baseNode.Values.roleDefinitionsJson
            } })
            $variants[$base].Add($id)
        }
    }
    foreach ($name in $Mainframe.nodes.Keys) {
        $definition = $Mainframe.nodes[$name]
        $props = [ordered]@{}
        foreach ($key in $Core.node_defaults.Keys) { $props[$key] = $Core.node_defaults[$key] }
        foreach ($key in $definition.properties.Keys) { $props[$key] = $definition.properties[$key] }
        $nodes.Add([pscustomobject]@{ Id=$name; Label=$name; Values=[ordered]@{
            catalogueId=$Catalogue; id=$name; schemaIllustration=$true; name=$name; displayName=$name
            description=$definition.description; propertiesJson=$(ConvertTo-Json -InputObject $props -Depth 50 -Compress)
            possibleRoles=@(); roleDefinitionsJson='{}'
        } })
    }
    foreach ($edge in $coreGraph.Edges) {
        foreach ($source in $variants[$edge.Source]) {
            foreach ($target in $variants[$edge.Target]) {
                $values = [ordered]@{}
                foreach ($key in $edge.Values.Keys) { $values[$key] = $edge.Values[$key] }
                $edges.Add([pscustomobject]@{ Source=$source; Kind=$edge.Kind; Target=$target; Values=$values })
            }
        }
    }
    $overlaySeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($extension in $Mainframe.relationship_extensions) {
        Assert-Fields $extension @('pattern','properties') 'relationship extension'
        Assert ($extension.Contains('pattern') -and $extension.pattern -is [string]) 'Missing relationship extension pattern'
        $match = [regex]::Match($extension.pattern, '^\(:([A-Za-z][A-Za-z0-9_]*):([A-Za-z][A-Za-z0-9_]*)\)-\[:([A-Z][A-Z0-9_]*)\]->\(:([A-Za-z][A-Za-z0-9_]*)(?::([A-Za-z][A-Za-z0-9_]*))?\)$')
        Assert ($match.Success -and $overlaySeen.Add($extension.pattern)) "Invalid or duplicate relationship extension: $($extension.pattern)"
        $sourceBase, $sourceLabel, $kind, $targetBase, $targetLabel = $match.Groups[1].Value, $match.Groups[2].Value, $match.Groups[3].Value, $match.Groups[4].Value, $match.Groups[5].Value
        Assert ($Mainframe.labels.Contains($sourceLabel) -and $sourceBase -cin $Mainframe.labels[$sourceLabel].base_types) "Invalid relationship extension source: $($extension.pattern)"
        Assert ($Core.nodes.Contains($targetBase)) "Invalid relationship extension target: $($extension.pattern)"
        if ($targetLabel) {
            Assert ($Mainframe.labels.Contains($targetLabel) -and $targetBase -cin $Mainframe.labels[$targetLabel].base_types) "Invalid relationship extension target label: $($extension.pattern)"
        }
        Assert ($extension.Contains('properties')) "Missing relationship extension properties: $($extension.pattern)"
        Assert-Properties $extension.properties $extension.pattern
        $targets = if ($targetLabel) { @("${targetBase}:${targetLabel}") } else { @($variants[$targetBase].ToArray()) }
        foreach ($target in $targets) {
            $matching = @($edges | Where-Object { $_.Source -ceq "${sourceBase}:${sourceLabel}" -and $_.Kind -ceq $kind -and $_.Target -ceq $target })
            Assert ($matching.Count -eq 1) "Relationship extension must match one inherited core pattern: $($extension.pattern)"
            $properties = ConvertFrom-Json -InputObject $matching[0].Values.propertiesJson -AsHashtable
            foreach ($key in $extension.properties.Keys) {
                Assert (-not $properties.ContainsKey($key)) "Relationship extension property already defined: $($extension.pattern).$key"
                $properties[$key] = $extension.properties[$key]
            }
            $matching[0].Values.propertiesJson = ConvertTo-Json -InputObject $properties -Depth 50 -Compress
        }
    }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $extendedPattern = '^\(:([A-Za-z][A-Za-z0-9_]*)(?::([A-Za-z][A-Za-z0-9_]*))?\)-\[:([A-Z][A-Z0-9_]*)\]->\(:([A-Za-z][A-Za-z0-9_]*)(?::([A-Za-z][A-Za-z0-9_]*))?\)$'
    foreach ($rel in $Mainframe.relationships) {
        Assert-Description $rel 'mainframe relationship'
        Assert-Fields $rel @('pattern','description','properties') 'mainframe relationship'
        Assert ($rel.Contains('pattern') -and $rel.pattern -is [string]) 'Missing mainframe relationship pattern'
        $match = [regex]::Match($rel.pattern, $extendedPattern)
        Assert ($match.Success -and $seen.Add($rel.pattern)) "Invalid or duplicate mainframe relationship: $($rel.pattern)"
        $endpoints = [System.Collections.Generic.List[object]]::new()
        foreach ($endpoint in @(@($match.Groups[1].Value, $match.Groups[2].Value), @($match.Groups[4].Value, $match.Groups[5].Value))) {
            $base, $label = $endpoint
            Assert ($Core.nodes.Contains($base) -or $Mainframe.nodes.Contains($base)) "Unknown mainframe endpoint: $base"
            if ($label) {
                Assert ($Mainframe.labels.Contains($label) -and $base -cin $Mainframe.labels[$label].base_types) "Invalid endpoint label: $base $label"
                $endpoints.Add(@("${base}:${label}"))
            } elseif ($variants.ContainsKey($base)) {
                $endpoints.Add(@($variants[$base].ToArray()))
            } else { $endpoints.Add(@($base)) }
        }
        $props = if ($rel.Contains('properties')) { $rel.properties } else { @{} }
        Assert-Properties $props $rel.pattern
        foreach ($property in $props.Keys) { Assert (-not $Core.relationship_defaults.Contains($property)) "Pattern overrides common property: $($rel.pattern).$property" }
        $allProps = [ordered]@{}
        foreach ($key in $Core.relationship_defaults.Keys) { $allProps[$key] = $Core.relationship_defaults[$key] }
        foreach ($key in $props.Keys) { $allProps[$key] = $props[$key] }
        foreach ($source in $endpoints[0]) {
            foreach ($target in $endpoints[1]) {
                $edges.Add([pscustomobject]@{ Source=$source; Kind=$match.Groups[3].Value; Target=$target; Values=[ordered]@{
                    catalogueId=$Catalogue; schemaIllustration=$true; schemaPattern=$true; schemaLayer='mainframe'
                    description=$rel.description; pattern=$rel.pattern; targetCardinality='unspecified'
                    sourceRole=''; targetRole=''; propertiesJson=$(ConvertTo-Json -InputObject $allProps -Depth 50 -Compress)
                } })
            }
        }
    }
    return [pscustomobject]@{ Nodes=$nodes.ToArray(); Edges=$edges.ToArray() }
}

function Get-Graph($Schema, $Patterns) {
    $nodes = [System.Collections.Generic.List[object]]::new()
    $edges = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $Schema.nodes.Keys) {
        $definition = $Schema.nodes[$name]
        $props = [ordered]@{}
        foreach ($key in $Schema.node_defaults.Keys) { $props[$key] = $Schema.node_defaults[$key] }
        foreach ($key in $definition.properties.Keys) { $props[$key] = $definition.properties[$key] }
        $roles = @(if ($definition.Contains('can_be')) { $definition.can_be })
        $roleDefinitions = [ordered]@{}
        foreach ($role in $roles) { $roleDefinitions[$role] = $Schema.roles[$role] }
        $nodes.Add([pscustomobject]@{ Id=$name; Label=$name; Values=[ordered]@{
            catalogueId=$Catalogue; id=$name; schemaIllustration=$true; name=$name
            displayName= $(if ($definition.Contains('display_name')) { $definition.display_name } else { $name })
            description=$definition.description
            propertiesJson= $(ConvertTo-Json -InputObject $props -Depth 50 -Compress)
            possibleRoles=$roles; roleDefinitionsJson=$(ConvertTo-Json -InputObject $roleDefinitions -Depth 50 -Compress)
        } })
    }
    foreach ($rel in $Patterns) {
        $patternText = "(:$($rel.Source))-[:$($rel.Kind)]->(:$($rel.Target))"
        $props = [ordered]@{}
        foreach ($key in $Schema.relationship_defaults.Keys) { $props[$key] = $Schema.relationship_defaults[$key] }
        foreach ($key in $rel.Properties.Keys) { $props[$key] = $rel.Properties[$key] }
        foreach ($source in (Get-ConcreteTypes $Schema $rel.Source)) {
            foreach ($target in (Get-ConcreteTypes $Schema $rel.Target)) {
                $edges.Add([pscustomobject]@{ Source=$source; Kind=$rel.Kind; Target=$target; Values=[ordered]@{
                    catalogueId=$Catalogue; schemaIllustration=$true; schemaPattern=$true
                    description=$rel.Description; pattern=$patternText
                    targetCardinality=$(if ($patternText -cin $Schema.cardinality.unspecified) { 'unspecified' } else { $Schema.cardinality.default })
                    sourceRole=$(if ($Schema.roles.Contains($rel.Source)) { $rel.Source } else { '' })
                    targetRole=$(if ($Schema.roles.Contains($rel.Target)) { $rel.Target } else { '' })
                    propertiesJson=$(ConvertTo-Json -InputObject $props -Depth 50 -Compress)
                } })
            }
        }
    }
    return [pscustomobject]@{ Nodes=$nodes.ToArray(); Edges=$edges.ToArray() }
}

function Invoke-Cypher([string]$Text) {
    return Invoke-Docker @('exec','-i',$Container,'cypher-shell','-d',$Database,'--format','plain','--fail-fast') $Text
}

function Refresh-Graph($Graph) {
    $config = @(ConvertFrom-Json -InputObject (Invoke-Docker @('inspect',$Container)) -AsHashtable)[0]
    Assert ($config.Config.Labels['code-schema.catalogue'] -ceq $Catalogue) 'Refusing container without catalogue ownership label'
    Assert ("NEO4J_initial_dbms_default__database=$Database" -cin $config.Config.Env) 'Refusing container configured for a different database'
    $owner = ConvertTo-Cypher $Catalogue
    $foreignNodes = Invoke-Cypher "MATCH (n) WHERE n.catalogueId IS NULL OR n.catalogueId <> $owner RETURN count(n) AS foreignNodes;"
    Assert ($foreignNodes -ceq "foreignNodes`n0") "Refusing refresh: noncatalogue nodes or unexpected response: $foreignNodes"
    $foreignEdges = Invoke-Cypher "MATCH ()-[r]->() WHERE r.catalogueId IS NULL OR r.catalogueId <> $owner RETURN count(r) AS foreignRelationships;"
    Assert ($foreignEdges -ceq "foreignRelationships`n0") "Refusing refresh: noncatalogue relationships or unexpected response: $foreignEdges"
    $statements = [System.Collections.Generic.List[string]]::new()
    $statements.Add(':begin')
    $statements.Add("MATCH (n {catalogueId: $owner}) DETACH DELETE n;")
    foreach ($node in $Graph.Nodes) {
        $statements.Add("CREATE (:$($node.Label) $(ConvertTo-Cypher $node.Values));")
    }
    foreach ($edge in $Graph.Edges) {
        $source = ConvertTo-Cypher $edge.Source
        $target = ConvertTo-Cypher $edge.Target
        $statements.Add("MATCH (a {catalogueId: $owner, id: $source}), (b {catalogueId: $owner, id: $target}) CREATE (a)-[:$($edge.Kind) $(ConvertTo-Cypher $edge.Values)]->(b);")
    }
    $statements.Add(':commit')
    $null = Invoke-Cypher ($statements -join "`n")
    $nodes = Invoke-Cypher "MATCH (n {catalogueId: $owner}) RETURN count(n) AS nodes;"
    $edges = Invoke-Cypher 'MATCH ()-[r]->() RETURN count(r) AS relationships;'
    Assert ($nodes -ceq "nodes`n$($Graph.Nodes.Count)") "Node verification failed: $nodes"
    Assert ($edges -ceq "relationships`n$($Graph.Edges.Count)") "Relationship verification failed: $edges"
}

if ($MyInvocation.InvocationName -ne '.') {
    $schema = Read-Spec $Spec
    $patterns = Get-Patterns $schema
    $graph = if ($Model -eq 'core-plus-mainframe') {
        Get-MainframeGraph $schema $patterns (Read-Spec $MainframeSpec)
    } else { Get-Graph $schema $patterns }
    if ($Load) { Refresh-Graph $graph }
    $action = if ($Load) { 'Loaded and verified' } else { 'Validated' }
    $layers = if ($Model -eq 'core-plus-mainframe') { 'core + mainframe' } else { 'core' }
    Write-Output "${action} ${layers}: $($graph.Nodes.Count) illustrative nodes, $($graph.Edges.Count) relationships."
}
