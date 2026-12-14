# Lucid brief: code-base graph design

Pictures and prompts for Lucid AI. They follow the order of the write-up: our approach, three examples of
platforms building on the core, the core schema, then the core schema with the mainframe layered on.

## How to use this

1. Start each Lucid AI session by pasting the **Notation** block below.
2. For each page, upload its picture as a reference and paste its prompt. Ask for one page at a time.
3. AI diagram tools often simplify detailed styling (joined label pills, cards on arrows). Expect to tidy
   colours and spacing by hand; the pictures are the source of truth.
4. Pages 6 to 13 are generated from `technical-core-schema.yaml` and `technical-mainframe-schema.yaml`. If the
   YAML changes, regenerate the pictures and these prompts rather than editing them by hand.

## Notation (paste first)

```text
Use this notation for every diagram in this document.

NODES: rounded cards with a coloured header strip and a white body.
- Header: the node's labels as one joined strip of pills, written like Cypher, e.g. :Program:COBOLProgram.
- Header colour = the file that defines the node's type:
  core #FBE3CF (orange), mainframe #DDE3EA (slate), .NET #E7E0F5 (purple), Java #D5ECEF (teal),
  business #DCE7FC (blue), DevOps #D7F0E1 (green).
- Pill colours: core = orange outline (#D9772B) on cream (#FFF4EA) with brown text (#9A4A0F);
  mainframe = white text on #334155; .NET = white on #5B3F99; Java = white on #0F5F6B.
- Body: one row per property: a small dot in the defining file's colour, the property name in a monospace font,
  then its type (schema pages) or an example value (example pages), and on the right a small tag naming the label or file it came from.
- "May also be" row (schema pages only): a row of platform pills under the header listing labels a node of this type can carry.
- Ghost node: a small dashed grey box holding only the label; it is drawn in full on another page.

RELATIONSHIPS: arrows. When a relationship has properties, put a small card on the arrow.
- Card: header pill [:TYPE] in the defining file's colour, then property rows in the same style as nodes.
- Arrow colour: grey #5B6470 for core relationships, slate #334155 for mainframe ones.
- Relationship family: one card listing "from: <source types>" with a dashed arrow to its target, instead of one arrow per source.
- Self relationship with properties: a card beside the node, joined by a plain thin line, with a row "↻ Job → Job".

STYLE: light warm-grey page (#F7F7F5), Inter or a similar sans for text, a monospace font for labels and properties,
generous spacing, straight or gently curved connectors, no shadows except a faint one on cards.
```

## 1 · Our approach

Picture: `01-approach.png`

```text
Recreate this page as the introduction to the design. It is a text page with a small stacked diagram, not a graph.
Title "Our approach", with the strapline: One canonical graph for any client code base, built in layers. A shared core every platform builds on, technology layers for mainframe, .NET and Java, and side layers for other concerns such as business and DevOps.
Three columns:
1. GOAL, "Answer modernisation questions fast": If I change this, what else is affected? What are all the ways into the system? Which programs and files are used, and which aren't? How confident are we in each finding? Where does a business feature enter the code?
2. RATIONALE, "A spec we can iterate on together": YAML in Git is the single source of truth. A script checks the spec and generates Neo4j constraints, docs and these diagrams. KDM gives the core neutral names. Layers let us grow one part at a time.
3. LAYERS, "Everything builds on the core": three stacked boxes, top to bottom: Side layers (blue; business and DevOps files: new nodes beside the core, linked only to core), Technology layers (pale violet; technical-*-schema.yaml: labels on core nodes, plus their own nodes bound to core; pills :COBOLProgram, :CSharpClass, :JavaClass), Core (orange; technical-core-schema.yaml: neutral types every code base has).
Below, RULES in two columns: 1 Core is the foundation. 2 Technology layers overlay core nodes. 3 Technology layers may add their own nodes. 4 Side layers add nodes beside the core. 5 Generic relationships, specific properties. 6 Source evidence, not runtime. Use the wording in the picture.
Bottom right, HOW TO READ OUR DIAGRAMS: a small key showing header colour swatches, a joined label strip, property dots, a [:WRITES] relationship card and the three arrow styles.
```

## 2 · Example: mainframe

Picture: `02-example-mainframe.png`

```text
Draw a small example graph in the notation. Title "Mainframe: an online payment in CICS". Strapline: A CICS entry starts a transaction, which initiates a COBOL program that updates a Db2 table.
Top row, left to right:
- Node :Transaction (slate header). Row: name "PAY1".
- Slate arrow with card [:INITIATES] (no properties).
- Node :Program:COBOLProgram (orange header; :Program pill orange, :COBOLProgram pill slate). Rows: name "PAYCALC" (tag :Program), executionContexts ["online"] (slate dot, tag mainframe).
- Grey arrow with orange card [:WRITES]. Rows: accessMethod "SQL", operationTypes ["update"].
- Node :DataContainer:Db2Table (orange header). Rows: name "CUSTOMER", kind "table".
Under the Transaction: node :CicsEntry (slate header; rows name "PAY1", transactionId "PAY1", definitionGroup "PAYGRP") with a slate arrow and card [:STARTS] pointing up to the Transaction.
Bottom middle, three notes: orange headers are core types that the mainframe file labels; slate headers are mainframe-only nodes bound to the core through INITIATES; WRITES is a core relationship family. Bottom right: the Cypher shown in the picture.
```

## 3 · Example: .NET

Picture: `03-example-dotnet.png`

```text
Same layout as the mainframe example. Title ".NET: the same payment in ASP.NET". Strapline: An API endpoint is handled by a C# method, defined in a controller class, that updates SQL Server.
Top row: node :API (orange; rows name "PayBill", verb "POST", url "/bills") -> grey arrow, card [:HANDLED_BY] -> node :Function:CSharpMethod (orange header, :CSharpMethod pill purple; rows name "Pay", complexity 4.0) -> grey arrow, card [:WRITES] (rows accessMethod "EF Core", operationTypes ["update"], dbSet "Customers" with a purple dot tagged .net) -> node :DataContainer:SqlServerTable (rows name "Customer", kind "table").
Under the Function: node :Program:CSharpClass (rows name "BillController", namespace "Billing.Api") with a grey arrow and card [:DEFINES] pointing up to the Function.
Notes: all headers are orange because everything maps onto core types; no .NET-only nodes are needed; mark the .NET labels as proposed.
```

## 4 · Example: Java

Picture: `04-example-java.png`

```text
Same layout as the .NET example, with teal (#0F5F6B) Java pills. Title "Java: the same payment in Spring".
:API (PayBill, POST, /bills) -[:HANDLED_BY]-> :Function:JavaMethod (name "pay", complexity 4.0) -[:WRITES {accessMethod "JPA", operationTypes ["update"], repository "CustomerRepo" (teal dot, tag java)}]-> :DataContainer:OracleTable (name "CUSTOMER", kind "table").
Under the Function: :Program:JavaClass (name "BillController", package "com.acme.billing") -[:DEFINES]-> up to the Function.
Note: the same query, "what writes to CUSTOMER?", finds the COBOL program, the C# method and the Java method alike. Mark the Java labels as proposed.
```

## 5 · How to read the diagrams

Picture: `05-notation-reference.png`

```text
Recreate this as a table (not a diagram) with columns: Element, How it's drawn, Defined in, Example, What it means.
Copy the twelve rows from the picture, and in the "How it's drawn" column draw the small visual (swatch, pill, dot or line) before the words.
```

## 6 · Core schema: map

Picture: `06-core-schema-map.png`

```text
Draw the whole core schema as a map, WITHOUT properties: each node shows only its label pill and a grey "N properties" line.
Group nodes into five soft rounded regions: Applications and code, Batch, Data, Messaging, Notifications.
Draw every relationship as a labelled arrow (no cards on this page). Draw relationship families as cards listing "from:" sources with a dashed arrow to their target.
Content:
Nodes:
- :Application (core, orange header). Show '9 properties'.
- :Module (core, orange header). Show '8 properties'.
- :Program (core, orange header). Show '1 property'.
- :Function (core, orange header). Show '3 properties'.
- :SourceUnit (core, orange header). Show '4 properties'.
- :UserInterface (core, orange header). Show '1 property'.
- :API (core, orange header). Show '5 properties'.
- :ExternalSystem (core, orange header). Show '7 properties'.
- :Job (core, orange header). Show '9 properties'.
- :JobStep (core, orange header). Show '3 properties'.
- :Scheduler (core, orange header). Show '1 property'.
- :DataStore (core, orange header). Show '6 properties'.
- :DataContainer (core, orange header). Show '5 properties'.
- :DataEntity (core, orange header). Show '1 property'.
- :MessageStore (core, orange header). Show '2 properties'.
- :MessageContainer (core, orange header). Show '2 properties'.
- :NotificationStore (core, orange header). Show '2 properties'.
- :Notification (core, orange header). Show '1 property'.
Relationships (arrows; a card on the arrow when it has properties):
- Application -[:CONSUMES]-> DataEntity, grey.
- Application -[:CONTAINS]-> Module, grey.
- Application -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- Module -[:HAS]-> Program, grey.
- Module -[:PROVIDES]-> API, grey.
- Program -[:CALLS]-> Program, grey. Self relationship: draw the card beside the node with '↻'.
- Program -[:DEFINES]-> Function, grey.
- Program -[:TRANSFERS_CONTROL_TO]-> Program, grey. Self relationship: draw the card beside the node with '↻'.
- Function -[:CALLS]-> Function, grey.
- Function -[:CALLS]-> Program, grey.
- DataStore -[:CONTAINS]-> DataContainer, grey.
- DataContainer -[:STORES]-> DataEntity, grey.
- MessageStore -[:CONTAINS]-> MessageContainer, grey.
- NotificationStore -[:HAS]-> Notification, grey.
- API -[:HANDLED_BY]-> Function, grey.
- Job -[:DEPENDS_ON]-> Job, grey. Self relationship: draw the card beside the node with '↻'.
- Job -[:EXECUTES]-> Program, grey.
- Job -[:HAS_STEP]-> JobStep, grey.
- Job -[:RECEIVES]-> Notification, grey.
- Job -[:SUBMITS]-> Job, grey.
- Job -[:USES_LIBRARY]-> DataContainer, grey.
- JobStep -[:EXECUTES]-> Program, grey.
- JobStep -[:HAS_STEP]-> JobStep, grey. Self relationship: draw the card beside the node with '↻'.
- JobStep -[:USES_LIBRARY]-> DataContainer, grey.
- Scheduler -[:SCHEDULES]-> Job, grey.
- ExternalSystem -[:CONSUMES]-> DataEntity, grey.
- ExternalSystem -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- ExternalSystem -[:PROVIDES]-> API, grey.
- UserInterface -[:INVOKES]-> Function, grey.
- SourceUnit -[:INCLUDES]-> SourceUnit, grey.
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:READS] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: not shown on this page.
- [:WRITES] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: not shown on this page.
- [:SENDS_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: not shown on this page.
- [:RECEIVES_FROM] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: not shown on this page.
- [:SUBSCRIBES_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: not shown on this page.
- [:RECEIVES] from Program, Function, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:SENDS] from Program, Function, Job, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> API, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> DataStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> MessageStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> NotificationStore, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> DataEntity, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Function, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Job, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Program, orange card. Properties: not shown on this page.
```

## 7 · Core schema: Batch

Picture: `07-core-batch.png`

```text
Draw one area of the core schema in full, in the notation: nodes with all their properties (types, not values), relationship cards for relationships that have properties, family cards, and ghost nodes for other areas.
All nodes on this page are core: orange headers.
Content:
Nodes:
- :Job (core, orange header). Properties: code (string); cronSchedule (string); description (string); jobType (string); name (string); scheduleSummary (string); sourceId (string); triggerType (string); conditionExpressions (list[string]).
- :JobStep (core, orange header). Properties: condition (string); name (string); sequence (integer).
- :Scheduler (core, orange header). Properties: name (string).
Relationships (arrows; a card on the arrow when it has properties):
- Job -[:DEPENDS_ON]-> Job, grey. Card properties: condition (string); requiredOutcome (string); timeWindow (string). Self relationship: draw the card beside the node with '↻'.
- Job -[:EXECUTES]-> Program, grey.
- Job -[:HAS_STEP]-> JobStep, grey. Card properties: conditionExpressions (list[string]).
- Job -[:RECEIVES]-> Notification, grey. Card properties: payloadType (string).
- Job -[:SUBMITS]-> Job, grey.
- Job -[:USES_LIBRARY]-> DataContainer, grey.
- JobStep -[:EXECUTES]-> Program, grey.
- JobStep -[:HAS_STEP]-> JobStep, grey. Card properties: conditionExpressions (list[string]). Self relationship: draw the card beside the node with '↻'.
- JobStep -[:USES_LIBRARY]-> DataContainer, grey.
- Scheduler -[:SCHEDULES]-> Job, grey. Card properties: schedule (string).
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:DEFINES] from SourceUnit -> Job, orange card. Properties: not shown on this page.
Ghost nodes (dashed grey boxes, label only, drawn in full on another page): :DataContainer, :Notification, :Program.
```

## 8 · Core schema: Applications and code

Picture: `08-core-applications-and-code.png`

```text
Draw one area of the core schema in full, in the notation: nodes with all their properties (types, not values), relationship cards for relationships that have properties, family cards, and ghost nodes for other areas.
All nodes on this page are core: orange headers.
Content:
Nodes:
- :Application (core, orange header). Properties: architecturePattern (string); codeType (string); description (string); linesOfCode (integer); logicalName (string); physicalName (string); shortName (string); size (string); workloadType (string).
- :Module (core, orange header). Properties: codeType (string); framework (string); layer (string); linesOfCode (integer); moduleType (string); name (string); purpose (string); workloadType (string).
- :Program (core, orange header). Properties: name (string).
- :Function (core, orange header). Properties: complexity (float); linesOfCode (integer); name (string).
- :SourceUnit (core, orange header). Properties: fileDirectory (string); fileExtension (string); fileName (string); filePath (string).
- :UserInterface (core, orange header). Properties: name (string).
- :API (core, orange header). Properties: logicalType (string); name (string); physicalType (string); url (string); verb (string).
- :ExternalSystem (core, orange header). Properties: architecturePattern (string); codeType (string); description (string); logicalName (string); physicalName (string); shortName (string); workloadType (string).
Relationships (arrows; a card on the arrow when it has properties):
- Application -[:CONSUMES]-> DataEntity, grey.
- Application -[:CONTAINS]-> Module, grey.
- Application -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- Module -[:HAS]-> Program, grey.
- Module -[:PROVIDES]-> API, grey.
- Program -[:CALLS]-> Program, grey. Card properties: mechanism (string). Self relationship: draw the card beside the node with '↻'.
- Program -[:DEFINES]-> Function, grey.
- Program -[:TRANSFERS_CONTROL_TO]-> Program, grey. Card properties: mechanism (string). Self relationship: draw the card beside the node with '↻'.
- Function -[:CALLS]-> Function, grey.
- Function -[:CALLS]-> Program, grey.
- API -[:HANDLED_BY]-> Function, grey.
- Job -[:EXECUTES]-> Program, grey.
- JobStep -[:EXECUTES]-> Program, grey.
- ExternalSystem -[:CONSUMES]-> DataEntity, grey.
- ExternalSystem -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- ExternalSystem -[:PROVIDES]-> API, grey.
- UserInterface -[:INVOKES]-> Function, grey. Card properties: action (string); condition (string).
- SourceUnit -[:INCLUDES]-> SourceUnit, grey.
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:CONSUMES] from Program, Function, ExternalSystem -> API, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Function, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Program, orange card. Properties: not shown on this page.
Ghost nodes (dashed grey boxes, label only, drawn in full on another page): :DataEntity, :Job, :JobStep.
```

## 9 · Core schema: Data, Messaging, Notifications

Picture: `09-core-data-messaging-notifications.png`

```text
Draw one area of the core schema in full, in the notation: nodes with all their properties (types, not values), relationship cards for relationships that have properties, family cards, and ghost nodes for other areas.
All nodes on this page are core: orange headers.
Content:
Nodes:
- :DataStore (core, orange header). Properties: description (string); logicalName (string); logicalType (string); physicalName (string); physicalType (string); shortName (string).
- :DataContainer (core, orange header). Properties: dataCategory (string); description (string); kind (string); name (string); principalDataEntity (string).
- :DataEntity (core, orange header). Properties: name (string).
- :MessageStore (core, orange header). Properties: name (string); physicalType (string).
- :MessageContainer (core, orange header). Properties: logicalType (string); name (string).
- :NotificationStore (core, orange header). Properties: logicalType (string); name (string).
- :Notification (core, orange header). Properties: name (string).
Relationships (arrows; a card on the arrow when it has properties):
- Application -[:CONSUMES]-> DataEntity, grey.
- Application -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- DataStore -[:CONTAINS]-> DataContainer, grey.
- DataContainer -[:STORES]-> DataEntity, grey.
- MessageStore -[:CONTAINS]-> MessageContainer, grey.
- NotificationStore -[:HAS]-> Notification, grey.
- Job -[:RECEIVES]-> Notification, grey. Card properties: payloadType (string).
- Job -[:USES_LIBRARY]-> DataContainer, grey.
- JobStep -[:USES_LIBRARY]-> DataContainer, grey.
- ExternalSystem -[:CONSUMES]-> DataEntity, grey.
- ExternalSystem -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:READS] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: accessMethod (string).
- [:WRITES] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: accessMethod (string); operationTypes (list[string]).
- [:SENDS_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: payloadType (string); messageName (string); deliveryStyle (string).
- [:RECEIVES_FROM] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: payloadType (string); messageName (string).
- [:SUBSCRIBES_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: filter (string).
- [:RECEIVES] from Program, Function, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:SENDS] from Program, Function, Job, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> DataStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> MessageStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> NotificationStore, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> DataEntity, orange card. Properties: not shown on this page.
Ghost nodes (dashed grey boxes, label only, drawn in full on another page): :Application, :ExternalSystem, :Job, :JobStep.
```

## 10 · Core plus mainframe: map

Picture: `10-core-plus-mainframe-map.png`

```text
Same as the core map (page 6), now with the mainframe file layered on:
- Core nodes keep orange headers, and gain a "may also be" row of slate pills.
- Mainframe-only nodes (:CicsEntry, :Transaction, :ImsEntry, :JCLProcedure, :JCLDD) have slate headers and sit in the region they belong to.
- Mainframe relationships are slate arrows; slate family cards show where the mainframe adds properties to core relationships.
Content:
Nodes:
- :Application (core, orange header). May also be: :AliasApplication (slate chips under the header). Show '10 properties'.
- :Module (core, orange header). May also be: :SubApplication, :AliasApplication (slate chips under the header). Show '9 properties'.
- :Program (core, orange header). May also be: :COBOLProgram, :AssemblerProgram, :REXXProgram, :CProgram, :RPGProgram, :NaturalProgram, :Utility (slate chips under the header). Show '2 properties'.
- :Function (core, orange header). May also be: :COBOLParagraph, :COBOLSection (slate chips under the header). Show '5 properties'.
- :SourceUnit (core, orange header). May also be: :Copybook (slate chips under the header). Show '4 properties'.
- :UserInterface (core, orange header). Show '1 property'.
- :API (core, orange header). Show '5 properties'.
- :ExternalSystem (core, orange header). Show '7 properties'.
- :CicsEntry (mainframe, slate header). Show '4 properties'.
- :Transaction (mainframe, slate header). Show '1 property'.
- :ImsEntry (mainframe, slate header). Show '0 properties'.
- :Job (core, orange header). May also be: :JCLJob (slate chips under the header). Show '11 properties'.
- :JobStep (core, orange header). May also be: :JCLStep, :EffectiveJCLStep (slate chips under the header). Show '5 properties'.
- :Scheduler (core, orange header). Show '1 property'.
- :JCLProcedure (mainframe, slate header). Show '1 property'.
- :JCLDD (mainframe, slate header). Show '5 properties'.
- :DataStore (core, orange header). May also be: :Db2Database, :IMSDatabase (slate chips under the header). Show '6 properties'.
- :DataContainer (core, orange header). May also be: :VSAMDataset, :SequentialDataset, :Db2Table, :IMSSegment (slate chips under the header). Show '5 properties'.
- :DataEntity (core, orange header). Show '1 property'.
- :MessageStore (core, orange header). May also be: :MQQueueManager (slate chips under the header). Show '2 properties'.
- :MessageContainer (core, orange header). May also be: :MQQueue, :MQTopic (slate chips under the header). Show '2 properties'.
- :NotificationStore (core, orange header). Show '2 properties'.
- :Notification (core, orange header). Show '1 property'.
Relationships (arrows; a card on the arrow when it has properties):
- Application -[:CONSUMES]-> DataEntity, grey.
- Application -[:CONTAINS]-> Module, grey.
- Application -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- Module -[:HAS]-> Program, grey.
- Module -[:PROVIDES]-> API, grey.
- Program -[:CALLS]-> Program, grey. Self relationship: draw the card beside the node with '↻'.
- Program -[:DEFINES]-> Function, grey.
- Program -[:TRANSFERS_CONTROL_TO]-> Program, grey. Self relationship: draw the card beside the node with '↻'.
- Function -[:CALLS]-> Function, grey.
- Function -[:CALLS]-> Program, grey.
- DataStore -[:CONTAINS]-> DataContainer, grey.
- DataContainer -[:STORES]-> DataEntity, grey.
- MessageStore -[:CONTAINS]-> MessageContainer, grey.
- NotificationStore -[:HAS]-> Notification, grey.
- API -[:HANDLED_BY]-> Function, grey.
- Job -[:DEPENDS_ON]-> Job, grey. Self relationship: draw the card beside the node with '↻'.
- Job -[:EXECUTES]-> Program, grey.
- Job -[:HAS_STEP]-> JobStep, grey.
- Job -[:RECEIVES]-> Notification, grey.
- Job -[:SUBMITS]-> Job, grey.
- Job -[:USES_LIBRARY]-> DataContainer, grey.
- JobStep -[:EXECUTES]-> Program, grey.
- JobStep -[:HAS_STEP]-> JobStep, grey. Self relationship: draw the card beside the node with '↻'.
- JobStep -[:USES_LIBRARY]-> DataContainer, grey.
- Scheduler -[:SCHEDULES]-> Job, grey.
- ExternalSystem -[:CONSUMES]-> DataEntity, grey.
- ExternalSystem -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- ExternalSystem -[:PROVIDES]-> API, grey.
- UserInterface -[:INVOKES]-> Function, grey.
- SourceUnit -[:INCLUDES]-> SourceUnit, grey.
- Module -[:CONTAINS]-> Module [from :SubApplication, to :SubApplication], slate.
- Module -[:HAS]-> Transaction [from :SubApplication], slate.
- Module -[:HAS]-> JCLProcedure [from :SubApplication], slate.
- SourceUnit -[:DEFINES]-> JCLProcedure, slate.
- Function -[:CONTAINS]-> Function [from :COBOLSection, to :COBOLParagraph], slate.
- Function -[:PERFORMS]-> Function [from :COBOLParagraph, to :COBOLParagraph], slate.
- Function -[:PERFORMS]-> Function [from :COBOLParagraph, to :COBOLSection], slate.
- Function -[:PERFORMS]-> Function [from :COBOLSection, to :COBOLParagraph], slate.
- Function -[:PERFORMS]-> Function [from :COBOLSection, to :COBOLSection], slate.
- Job -[:INVOKES]-> JCLProcedure [from :JCLJob], slate.
- JCLProcedure -[:HAS_STEP]-> JobStep [to :JCLStep], slate.
- JobStep -[:INVOKES]-> JCLProcedure [from :JCLStep], slate.
- JobStep -[:INVOKES]-> JCLProcedure [from :EffectiveJCLStep], slate.
- JobStep -[:DERIVED_FROM]-> JobStep [from :EffectiveJCLStep, to :JCLStep], slate.
- Job -[:DECLARES_DD]-> JCLDD [from :JCLJob], slate.
- JobStep -[:DECLARES_DD]-> JCLDD [from :JCLStep], slate.
- JCLProcedure -[:DECLARES_DD]-> JCLDD, slate.
- JCLDD -[:REFERENCES]-> DataContainer, slate.
- CicsEntry -[:STARTS]-> Transaction, slate.
- Transaction -[:INITIATES]-> Program, slate.
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:READS] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: not shown on this page.
- [:WRITES] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: not shown on this page.
- [:SENDS_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: not shown on this page.
- [:RECEIVES_FROM] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: not shown on this page.
- [:SUBSCRIBES_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: not shown on this page.
- [:RECEIVES] from Program, Function, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:SENDS] from Program, Function, Job, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> API, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> DataStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> MessageStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> NotificationStore, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> DataEntity, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Function, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Job, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Program, orange card. Properties: not shown on this page.
- [:USES_LIBRARY] from JCLJob, JCLStep, EffectiveJCLStep -> DataContainer, slate card (mainframe adds these properties to the core relationship). Properties: not shown on this page.
- [:READS] from JCLStep, EffectiveJCLStep -> DataContainer, slate card (mainframe adds these properties to the core relationship). Properties: not shown on this page.
- [:WRITES] from JCLStep, EffectiveJCLStep -> DataContainer, slate card (mainframe adds these properties to the core relationship). Properties: not shown on this page.
```

## 11 · Core plus mainframe: Batch

Picture: `11-mainframe-batch.png`

```text
Draw this area with the mainframe layered onto the core, in full, in the notation. Core nodes: orange headers, with a 'may also be' row of slate pills. Mainframe-only nodes: slate headers. Properties that come from the mainframe file get a slate dot and a tag naming their label. Mainframe relationships: slate arrows and cards.
Content:
Nodes:
- :Job (core, orange header). May also be: :JCLJob (slate chips under the header). Properties: code (string); cronSchedule (string); description (string); jobType (string); name (string); scheduleSummary (string); sourceId (string); triggerType (string); conditionExpressions (list[string]); memberName (string, from :JCLJob); declaredJobName (string, from :JCLJob).
- :JobStep (core, orange header). May also be: :JCLStep, :EffectiveJCLStep (slate chips under the header). Properties: condition (string); name (string); sequence (integer); sourceLine (integer, from :JCLStep); targetExpression (string, from :JCLStep).
- :Scheduler (core, orange header). Properties: name (string).
- :JCLProcedure (mainframe, slate header). Properties: name (string, from mainframe).
- :JCLDD (mainframe, slate header). Properties: name (string, from mainframe); kind (string, from mainframe); datasetExpression (string, from mainframe); position (integer, from mainframe); sourceLine (integer, from mainframe).
Relationships (arrows; a card on the arrow when it has properties):
- Job -[:DEPENDS_ON]-> Job, grey. Card properties: condition (string); requiredOutcome (string); timeWindow (string). Self relationship: draw the card beside the node with '↻'.
- Job -[:EXECUTES]-> Program, grey.
- Job -[:HAS_STEP]-> JobStep, grey. Card properties: conditionExpressions (list[string]).
- Job -[:RECEIVES]-> Notification, grey. Card properties: payloadType (string).
- Job -[:SUBMITS]-> Job, grey.
- Job -[:USES_LIBRARY]-> DataContainer, grey.
- JobStep -[:EXECUTES]-> Program, grey.
- JobStep -[:HAS_STEP]-> JobStep, grey. Card properties: conditionExpressions (list[string]). Self relationship: draw the card beside the node with '↻'.
- JobStep -[:USES_LIBRARY]-> DataContainer, grey.
- Scheduler -[:SCHEDULES]-> Job, grey. Card properties: schedule (string).
- Module -[:HAS]-> JCLProcedure [from :SubApplication], slate.
- SourceUnit -[:DEFINES]-> JCLProcedure, slate.
- Job -[:INVOKES]-> JCLProcedure [from :JCLJob], slate.
- JCLProcedure -[:HAS_STEP]-> JobStep [to :JCLStep], slate. Card properties: conditionExpressions (list[string]).
- JobStep -[:INVOKES]-> JCLProcedure [from :JCLStep], slate.
- JobStep -[:INVOKES]-> JCLProcedure [from :EffectiveJCLStep], slate.
- JobStep -[:DERIVED_FROM]-> JobStep [from :EffectiveJCLStep, to :JCLStep], slate.
- Job -[:DECLARES_DD]-> JCLDD [from :JCLJob], slate.
- JobStep -[:DECLARES_DD]-> JCLDD [from :JCLStep], slate.
- JCLProcedure -[:DECLARES_DD]-> JCLDD, slate.
- JCLDD -[:REFERENCES]-> DataContainer, slate.
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:DEFINES] from SourceUnit -> Job, orange card. Properties: not shown on this page.
Ghost nodes (dashed grey boxes, label only, drawn in full on another page): :DataContainer, :Module, :Notification, :Program, :SourceUnit.
```

## 12 · Core plus mainframe: Applications and code

Picture: `12-mainframe-applications-and-code.png`

```text
Draw this area with the mainframe layered onto the core, in full, in the notation. Core nodes: orange headers, with a 'may also be' row of slate pills. Mainframe-only nodes: slate headers. Properties that come from the mainframe file get a slate dot and a tag naming their label. Mainframe relationships: slate arrows and cards.
Content:
Nodes:
- :Application (core, orange header). May also be: :AliasApplication (slate chips under the header). Properties: architecturePattern (string); codeType (string); description (string); linesOfCode (integer); logicalName (string); physicalName (string); shortName (string); size (string); workloadType (string); aliasNames (list[string], from :AliasApplication).
- :Module (core, orange header). May also be: :SubApplication, :AliasApplication (slate chips under the header). Properties: codeType (string); framework (string); layer (string); linesOfCode (integer); moduleType (string); name (string); purpose (string); workloadType (string); aliasNames (list[string], from :AliasApplication).
- :Program (core, orange header). May also be: :COBOLProgram, :AssemblerProgram, :REXXProgram, :CProgram, :RPGProgram, :NaturalProgram, :Utility (slate chips under the header). Properties: name (string); executionContexts (list[string], from mainframe).
- :Function (core, orange header). May also be: :COBOLParagraph, :COBOLSection (slate chips under the header). Properties: complexity (float); linesOfCode (integer); name (string); sourceOrder (integer, from :COBOLParagraph); sourceOrder (integer, from :COBOLSection).
- :SourceUnit (core, orange header). May also be: :Copybook (slate chips under the header). Properties: fileDirectory (string); fileExtension (string); fileName (string); filePath (string).
- :UserInterface (core, orange header). Properties: name (string).
- :API (core, orange header). Properties: logicalType (string); name (string); physicalType (string); url (string); verb (string).
- :ExternalSystem (core, orange header). Properties: architecturePattern (string); codeType (string); description (string); logicalName (string); physicalName (string); shortName (string); workloadType (string).
- :CicsEntry (mainframe, slate header). Properties: entryId (string, from mainframe); name (string, from mainframe); transactionId (string, from mainframe); definitionGroup (string, from mainframe).
- :Transaction (mainframe, slate header). Properties: name (string, from mainframe).
- :ImsEntry (mainframe, slate header). Properties: no properties.
Relationships (arrows; a card on the arrow when it has properties):
- Application -[:CONSUMES]-> DataEntity, grey.
- Application -[:CONTAINS]-> Module, grey.
- Application -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- Module -[:HAS]-> Program, grey.
- Module -[:PROVIDES]-> API, grey.
- Program -[:CALLS]-> Program, grey. Card properties: mechanism (string). Self relationship: draw the card beside the node with '↻'.
- Program -[:DEFINES]-> Function, grey.
- Program -[:TRANSFERS_CONTROL_TO]-> Program, grey. Card properties: mechanism (string). Self relationship: draw the card beside the node with '↻'.
- Function -[:CALLS]-> Function, grey.
- Function -[:CALLS]-> Program, grey.
- API -[:HANDLED_BY]-> Function, grey.
- Job -[:EXECUTES]-> Program, grey.
- JobStep -[:EXECUTES]-> Program, grey.
- ExternalSystem -[:CONSUMES]-> DataEntity, grey.
- ExternalSystem -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- ExternalSystem -[:PROVIDES]-> API, grey.
- UserInterface -[:INVOKES]-> Function, grey. Card properties: action (string); condition (string).
- SourceUnit -[:INCLUDES]-> SourceUnit, grey.
- Module -[:CONTAINS]-> Module [from :SubApplication, to :SubApplication], slate.
- Module -[:HAS]-> Transaction [from :SubApplication], slate.
- Module -[:HAS]-> JCLProcedure [from :SubApplication], slate.
- SourceUnit -[:DEFINES]-> JCLProcedure, slate.
- Function -[:CONTAINS]-> Function [from :COBOLSection, to :COBOLParagraph], slate.
- Function -[:PERFORMS]-> Function [from :COBOLParagraph, to :COBOLParagraph], slate.
- Function -[:PERFORMS]-> Function [from :COBOLParagraph, to :COBOLSection], slate.
- Function -[:PERFORMS]-> Function [from :COBOLSection, to :COBOLParagraph], slate.
- Function -[:PERFORMS]-> Function [from :COBOLSection, to :COBOLSection], slate.
- CicsEntry -[:STARTS]-> Transaction, slate.
- Transaction -[:INITIATES]-> Program, slate.
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:CONSUMES] from Program, Function, ExternalSystem -> API, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Function, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> Program, orange card. Properties: not shown on this page.
Ghost nodes (dashed grey boxes, label only, drawn in full on another page): :DataEntity, :JCLProcedure, :Job, :JobStep.
```

## 13 · Core plus mainframe: Data, Messaging, Notifications

Picture: `13-mainframe-data-messaging-notifications.png`

```text
Draw this area with the mainframe layered onto the core, in full, in the notation. Core nodes: orange headers, with a 'may also be' row of slate pills. Mainframe-only nodes: slate headers. Properties that come from the mainframe file get a slate dot and a tag naming their label. Mainframe relationships: slate arrows and cards.
Content:
Nodes:
- :DataStore (core, orange header). May also be: :Db2Database, :IMSDatabase (slate chips under the header). Properties: description (string); logicalName (string); logicalType (string); physicalName (string); physicalType (string); shortName (string).
- :DataContainer (core, orange header). May also be: :VSAMDataset, :SequentialDataset, :Db2Table, :IMSSegment (slate chips under the header). Properties: dataCategory (string); description (string); kind (string); name (string); principalDataEntity (string).
- :DataEntity (core, orange header). Properties: name (string).
- :MessageStore (core, orange header). May also be: :MQQueueManager (slate chips under the header). Properties: name (string); physicalType (string).
- :MessageContainer (core, orange header). May also be: :MQQueue, :MQTopic (slate chips under the header). Properties: logicalType (string); name (string).
- :NotificationStore (core, orange header). Properties: logicalType (string); name (string).
- :Notification (core, orange header). Properties: name (string).
Relationships (arrows; a card on the arrow when it has properties):
- Application -[:CONSUMES]-> DataEntity, grey.
- Application -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- DataStore -[:CONTAINS]-> DataContainer, grey.
- DataContainer -[:STORES]-> DataEntity, grey.
- MessageStore -[:CONTAINS]-> MessageContainer, grey.
- NotificationStore -[:HAS]-> Notification, grey.
- Job -[:RECEIVES]-> Notification, grey. Card properties: payloadType (string).
- Job -[:USES_LIBRARY]-> DataContainer, grey.
- JobStep -[:USES_LIBRARY]-> DataContainer, grey.
- ExternalSystem -[:CONSUMES]-> DataEntity, grey.
- ExternalSystem -[:IS_SYSTEM_OF_RECORD_TO]-> DataEntity, grey.
- JCLDD -[:REFERENCES]-> DataContainer, slate.
Family cards (one card per target, dashed arrow to the target, sources listed as text):
- [:READS] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: accessMethod (string).
- [:WRITES] from Program, Function, Job, JobStep, ExternalSystem -> DataContainer, orange card. Properties: accessMethod (string); operationTypes (list[string]).
- [:SENDS_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: payloadType (string); messageName (string); deliveryStyle (string).
- [:RECEIVES_FROM] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: payloadType (string); messageName (string).
- [:SUBSCRIBES_TO] from Program, Function, Job, ExternalSystem -> MessageContainer, orange card. Properties: filter (string).
- [:RECEIVES] from Program, Function, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:SENDS] from Program, Function, Job, ExternalSystem -> Notification, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> DataStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> MessageStore, orange card. Properties: not shown on this page.
- [:CONSUMES] from Program, Function, ExternalSystem -> NotificationStore, orange card. Properties: not shown on this page.
- [:DEFINES] from SourceUnit -> DataEntity, orange card. Properties: not shown on this page.
- [:USES_LIBRARY] from JCLJob, JCLStep, EffectiveJCLStep -> DataContainer, slate card (mainframe adds these properties to the core relationship). Properties: ddName (string); concatenationPosition (integer); datasetExpression (string).
- [:READS] from JCLStep, EffectiveJCLStep -> DataContainer, slate card (mainframe adds these properties to the core relationship). Properties: ddName (string); concatenationPosition (integer); datasetExpression (string); controlInputSource (string); controlInputSha256 (string); controlInputExpression (string); controlMappingJobSha256 (string); controlMappingProcedureSha256 (string).
- [:WRITES] from JCLStep, EffectiveJCLStep -> DataContainer, slate card (mainframe adds these properties to the core relationship). Properties: ddName (string); concatenationPosition (integer); datasetExpression (string); controlInputSource (string); controlInputSha256 (string); controlInputExpression (string); controlMappingJobSha256 (string); controlMappingProcedureSha256 (string).
Ghost nodes (dashed grey boxes, label only, drawn in full on another page): :Application, :ExternalSystem, :JCLDD, :Job, :JobStep.
```
