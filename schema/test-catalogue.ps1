param(
    [ValidateSet('core-only','core-plus-mainframe')]
    [string]$Model = 'core-plus-mainframe'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'catalogue.ps1') -Model $Model

$specPath = Join-Path $PSScriptRoot 'technical-core-schema.yaml'
$tablePath = Join-Path (Split-Path $PSScriptRoot) 'notes\technical-core-schema.md'
$schema = Read-Spec $specPath
$patterns = Get-Patterns $schema
$graph = Get-Graph $schema $patterns

function Expect-Failure([scriptblock]$Action, [string]$Expected) {
    try { & $Action } catch {
        if ($_.Exception.Message -like "*$Expected*") { return }
        throw "Expected '$Expected', got: $($_.Exception.Message)"
    }
    throw "Expected failure containing '$Expected'"
}

Assert ((ConvertTo-Cypher ([ordered]@{ name='test'; values=@('one','two'); flag=$true })) -ceq
    '{`name`: "test", `values`: ["one", "two"], `flag`: true}') 'Shared Cypher serialization differs'
Expect-Failure { Assert $false 'shared assertion failed' } 'shared assertion failed'

Assert ($schema.nodes.Count -eq 18 -and $schema.roles.Count -eq 0 -and $patterns.Count -eq 75) 'Unexpected model counts'
Assert ($graph.Nodes.Count -eq 18 -and $graph.Edges.Count -eq 75) 'Unexpected graph counts'
Assert ($schema.nodes.JobStep.properties.name.type -ceq 'string' -and
    $schema.nodes.JobStep.properties.sequence.type -ceq 'integer' -and
    $schema.nodes.JobStep.properties.condition.type -ceq 'string') 'Missing job step properties'
Assert ($schema.nodes.SourceUnit.properties.fileDirectory.type -ceq 'string') 'Missing source directory property'
Assert ($schema.cardinality.default -ceq 'many' -and
    '(:Job)-[:HAS_STEP]->(:JobStep)' -cnotin $schema.cardinality.unspecified) 'Job steps must remain optional'
foreach ($expected in @('Job|EXECUTES|Program','Job|HAS_STEP|JobStep','Job|USES_LIBRARY|DataContainer','JobStep|HAS_STEP|JobStep','JobStep|EXECUTES|Program','JobStep|READS|DataContainer','JobStep|WRITES|DataContainer','JobStep|USES_LIBRARY|DataContainer')) {
    $source, $kind, $target = $expected -split '\|'
    Assert (@($patterns | Where-Object { $_.Source -ceq $source -and $_.Kind -ceq $kind -and $_.Target -ceq $target }).Count -eq 1) "Missing job pattern: $expected"
}
foreach ($source in @('Job','JobStep')) {
    $hasStep = @($patterns | Where-Object { $_.Source -ceq $source -and $_.Kind -ceq 'HAS_STEP' -and $_.Target -ceq 'JobStep' })
    Assert ($hasStep.Count -eq 1 -and $hasStep[0].Properties.conditionExpressions.type -ceq 'list[string]' -and
        -not $hasStep[0].Properties.Contains('conditionAnalysis')) "Incorrect step condition properties: $source"
}
Assert (-not $schema.nodes.Contains('DataContainerTrigger') -and -not $schema.nodes.Contains('DatabaseTrigger')) 'Database triggers must remain deferred'
if ($Model -eq 'core-plus-mainframe') {
$mainframe = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
Assert-Description $mainframe 'mainframe'
Assert-Fields $mainframe @('layer','kind','version','depends_on','description','core_extensions','labels','nodes','relationships','relationship_extensions') 'mainframe'
Assert ($mainframe.layer -ceq 'mainframe' -and $mainframe.kind -ceq 'extension' -and $mainframe.version -eq 1 -and
    $mainframe.depends_on -is [System.Collections.IList] -and $mainframe.depends_on.Count -eq 1 -and $mainframe.depends_on[0] -ceq 'core') 'Invalid mainframe layer or dependency'
Assert ($mainframe.core_extensions -is [System.Collections.IDictionary] -and $mainframe.labels -is [System.Collections.IDictionary] -and
    $mainframe.nodes -is [System.Collections.IDictionary] -and $mainframe.relationships -is [System.Collections.IList]) 'Invalid mainframe definitions'
foreach ($base in $mainframe.core_extensions.Keys) {
    Assert ($schema.nodes.Contains($base)) "Unknown extended core type: $base"
    $extension = $mainframe.core_extensions[$base]
    Assert-Fields $extension @('properties') "extension $base"
    Assert-Properties $extension.properties "extension $base"
    foreach ($property in $extension.properties.Keys) {
        Assert (-not $schema.node_defaults.Contains($property) -and -not $schema.nodes[$base].properties.Contains($property)) "Core property overridden: $base.$property"
    }
}
foreach ($label in $mainframe.labels.Keys) {
    $definition = $mainframe.labels[$label]
    Assert ($label -cmatch $Identifier -and -not $schema.nodes.Contains($label) -and -not $mainframe.nodes.Contains($label)) "Invalid mainframe label: $label"
    Assert-Description $definition "label $label"
    Assert-Fields $definition @('base_types','description','properties') "label $label"
    Assert ($definition.base_types -is [System.Collections.IList] -and $definition.base_types.Count -gt 0) "Missing base types: $label"
    Assert-Properties $definition.properties "label $label"
    foreach ($base in $definition.base_types) {
        Assert ($schema.nodes.Contains($base)) "Unknown base type: $label $base"
        foreach ($property in $definition.properties.Keys) {
            Assert (-not $schema.node_defaults.Contains($property) -and -not $schema.nodes[$base].properties.Contains($property) -and
                (-not $mainframe.core_extensions.Contains($base) -or -not $mainframe.core_extensions[$base].properties.Contains($property))) "Inherited property overridden: $label.$property"
        }
    }
}
foreach ($name in $mainframe.nodes.Keys) {
    Assert ($name -cmatch $Identifier -and -not $schema.nodes.Contains($name)) "Invalid mainframe node: $name"
    $definition = $mainframe.nodes[$name]
    Assert-Description $definition "node $name"
    Assert-Fields $definition @('description','properties') "node $name"
    Assert-Properties $definition.properties "node $name"
    foreach ($property in $definition.properties.Keys) {
        Assert (-not $schema.node_defaults.Contains($property)) "Common node property overridden: $name.$property"
    }
}
$mainframeSeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($rel in $mainframe.relationships) {
    Assert-Description $rel 'mainframe relationship'
    Assert-Fields $rel @('pattern','description','properties') 'mainframe relationship'
    $match = [regex]::Match($rel.pattern, '^\(:([A-Za-z][A-Za-z0-9_]*)(?::([A-Za-z][A-Za-z0-9_]*))?\)-\[:([A-Z][A-Z0-9_]*)\]->\(:([A-Za-z][A-Za-z0-9_]*)(?::([A-Za-z][A-Za-z0-9_]*))?\)$')
    Assert $match.Success "Invalid mainframe relationship: $($rel.pattern)"
    Assert ($mainframeSeen.Add($rel.pattern)) "Duplicate mainframe relationship: $($rel.pattern)"
    foreach ($endpoint in @(@($match.Groups[1].Value, $match.Groups[2].Value), @($match.Groups[4].Value, $match.Groups[5].Value))) {
        $base, $label = $endpoint
        Assert ($schema.nodes.Contains($base) -or $mainframe.nodes.Contains($base)) "Unknown mainframe endpoint: $base"
        if ($label) {
            Assert ($mainframe.labels.Contains($label) -and $base -cin $mainframe.labels[$label].base_types) "Invalid endpoint label: $base $label"
        }
    }
    if ($rel.Contains('properties')) { Assert-Properties $rel.properties $rel.pattern }
}
$expectedLabels = @('SubApplication','AliasApplication','COBOLProgram','AssemblerProgram','REXXProgram','CProgram','RPGProgram','NaturalProgram','Utility','JCLJob','JCLStep','EffectiveJCLStep','COBOLParagraph','COBOLSection','Copybook','VSAMDataset','SequentialDataset','Db2Table','Db2Database','IMSSegment','IMSDatabase','MQQueue','MQTopic','MQQueueManager')
Assert ((@($mainframe.labels.Keys | Sort-Object) -join ',') -ceq (@($expectedLabels | Sort-Object) -join ',')) 'Mainframe label inventory differs from agreed mappings'
$expectedBases = @{
    SubApplication = 'Module'; AliasApplication = 'Application,Module'
    COBOLProgram = 'Program'; AssemblerProgram = 'Program'; REXXProgram = 'Program'; CProgram = 'Program'; RPGProgram = 'Program'; NaturalProgram = 'Program'; Utility = 'Program'
    JCLJob = 'Job'; JCLStep = 'JobStep'; EffectiveJCLStep = 'JobStep'; COBOLParagraph = 'Function'; COBOLSection = 'Function'; Copybook = 'SourceUnit'
    VSAMDataset = 'DataContainer'; SequentialDataset = 'DataContainer'; Db2Table = 'DataContainer'; Db2Database = 'DataStore'
    IMSSegment = 'DataContainer'; IMSDatabase = 'DataStore'; MQQueue = 'MessageContainer'; MQTopic = 'MessageContainer'; MQQueueManager = 'MessageStore'
}
foreach ($label in $expectedLabels) {
    Assert ((@($mainframe.labels[$label].base_types | Sort-Object) -join ',') -ceq $expectedBases[$label]) "Incorrect core base for $label"
}
Assert ((@($mainframe.nodes.Keys | Sort-Object) -join ',') -ceq 'CicsEntry,ImsEntry,JCLDD,JCLProcedure,Transaction') 'Mainframe node inventory differs from agreed mappings'
$expectedMainframePatterns = @(
    '(:Module:SubApplication)-[:CONTAINS]->(:Module:SubApplication)'
    '(:Module:SubApplication)-[:HAS]->(:Transaction)'
    '(:Module:SubApplication)-[:HAS]->(:JCLProcedure)'
    '(:SourceUnit)-[:DEFINES]->(:JCLProcedure)'
    '(:Function:COBOLSection)-[:CONTAINS]->(:Function:COBOLParagraph)'
    '(:Function:COBOLParagraph)-[:PERFORMS]->(:Function:COBOLParagraph)'
    '(:Function:COBOLParagraph)-[:PERFORMS]->(:Function:COBOLSection)'
    '(:Function:COBOLSection)-[:PERFORMS]->(:Function:COBOLParagraph)'
    '(:Function:COBOLSection)-[:PERFORMS]->(:Function:COBOLSection)'
    '(:Job:JCLJob)-[:INVOKES]->(:JCLProcedure)'
    '(:JCLProcedure)-[:HAS_STEP]->(:JobStep:JCLStep)'
    '(:JobStep:JCLStep)-[:INVOKES]->(:JCLProcedure)'
    '(:JobStep:EffectiveJCLStep)-[:INVOKES]->(:JCLProcedure)'
    '(:JobStep:EffectiveJCLStep)-[:DERIVED_FROM]->(:JobStep:JCLStep)'
    '(:Job:JCLJob)-[:DECLARES_DD]->(:JCLDD)'
    '(:JobStep:JCLStep)-[:DECLARES_DD]->(:JCLDD)'
    '(:JCLProcedure)-[:DECLARES_DD]->(:JCLDD)'
    '(:JCLDD)-[:REFERENCES]->(:DataContainer)'
    '(:CicsEntry)-[:STARTS]->(:Transaction)'
    '(:Transaction)-[:INITIATES]->(:Program)'
)
Assert ($mainframe.relationships.Count -eq $expectedMainframePatterns.Count) 'Incorrect mainframe relationship count'
foreach ($expectedPattern in $expectedMainframePatterns) { Assert ($mainframeSeen.Contains($expectedPattern)) "Missing mainframe relationship: $expectedPattern" }
Assert ($mainframe.core_extensions.Program.properties.executionContexts.type -ceq 'list[string]' -and
    $mainframe.labels.AliasApplication.properties.aliasNames.type -ceq 'list[string]' -and
    $mainframe.labels.JCLJob.properties.memberName.type -ceq 'string' -and
    $mainframe.labels.JCLJob.properties.declaredJobName.type -ceq 'string' -and
    $mainframe.labels.JCLStep.properties.sourceLine.type -ceq 'integer' -and
    $mainframe.labels.JCLStep.properties.targetExpression.type -ceq 'string' -and
    $mainframe.nodes.JCLDD.properties.kind.type -ceq 'string' -and
    $mainframe.labels.COBOLParagraph.properties.sourceOrder.type -ceq 'integer' -and
    $mainframe.labels.COBOLSection.properties.sourceOrder.type -ceq 'integer') 'Missing agreed mainframe properties'
$performs = @($mainframe.relationships | Where-Object { $_.pattern.Contains('-[:PERFORMS]->') })
Assert ($performs.Count -eq 4 -and @($performs | Where-Object { $_.Contains('properties') -and $_.properties.Contains('partialRange') }).Count -eq 0) 'PERFORM analysis metadata must remain outside the technology layer'
$combinedGraph = Get-MainframeGraph $schema $patterns $mainframe
Assert (@($combinedGraph.Nodes | Where-Object { $_.Id -ceq 'JCLProcedure' -and $_.Label -ceq 'JCLProcedure' }).Count -eq 1) 'JCL procedure must be a standalone mainframe node'
Assert (@($combinedGraph.Nodes | Where-Object Id -CEQ 'Program:JCLProcedure').Count -eq 0) 'JCL procedure must not be a program'
$cobol = @($combinedGraph.Nodes | Where-Object Id -CEQ 'Program:COBOLProgram')
Assert ($cobol.Count -eq 1 -and $cobol[0].Label -ceq 'Program:COBOLProgram') 'COBOL must have generic and specific labels on one node'
$cobolProperties = ConvertFrom-Json -InputObject $cobol[0].Values.propertiesJson -AsHashtable
Assert ($cobolProperties.ContainsKey('id') -and $cobolProperties.ContainsKey('name') -and $cobolProperties.ContainsKey('executionContexts')) 'COBOL inherited properties missing'
$jcl = @($combinedGraph.Nodes | Where-Object Id -CEQ 'Job:JCLJob')
$jclProperties = ConvertFrom-Json -InputObject $jcl[0].Values.propertiesJson -AsHashtable
Assert ($jclProperties.ContainsKey('name') -and $jclProperties.ContainsKey('memberName') -and $jclProperties.ContainsKey('declaredJobName')) 'JCL properties missing'
$step = @($combinedGraph.Nodes | Where-Object Id -CEQ 'JobStep:JCLStep')
Assert ($step.Count -eq 1 -and $step[0].Label -ceq 'JobStep:JCLStep') 'JCL step must have generic and specific labels on one node'
$stepProperties = ConvertFrom-Json -InputObject $step[0].Values.propertiesJson -AsHashtable
Assert ($stepProperties.ContainsKey('id') -and $stepProperties.ContainsKey('name') -and
    $stepProperties.ContainsKey('sequence') -and $stepProperties.ContainsKey('condition')) 'JCL step inherited properties missing'
foreach ($expectedEdge in @(
    @('Program:COBOLProgram','CALLS','Program'),
    @('Program:COBOLProgram','READS','DataContainer:Db2Table'),
    @('Job:JCLJob','INVOKES','JCLProcedure'),
    @('Job:JCLJob','HAS_STEP','JobStep:JCLStep'),
    @('JobStep:JCLStep','EXECUTES','Program:COBOLProgram'),
    @('JobStep:JCLStep','INVOKES','JCLProcedure'),
    @('JCLProcedure','HAS_STEP','JobStep:JCLStep'),
    @('JobStep:JCLStep','HAS_STEP','JobStep:EffectiveJCLStep'),
    @('JobStep:EffectiveJCLStep','HAS_STEP','JobStep:EffectiveJCLStep'),
    @('JobStep:EffectiveJCLStep','DERIVED_FROM','JobStep:JCLStep'),
    @('JobStep:EffectiveJCLStep','INVOKES','JCLProcedure'),
    @('Job:JCLJob','DECLARES_DD','JCLDD'),
    @('JobStep:JCLStep','DECLARES_DD','JCLDD'),
    @('JCLDD','REFERENCES','DataContainer'),
    @('Module:SubApplication','HAS','JCLProcedure'),
    @('SourceUnit','DEFINES','JCLProcedure'),
    @('CicsEntry','STARTS','Transaction'),
    @('Transaction','INITIATES','Program:COBOLProgram'),
    @('Function:COBOLSection','PERFORMS','Function:COBOLParagraph')
)) {
    $src, $kind, $dst = $expectedEdge
    Assert (@($combinedGraph.Edges | Where-Object { $_.Source -ceq $src -and $_.Kind -ceq $kind -and $_.Target -ceq $dst }).Count -eq 1) "Missing composed edge: $src $kind $dst"
}
foreach ($endpoints in @(
    @('Job:JCLJob','JobStep:JCLStep'),
    @('JobStep:JCLStep','JobStep:EffectiveJCLStep'),
    @('JobStep:EffectiveJCLStep','JobStep:EffectiveJCLStep'),
    @('JCLProcedure','JobStep:JCLStep')
)) {
    $src, $dst = $endpoints
    $edge = @($combinedGraph.Edges | Where-Object { $_.Source -ceq $src -and $_.Kind -ceq 'HAS_STEP' -and $_.Target -ceq $dst })
    Assert ($edge.Count -eq 1) "Missing conditional step relationship: $src $dst"
    $props = ConvertFrom-Json -InputObject $edge[0].Values.propertiesJson -AsHashtable
    Assert (-not $props.ContainsKey('conditionAnalysis') -and $props.ContainsKey('conditionExpressions')) "Incorrect step condition properties: $src $dst"
}
Assert (@($combinedGraph.Edges | Where-Object Kind -CEQ 'HAS_EFFECTIVE_STEP').Count -eq 0) 'Legacy effective-step relationship must not be composed'
foreach ($source in @('JobStep:JCLStep','JobStep:EffectiveJCLStep')) {
    foreach ($kind in @('READS','WRITES')) {
        foreach ($target in @('DataContainer','DataContainer:VSAMDataset','DataContainer:Db2Table')) {
            $matching = @($combinedGraph.Edges | Where-Object { $_.Source -ceq $source -and $_.Kind -ceq $kind -and $_.Target -ceq $target })
            Assert ($matching.Count -eq 1) "Expected one inherited edge: $source $kind $target"
            $props = ConvertFrom-Json -InputObject $matching[0].Values.propertiesJson -AsHashtable
            Assert ($props.ContainsKey('accessMethod') -and $props.ContainsKey('ddName') -and
                $props.ContainsKey('concatenationPosition') -and $props.ContainsKey('datasetExpression') -and
                $props.ContainsKey('controlInputSource') -and $props.ContainsKey('controlInputSha256') -and
                $props.ContainsKey('controlInputExpression') -and $props.ContainsKey('controlMappingJobSha256') -and
                $props.ContainsKey('controlMappingProcedureSha256')) "Missing inherited or JCL access properties: $source $kind $target"
            if ($kind -ceq 'WRITES') { Assert ($props.ContainsKey('operationTypes')) 'Write operation metadata missing' }
        }
    }
}
$genericAccess = @($combinedGraph.Edges | Where-Object { $_.Source -ceq 'JobStep' -and $_.Kind -ceq 'READS' -and $_.Target -ceq 'DataContainer' })
Assert (-not (ConvertFrom-Json -InputObject $genericAccess[0].Values.propertiesJson -AsHashtable).ContainsKey('ddName')) 'JCL properties leaked to core relationship'
foreach ($source in @('Job:JCLJob','JobStep:JCLStep','JobStep:EffectiveJCLStep')) {
    $library = @($combinedGraph.Edges | Where-Object { $_.Source -ceq $source -and $_.Kind -ceq 'USES_LIBRARY' -and $_.Target -ceq 'DataContainer' })
    Assert ($library.Count -eq 1) "Expected one inherited library edge for $source"
    $properties = ConvertFrom-Json -InputObject $library[0].Values.propertiesJson -AsHashtable
    Assert ($properties.ContainsKey('ddName') -and $properties.ContainsKey('concatenationPosition') -and $properties.ContainsKey('datasetExpression')) "Missing JCL library properties for $source"
}
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$readExtension = @($bad.relationship_extensions | Where-Object { $_.pattern -ceq '(:JobStep:JCLStep)-[:READS]->(:DataContainer)' })[0]
$readExtension.properties['accessMethod'] = @{ type='string'; description='Conflicting core property' }
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Relationship extension property already defined'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.relationship_extensions[0].pattern = '(:JobStep:JCLStep)-[:UNKNOWN]->(:DataContainer)'
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Relationship extension must match one inherited core pattern'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.relationship_extensions.Add($bad.relationship_extensions[0])
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Invalid or duplicate relationship extension'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.relationship_extensions[0].pattern = '(:JobStep:COBOLProgram)-[:READS]->(:DataContainer)'
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Invalid relationship extension source'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.depends_on = @('other')
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Invalid mainframe layer or dependency'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.labels.COBOLProgram.base_types = @('Missing')
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Unknown or duplicate base type'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.relationships[0].pattern = '(:Module:SubApplication)-[:CONTAINS]->(:Missing)'
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Unknown mainframe endpoint'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.relationships[0].pattern = '(:Module:SubApplication)-[:CONTAINS]->(:Module); MATCH (n) DETACH DELETE n'
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Invalid or duplicate mainframe relationship'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.labels.COBOLProgram.properties['name'] = @{ type='string'; description='Conflicting property' }
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Inherited property overridden'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.relationships.Add($bad.relationships[0])
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Invalid or duplicate mainframe relationship'
$bad = Read-Spec (Join-Path $PSScriptRoot 'technical-mainframe-schema.yaml')
$bad.labels['Bad) DELETE n'] = $bad.labels.COBOLProgram
Expect-Failure { Get-MainframeGraph $schema $patterns $bad } 'Invalid mainframe label'
}
Assert ($schema.relationship_defaults.Count -eq 0) 'Core common relationship properties must remain empty'
foreach ($edge in $graph.Edges) {
    $properties = ConvertFrom-Json -InputObject $edge.Values.propertiesJson -AsHashtable
    Assert (-not $properties.ContainsKey('basis') -and -not $properties.ContainsKey('sourceLocation')) "Deferred evidence properties present on $($edge.Values.pattern)"
}
Assert (@($graph.Edges | Where-Object Kind -CEQ 'HAS_ENTRY_POINT').Count -eq 0) 'Core graph must not include entry assessment'
Assert (@($graph.Nodes | Where-Object { $null -eq $_.Values.possibleRoles }).Count -eq 0) 'Role lists must not be null'
Assert ($schema.node_defaults.id.type -ceq 'string') 'Missing common id'
foreach ($key in @('notes','sources','entry_routes','open_decisions','status')) {
    Assert (-not $schema.Contains($key)) "Unexpected design-history field: $key"
}
Assert (-not $schema.roles.Contains('EntryPoint')) 'EntryPoint role must not be in the core'
Assert (@($schema.nodes.Values | Where-Object { $_.Contains('can_be') -and 'EntryPoint' -cin $_.can_be }).Count -eq 0) 'EntryPoint eligibility must not be in the core'
Assert (@($patterns | Where-Object { $_.Source -ceq 'EntryPoint' -or $_.Target -ceq 'EntryPoint' }).Count -eq 0) 'EntryPoint endpoints must not be in the core'
foreach ($node in $graph.Nodes) {
    $definition = ConvertFrom-Json -InputObject $node.Values.propertiesJson -AsHashtable
    Assert ($definition.id.type -ceq 'string') "Missing common id on $($node.Label)"
    foreach ($field in @('sources','mappingsJson','decision')) {
        Assert (-not $node.Values.Contains($field)) "Unexpected design-history metadata: $field"
    }
}
$nav = @($graph.Edges | Where-Object { $_.Source -ceq 'UserInterface' -and $_.Kind -ceq 'NAVIGATES_TO' })
Assert ($nav.Count -eq 0) 'Deferred entry navigation must not be in the core graph'

$roleSchema = Read-Spec $specPath
$roleSchema.roles['TestRole'] = [ordered]@{ description = 'Synthetic test role'; properties = [ordered]@{} }
$roleSchema.nodes.API['can_be'] = @('TestRole')
$roleSchema.nodes.Job['can_be'] = @('TestRole')
$roleSchema.nodes.UserInterface.relationships.Add([ordered]@{
    pattern = '(:UserInterface)-[:NAVIGATES_TO]->(:TestRole)'
    description = 'Synthetic role expansion test'
})
$roleGraph = Get-Graph $roleSchema (Get-Patterns $roleSchema)
$roleEdges = @($roleGraph.Edges | Where-Object { $_.Source -ceq 'UserInterface' -and $_.Kind -ceq 'NAVIGATES_TO' })
Assert ($roleEdges.Count -eq 2 -and @($roleEdges | Where-Object { $_.Values.targetRole -ceq 'TestRole' -and $_.Target -cin @('API', 'Job') }).Count -eq 2) 'Role expansion failed'

$table = [System.IO.File]::ReadAllText($tablePath)
$parts = $table -split '## Proposed core: nodes, roles and relationships\r?\n', 2
Assert ($parts.Count -eq 2) 'Core table not found'
$core = ($parts[1] -split '\r?\n## Relationship consolidation decisions', 2)[0]
$rows = @($core -split '\r?\n' | Where-Object { $_.StartsWith('| `') })
$seenNodes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$seenPatterns = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($row in $rows) {
    $cols = $row.Split('|')
    Assert ($cols.Count -eq 5) 'Invalid table row'
    $owner = [regex]::Match($cols[1], '`([^`]+)`').Groups[1].Value
    Assert ($seenNodes.Add($owner)) "Duplicate table row: $owner"
    $definition = if ($schema.nodes.Contains($owner)) { $schema.nodes[$owner] } else { $schema.roles[$owner] }
    Assert ($null -ne $definition) "Unknown table row: $owner"
    $tableProps = @([regex]::Matches($cols[2], '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
    $yamlProps = @($definition.properties.Keys | Sort-Object)
    Assert (($tableProps -join ',') -ceq ($yamlProps -join ',')) "Node properties differ: $owner"
    foreach ($entry in ($cols[3] -split '<br>')) {
        if ($entry.Trim() -in @('', '—')) { continue }
        $regex = '`([^`]+)` → `([A-Z_]+)(?:\(([^`]*)\))?`(?: \{[^}]+\})?\s+→\s+(?:(many|one)\s+)?`([^`]+)`(?: \[([^\]]*)\])?'
        $m = [regex]::Match($entry, $regex)
        Assert $m.Success "Unrecognized table relationship: $entry"
        $source, $kind, $arguments, $quantity, $target, $bracket = @($m.Groups | Select-Object -Skip 1 | ForEach-Object Value)
        Assert ($source -ceq $owner) 'Incorrect relationship source'
        $key = "(:$source)-[:$kind]->(:$target)"
        Assert ($seenPatterns.Add($key)) "Duplicate table pattern: $key"
        $matches = @($patterns | Where-Object { $_.Source -ceq $source -and $_.Kind -ceq $kind -and $_.Target -ceq $target })
        Assert ($matches.Count -eq 1) "Missing pattern: $key"
        $tableRelProps = @([regex]::Matches($arguments, '[A-Za-z][A-Za-z0-9_]*') | ForEach-Object Value)
        $tableRelProps += @([regex]::Matches($bracket, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value })
        $tableRelProps = @($tableRelProps | Sort-Object)
        $yamlRelProps = @($matches[0].Properties.Keys | Sort-Object)
        Assert (($tableRelProps -join ',') -ceq ($yamlRelProps -join ',')) "Relationship properties differ: $key"
        $cardinality = if ($key -cin $schema.cardinality.unspecified) { 'unspecified' } else { $schema.cardinality.default }
        if (-not $quantity) { $quantity = 'unspecified' }
        Assert ($cardinality -ceq $quantity) "Cardinality differs: $key"
    }
}
Assert ($seenNodes.Count -eq ($schema.nodes.Count + $schema.roles.Count)) 'Missing table node or role'
Assert ($seenPatterns.Count -eq $patterns.Count) 'Missing table pattern'
$common = ($table -split '## Common node properties\r?\n', 2)[1] -split '\r?\n## Common relationship properties', 2
Assert ($common[0] -match '`id`') 'Common id missing from table'

$invalid = Read-Spec $specPath
$invalid.nodes.Program.properties.name.type = 'unsupported'
Expect-Failure { Get-Patterns $invalid } 'Unsupported type'
$invalid = Read-Spec $specPath
$invalid.version = '1'
Expect-Failure { Get-Patterns $invalid } 'Unsupported schema layer or version'
$invalid = Read-Spec $specPath
$invalid.nodes.Program.properties.id = $invalid.node_defaults.id
Expect-Failure { Get-Patterns $invalid } 'Node overrides common property'
$invalid = Read-Spec $specPath
$invalid.nodes.Program.relationships[0].pattern = '(:Program)-[:CALLS]->(:Missing)'
Expect-Failure { Get-Patterns $invalid } 'Unknown endpoint'
$invalid = Read-Spec $specPath
$invalid.nodes.Program['can_be'] = @('Missing')
Expect-Failure { Get-Patterns $invalid } 'Unknown role'
$invalid = Read-Spec $specPath
$invalid.nodes.Program.relationships[0].pattern = '(:Program)-[:CALLS]->(:Program); MATCH (n) DETACH DELETE n'
Expect-Failure { Get-Patterns $invalid } 'Invalid relationship pattern'
$invalid = Read-Spec $specPath
$invalid.nodes.Program.relationships.Add($invalid.nodes.Program.relationships[0])
Expect-Failure { Get-Patterns $invalid } 'Duplicate pattern'
$invalid = Read-Spec $specPath
$invalid.cardinality.unspecified.Add('(:Program)-[:MISSING]->(:Function)')
Expect-Failure { Get-Patterns $invalid } 'Invalid unspecified cardinality'

$temp = Join-Path ([System.IO.Path]::GetTempPath()) ("schema-test-$([guid]::NewGuid()).yaml")
try {
    [System.IO.File]::WriteAllText($temp, "a: 1`na: 2`n")
    Expect-Failure { Read-Spec $temp } 'Duplicate key'
    [System.IO.File]::WriteAllText($temp, '!!python/object/apply:os.system [x]')
    Expect-Failure { Read-Spec $temp } 'Explicit YAML tags'
    [System.IO.File]::WriteAllText($temp, "a: 1`n---`nb: 2")
    Expect-Failure { Read-Spec $temp } 'Exactly one YAML document'
} finally {
    Remove-Item -LiteralPath $temp -Force -ErrorAction Stop
}

$script:dockerCalls = 0
function Invoke-Docker([string[]]$Arguments, [string]$InputText = '') {
    $script:dockerCalls++
    return '[{"Config":{"Labels":{},"Env":[]}}]'
}
Expect-Failure { Refresh-Graph $graph } 'ownership label'
Assert ($script:dockerCalls -eq 1) 'Ownership check was not first'

function Invoke-Docker([string[]]$Arguments, [string]$InputText = '') {
    return '[{"Config":{"Labels":{"code-schema.catalogue":"code-schema:core"},"Env":[]}}]'
}
Expect-Failure { Refresh-Graph $graph } 'different database'

function Invoke-Docker([string[]]$Arguments, [string]$InputText = '') {
    return '[{"Config":{"Labels":{"code-schema.catalogue":"code-schema:core"},"Env":["NEO4J_initial_dbms_default__database=code-schema"]}}]'
}
$script:cypherCalls = 0
function Invoke-Cypher([string]$Text) {
    $script:cypherCalls++
    return "foreignNodes`n1"
}
Expect-Failure { Refresh-Graph $graph } 'noncatalogue nodes'
Assert ($script:cypherCalls -eq 1) 'Foreign node guard did not stop refresh'
$script:cypherCalls = 0
function Invoke-Cypher([string]$Text) {
    $script:cypherCalls++
    if ($script:cypherCalls -eq 1) { return "foreignNodes`n0" }
    return "foreignRelationships`n1"
}
Expect-Failure { Refresh-Graph $graph } 'noncatalogue relationships'
Assert ($script:cypherCalls -eq 2) 'Foreign relationship guard did not stop refresh'

$script:cypherCalls = 0
$script:refreshScript = ''
function Invoke-Cypher([string]$Text) {
    $script:cypherCalls++
    switch ($script:cypherCalls) {
        1 { return "foreignNodes`n0" }
        2 { return "foreignRelationships`n0" }
        3 { $script:refreshScript = $Text; return '' }
        4 { return "nodes`n$($graph.Nodes.Count)" }
        5 { return "relationships`n$($graph.Edges.Count)" }
        default { throw 'Unexpected Cypher request' }
    }
}
Refresh-Graph $graph
Assert ($script:refreshScript.StartsWith(":begin`n") -and $script:refreshScript.EndsWith(':commit')) 'Refresh must use a transaction'
Assert ($script:refreshScript.Contains('MATCH (n {catalogueId: "code-schema:core"}) DETACH DELETE n;')) 'Refresh must delete only owned nodes'
Assert (-not $script:refreshScript.Contains('MATCH (n) DETACH DELETE')) 'Unscoped deletion is forbidden'
Assert ($script:cypherCalls -eq 5) 'Refresh did not perform both verification checks'

Write-Output "PowerShell schema tests passed ($Model): table parity, validation, role expansion and refresh guards."
