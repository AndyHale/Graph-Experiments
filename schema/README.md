# Core schema visual design model

[technical-core-schema.yaml](technical-core-schema.yaml) is the readable,
**provisional** technical specification.
It follows the manually reviewed core tables in the
[review document](../notes/technical-core-schema.md). It is not an agreed
standard, a migration of CardDemo or a KDM implementation. The older broader
model remains in [the historical union](../notes/schema-history/core-union-legacy.yaml);
its [provenance](../notes/schema-history/provenance.yaml) and
[layer annotations](../notes/schema-history/layer-review.yaml) are
historical and have not yet been reconciled with the current core.

The review table is manually maintained. Update it and the YAML together, then
run the tests to compare their node and role properties, relationship patterns,
pattern properties and target cardinalities. The review table is not generated
or overwritten by the PowerShell tools.

`node_defaults.id` describes a stable internal string identifier intended for
every stored concrete asset, unique within the graph's identity namespace and
retained across renames and reingestion. Natural names, paths and scope
relationships remain available for lookup and reconciliation. The namespace,
allocation, persistence and matching rules still need an ingestion design;
the illustrative graph does not implement or enforce them.
Candidate matching keys and outstanding scope decisions for every mainframe
type are tracked in the [identity strategy](../notes/identity-strategy.md).
`SourceUnit.filePath` includes the filename and is relative to the source root;
`fileDirectory` contains its parent path, with an empty string for the root.
`fileName` includes the extension, and `fileExtension` is optional. These
properties are also inherited by `Copybook`.

```powershell
.\schema\test.ps1
```

The core contains 18 candidate node types, no roles and 74 relationship
patterns. The core-only illustration has 18 nodes and 75 relationships;
core plus mainframe currently has 47 nodes and 888 illustrative relationships.
The database must be refreshed after changes to the YAML.

## Mainframe extension

[technical-mainframe-schema.yaml](technical-mainframe-schema.yaml) records the
agreed mainframe types, additional labels and relationship patterns in the
[mainframe review](../notes/technical-mainframe-schema.md). A label is applied
to the same node as one of its listed `base_types`; core properties and
relationships remain available. Standalone mainframe `nodes` use the core
common node ID. `core_extensions` adds properties to an existing core type in
this layer; `executionContexts` is placed on `Program` here pending a final
cross-platform placement decision.

The extension's multi-label relationship patterns restrict endpoints to the
specified labels. Subapplication containment must be acyclic; this is a model
requirement, not an enforced database constraint. `PERFORMS` describes named
targets, not a complete control-flow graph. Do not treat recorded targets as a
complete THRU range. Range and statement-site modeling is deferred.

Reuse core patterns for source definitions and inclusion, job execution and
scheduling, data access, messaging and store containment. The old source-derived
job ID maps to core `Job.sourceId`; JCL source is linked through
`SourceUnit -> DEFINES -> Job`. The former map-use detail, source-location
traceability and evidence remain for separate review.

Jobs may have zero or more recorded `JobStep` declarations. A direct
`Job -> EXECUTES -> Program` remains valid for a step-free job or an explicitly
supported summary; a missing step is not proof that none exists. The optional
step sequence is declaration order, not execution order or proof of a run.
`JobStep:JCLStep` describes a JCL declaration inside a job or reusable PROC.
Its `sourceLine` is the one-based declaration line in the owning source file
when known. Find the file via the owning job or procedure's incoming
`SourceUnit -> DEFINES` relationship; a call-specific effective step instead
links to that declaration via `DERIVED_FROM`. This is not a full evidence model.
Its `targetExpression`, when captured, is the source program or procedure
target expression from the `EXEC` statement, including unresolved symbols;
it is not proof of a resolved target or the target after call-specific
substitution. Follow `EXECUTES` or `INVOKES` for supported resolved targets.
The expression belongs to the declaration; an effective step must follow
`DERIVED_FROM` to inspect it rather than treating it as its effective target.
`JobStep:EffectiveJCLStep` describes a derived step in one call context, not a
declaration or execution. Each procedure-calling step links to its immediate
effective steps with core `HAS_STEP`; each effective step links back to its shared
procedure declaration with `DERIVED_FROM`. An effective step can itself call a
nested procedure. Effective steps must be distinct for each invocation path,
including repeated calls, and must never be treated as observed runs. Expansion
may be incomplete; consult importer findings, not the absence of child steps.
Completeness metadata is deferred to a future analysis layer.

For job-level impact questions, follow one or more `HAS_STEP` links before
following access edges. These are immediate-parent links, not direct job-to-
descendant shortcuts. The origin link is mainframe-specific.
Avoid counting an effective step and its procedure declaration as two
independent executions or blindly combining procedure defaults with overrides.

### Step conditions

`Job` has an optional `conditionExpressions` property
for job-scoped conditions. Immediate `Job -> HAS_STEP -> JobStep` and
`JobStep -> HAS_STEP -> JobStep` relationships have the same property for
their local step context. The mainframe procedure-to-declared-step relationship
also has this property. `JobStep.condition` is a legacy summary; prefer
the relationship properties for the containing context.

| Property | Type | Meaning |
| --- | --- | --- |
| `conditionExpressions` | `list[string]` | Captured source conditions or readable enclosing-branch context in this scope. The strings are not a complete executable formula; an absent or empty list proves no absence unless analysis is complete. |

For a child, inspect the job and **every** `HAS_STEP` relationship along its
invocation path. The graph does not currently record whether captured
conditions are complete; consult importer findings. An empty
condition list is not a claim that the step always runs. JCL `COND` is a bypass
test; do not describe it as a positive run condition.

For example, this generic query shows steps and the captured context without
evaluating conditions or assuming that capture is complete:

```cypher
MATCH p=(job:Job {name: $jobName})-[:HAS_STEP*1..]->(step:JobStep)
RETURN step.name AS step, job.conditionExpressions AS jobConditions,
       [r IN relationships(p) | {
         expressions: coalesce(r.conditionExpressions, [])
       }] AS stepContexts
```

Different invocation paths are intentionally separate; use `DISTINCT` if
listing step nodes without paths. Sequence remains local to each parent; global
ordering, complete evaluation and the evidence layer are not supplied by this
query. See the [jobs and steps design decision](../notes/graph-design-decisions.md#generic-traversal-of-procedure-expanded-steps).

Core `Job -> USES_LIBRARY -> DataContainer` and
`JobStep -> USES_LIBRARY -> DataContainer` express configured search paths,
not proof that an executable was found there. JCL DD name and original
concatenation position enrich the inherited relationships. Job-level `JOBLIB`
is not automatically copied to every step; detailed search precedence and
deployed executable containment remain open.

Core `JobStep -> READS/WRITES -> DataContainer` expresses supported possible
access, not allocation or proof of a run. Mainframe `relationship_extensions`
adds optional DD name, concatenation position, declared dataset expression and
limited explicitly mapped control-input provenance to the **same inherited
relationship**, alongside core access properties. These source references and
fingerprints are not a complete evidence model.
Repeated or concatenated dataset references require separate relationships;
positions must preserve the source order, including gaps for unresolved members.
No read or write is inferred merely from a DD or its disposition.

The standalone mainframe `JCLProcedure` represents a reusable procedure, not
a `Program`. `JCLDD` records a source DD entry, including recognized unresolved
dataset expressions, with `DECLARES_DD` from the source job, declared step or
procedure. It may `REFERENCES` a known source-scoped `DataContainer`. Neither
relationship implies a read, write, deployment identity or effective allocation.
Its `name`, `datasetExpression`, `position` and `sourceLine` properties are
described in the YAML; all nodes also have `id`. The `kind` property describes
the source declaration, not access or resolved allocation:

| `JCLDD.kind` | Meaning |
| --- | --- |
| `dataset` | A dataset name or expression was declared; it may be unresolved. |
| `inStream` | Input is declared as `DD *` or `DD DATA`. |
| `dummy` | A `DUMMY` declaration. |
| `spool` | A `SYSOUT` declaration. |
| `unknown` | The source is unsupported, incomplete or ambiguous; absence also means unknown. |

These are documented values rather than database-enforced constraints.

The schema shape does not itself expand procedures, apply overrides, resolve
symbols, or produce a complete inventory of configured resources. Dispositions,
in-stream data, spool output, `DUMMY` and neutral configured-use relationships remain open. No step-to-data edge is
created if the target or access is unknown; missing edges are not proof of
absence. See the [parser review workshop](../notes/parser-review-workshop.md)
for review and completeness considerations. The CardDemo importer implements a
limited subset of step extraction, procedure expansion, COBOL and IDCAMS access; see
its [coverage and limitations](../importers/carddemo/README.md).

Application entry assessment patterns, including mainframe-specific targets,
are not yet implemented. Their eventual schema placement remains for review.
Route details and other deferred concepts in the review are not implied by
their absence here.

Select `-Model core-plus-mainframe` to validate and load this extension with core.
Each allowed base/label pair has its own illustrative node with both labels;
the core-only type node remains a separate illustration, not a duplicate real
asset. The visualizer expands inherited core patterns across applicable
illustrative endpoints, accounting for the larger relationship count. These
edges show allowed patterns, not known calls, data access or executions.
Mainframe-specific relationship cardinality is unspecified.

## Connect with G.V()

| Setting | Value |
| --- | --- |
| Connection/Bolt URL | `bolt://127.0.0.1:19687` |
| Database | `code-schema` |
| Authentication | None / disabled |
| Neo4j Browser | <http://127.0.0.1:19474> |
| Container | `code-schema-design` |
| Persistent data volume | `code-schema-design-data` |

This is a **direct visual model**, not real application data. It has one
illustrative node per type or base/label pair, with actual labels such as
`Application`, `Program` or `Program:COBOLProgram`. Its `READS` edges illustrate proposed patterns,
not observed reads. Every node and edge has `schemaIllustration: true`.

Select database `code-schema`, then use Neo4j's schema view:

```cypher
CALL db.schema.visualization();
```

**Neo4j 5 caveat:** that procedure estimates endpoint combinations from
statistics and can show relationships not present in the model. For the exact
YAML-generated picture, including isolated types, run:

```cypher
MATCH (n)
OPTIONAL MATCH (n)-[r]->(m)
RETURN n, r, m;
```

Set G.V.'s node caption to `name` or `displayName`. For a less busy neighborhood:

```cypher
MATCH (p:Program)-[r]->(target)
RETURN p, r, target;
```

Type nodes expose `description` and `propertiesJson` (common plus type-specific
property definitions). Role metadata is currently empty; it is not an entry assessment.
Pattern edges carry `description`, original YAML `pattern`, `targetCardinality`
and `propertiesJson` (common plus pattern-specific definitions). Layer notes and
unresolved entry mappings are kept in the review document, not the core YAML.

The earlier `SchemaType`, `SchemaRole`, `SchemaProperty` and `SchemaLayer`
catalogue nodes have been replaced. Queries using those labels no longer apply.
Property definitions are metadata, not constraints. The illustrative node
`id` identifies the schema type in this design graph, not a real asset; other
candidate properties are not individually populated for G.V.
Target cardinality `many` permits multiple targets but requires none;
`unspecified` means the table has not selected a cardinality. Neither is
enforced by Neo4j.

## Edit and refresh

Use PowerShell 7 and the `powershell-yaml` module version 0.4.12 or later.
From the workspace root, with Docker Desktop running:

```powershell
# One-time dependency installation, for the current user.
Install-Module powershell-yaml -MinimumVersion 0.4.12 -Scope CurrentUser

# Validate without touching Docker.
.\schema\build.ps1 -Model core-only
.\schema\build.ps1 -Model core-plus-mainframe

# Test core alone or core plus mainframe.
.\schema\test.ps1 -Model core-only
.\schema\test.ps1 -Model core-plus-mainframe

# Refresh the design database with the selected model.
.\schema\build.ps1 -Model core-plus-mainframe -Load
```

`build.ps1` and `test.ps1` call the existing `catalogue.ps1` and
`test-catalogue.ps1` implementations; the older commands remain supported.
The schema and CardDemo scripts share only the helpers in
[`scripts\graph-helpers.ps1`](../scripts/graph-helpers.ps1).

The catalogue defaults to `core-only`; the test script defaults to `core-plus-mainframe`,
which also runs the core tests. A core refresh removes the mainframe illustration.
Rerun the graph query in G.V. after a refresh. Refresh replaces the owned
visual model in one transaction, so removed definitions disappear too. Internal
Neo4j element IDs change; don't bookmark those as stable identifiers. The
model's `id` and `catalogueId` properties identify the illustrative catalogue
nodes, not real system assets.

**Edit the YAML, not the model in G.V.** Manual changes to owned illustrative
nodes/edges are overwritten. Refresh is restricted to this named container and
database, checks its ownership label and refuses a database with unowned
nodes or relationships. It is not a general-purpose loader. Do not mix in real code or other
graphs, or run concurrent writers. CardDemo's loaders and data are separate and
unchanged.

The reader rejects explicit YAML tags and duplicate keys, checks
property types, identifiers, endpoint references and duplicate patterns, then
expands relationship families into individual patterns. Types and properties
are proposals; no instance constraints or extraction rules are generated.

## Layering and entry points

- `technical-core-schema.yaml` defines shared types and meanings first.
- The core does not define an `EntryPoint` role or label. Application entry
  assessment remains planned but is not implemented. Database triggers and
  their assessment are deferred; status, evidence and targets remain for review.
- The former `UserInterface → NAVIGATES_TO → EntryPoint` pattern is deferred
  for later-layer review, including concrete targets and navigation semantics.
- There are no catalogue bookkeeping nodes or edges in the new view.
- Eleven entry-family candidates are tracked in the review notes. Distinct CICS/IMS declarations,
  MQ activation, task starts, database routes, callbacks and other routes
  still need the mainframe/platform layer; they have **not** been flattened
  into Job, Transaction or MessageContainer.
- Simple job dependencies are represented; entry-to-entry transitions,
  complex conditions, step-level detail, alias identity, utility/copybook
  granularity and field-level usage remain review work. Inclusion of generic
  support types does not mean every mainframe property has been mapped.
- The loader supports core alone or the specific mainframe extension; arbitrary
  extensions and general cross-layer rules are not implemented.

## Container lifecycle

Neo4j Community supports one standard user database per DBMS, so this uses a
separate Community container instead of changing the CardDemo database.
The installed server is Neo4j Community 5.26.34.

The new container is already running. If it is stopped:

```powershell
docker start code-schema-design
```

Wait for Neo4j to become ready before loading. Data persists in the named volume
across container restarts; a restart and repeated refresh were verified.
Deleting the volume would delete the catalogue data.

APOC Core 5.26.34 is installed from the matching JAR bundled with the Neo4j
image. It survives a restart of this container, but the plugin directory is in
the container filesystem rather than the data volume, so it must be installed
again if the container is recreated. Check it with:

```cypher
RETURN apoc.version();
```

For schema inspection, only `apoc.meta.graph`, `apoc.meta.schema` and
`apoc.meta.data` are configured as unrestricted in this container's
`neo4j.conf`. That configuration also survives container restart, but not
recreation. These procedures can inspect database internals; this is a
local-only design instance, not a production security configuration.

APOC provides additional procedures; it does not by itself guarantee how G.V.
renders a result. The exact-model query above returns nodes and relationships
directly without requiring APOC.

For reference, the creation settings were:

```powershell
docker volume create --label code-schema.catalogue=code-schema:core code-schema-design-data
docker run --detach --pull never --name code-schema-design `
  --label code-schema.catalogue=code-schema:core `
  --publish 127.0.0.1:19474:7474 `
  --publish 127.0.0.1:19687:7687 `
  --mount type=volume,source=code-schema-design-data,target=/data `
  --env NEO4J_AUTH=none `
  --env NEO4J_initial_dbms_default__database=code-schema `
  --env NEO4J_server_bolt_advertised__address=127.0.0.1:19687 `
  --env NEO4J_server_http_advertised__address=127.0.0.1:19474 `
  --env NEO4J_server_memory_heap_initial__size=256m `
  --env NEO4J_server_memory_heap_max__size=512m `
  --env NEO4J_server_memory_pagecache_size=128m `
  neo4j:5-community
```

These are creation commands, not refresh commands; don't rerun against existing
resources. The image was reused locally, not downloaded. If recreating elsewhere,
review image availability, names, ports and volume ownership first.

After recreating this same Neo4j 5.26.34 container, install the bundled plugin
and restart it (check the JAR name first if using another Neo4j version):

```powershell
docker exec code-schema-design cp /var/lib/neo4j/labs/apoc-5.26.34-core.jar /var/lib/neo4j/plugins/apoc-5.26.34-core.jar
docker exec code-schema-design sh -c 'printf "\ndbms.security.procedures.unrestricted=apoc.meta.graph,apoc.meta.schema,apoc.meta.data\n" >> /var/lib/neo4j/conf/neo4j.conf'
docker restart code-schema-design
```

Only add that setting once; inspect the configuration first if it already
exists, and merge procedure names instead of adding a duplicate setting.

Both ports bind only to localhost. **Authentication is disabled:** this is only
for non-sensitive design metadata. Do not load client source, credentials,
personal data or production configuration into it.
