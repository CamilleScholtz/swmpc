---
name: xctrace-overview
description: Load this skill first whenever xctrace comes up for any reason, and whenever the user wants to do any profiling, performance, or optimization work — for example, finding out why an app is slow, uses too much CPU or memory, or stops responding, or wanting to optimize a piece of code and measure the result. Covers capturing traces, and opening and reading `.trace` and `.atrc` (Apple Trace) files from the command line. Gives a concise orientation and points to the other skills in this plugin.
---

# xctrace overview

`xctrace` is Apple's command-line interface to Instruments.
It is used for two main purposes: capturing traces, and opening and reading `.trace` and `.atrc` (Apple Trace) files.

`xctrace`'s command surface can change between tool versions.
Before relying on any specific subcommand or flag, refresh your understanding by running the following, in order:

1. `xctrace help` — lists the currently available top-level commands.
2. `xctrace help <command>` — shows the options for a specific command.
3. `man xctrace` — the most thorough reference, including usage examples. You can skip the `man` page if the previous commands already provide sufficient understanding.

## Other skills in this plugin

- **xctrace-hangs-triage** — guidance for using the `xctrace triage --style hangs` command.

## Using Tools

### Exploring file content

Summaries provided by `triage` often take advantage of a subset of information available in a trace.
`xctrace` provides a set of commands designed to efficiently explore and read all available information.

#### File organization

Note that `xctrace` is just a CLI for Instruments.
Instruments is meant to provide users with a rich GUI experience; `xctrace` is a CLI on top of that experience.
The GUI is organized into the following hierarchical structure:

 - *File*: either a `.trace` file or an `.atrc` file containing all the tracing data and symbols
 - *Run*: a *File* may contain one or more distinct profiles called *Runs*, which can be identified either by number or name.
 - *Track*: information in each run is divided into logical units called *Tracks*. There are two kinds of tracks: *Instrument Tracks* and *Dynamic Tracks*.
   i. *Instrument Tracks*: have constant titles and are defined by the Instruments used in the *Run*. There is always one *Instrument Track* per Instrument.
   ii. *Dynamic Tracks*: the number of tracks and their titles are based on the recorded data according to a prototype. For example, there is a prototype for all "Process" tracks and all instances of the "Process" track share the same features. However, there is no actual track with the title "Process".
 - *Details*: Each *Track* has one or more *Details*. A Detail presents data related to the track arranged in a specific view. The most common views are:
   i. *List*: Data are presented in a table.
   ii. *Summary*: Data are presented in a hierarchical structure, with mathematical operations applied to the underlying data, such as SUM, AVERAGE or STANDARD DEVIATION.
   iii. *Call Tree*: A call tree is a hierarchical structure of function calls. It is explained in more detail in *Reading Call Trees*.
   iv. *Object Graph*: Data is provided as nodes connected by labeled edges. It is explained in more detail in *Reading Object Graphs*.
 - *Configuration:* Each *Detail* might contain different data and offer different data transformations. For example, a *List* may have different columns, a *Summary* may compute different metrics, and a *Call Tree* may count different events and values. Configurations for each kind of detail usually share some similarities which are described below.

#### Navigating the file

Let us assume that the user has provided a file and a run.
`xctrace` provides a set of commands used to navigate the file, exploring *Tracks* and *Details*.
Those commands are designed to be used in the following file exploration flow:

**1. Use the Table of Contents**

The Table of Contents command is invoked via `xctrace toc`.
This command reveals what *Instrument Tracks*, *Dynamic Track* prototypes and details are available.
The Table of Contents result has two sections: the first section lists the *Instrument Tracks* while the second section lists the *Dynamic Track* prototypes.
Let us suppose that the result of a Table of Contents call is the following (the example is heavily truncated):

```
os_signpost
├── [summary] Summary: Intervals (schema: OSSignpostIntervals)
└── [list] List: Intervals (schema: OSSignpostIntervals)
Time Profiler
└── [calltree] Profile (schema: time-profile)
SwiftUI
└── [summary] Summary: All Updates (schema: swiftui-updates)
    ├── focus: [summary] Downstream Updates (schema: swiftui-updates)
    ├── focus: [list] Updates (schema: swiftui-updates)
    └── focus: [calltree] View Hierarchy (schema: swiftui-updates)

Details for dynamic tracks
os_signpost / OS Logging Subsystem
├── [summary] Summary: Intervals (schema: OSSignpostIntervals)
└── [list] List: Intervals (schema: OSSignpostIntervals)

Process
└── [calltree] Profile (schema: time-profile)

Process / Thread
└── [calltree] Profile (schema: time-profile)
```

The `os_signpost` and `Time Profiler` tracks in the first section are *Instrument Tracks* and contain the details `Summary: Intervals`, `List: Intervals` and `Profile`.
All of these details can already be queried by the `xctrace show` command, because the names of the tracks and details are constant.
On the other hand, `os_signpost / OS Logging Subsystem`, `Process` and `Process / Thread` are *Dynamic Track* prototypes.
The tool `xctrace show` can only query concrete tracks, so we first need to learn the actual titles of the tracks represented by these prototypes.

**2. Exploring Dynamic Tracks**

What actual *Dynamic Tracks* are included in a Run can be revealed using the command `xctrace list tracks`.
To expand a *Dynamic Track* prototype, copy its entire title from the "Details for dynamic tracks" section of the table of contents and pass it to the `--type` option.

Prototypes may appear both at the top level, such as "Process", and nested inside an *Instrument Track*, such as "os_signpost / OS Logging Subsystem".
Either way, the approach is the same: `xctrace list tracks --type "Process"` reveals a list of process names, and `xctrace list tracks --type "os_signpost/OS Logging Subsystem"` reveals the subsystems recorded under os_signpost.

The result always lists all concrete tracks matching the prototype, so it can be quite long.
It is recommended to use `grep` in order to filter the results.
For example, if a user is only interested in the threads of the process Calculator with PID 12345, the command printing all threads of Calculator may look like this: `xctrace list tracks --type "Process/Thread" | grep 'Calculator (12345)/'`.

**3. Using the Show command**

Following the previous examples, let us print a summary of os_signposts from the AppKit framework.

We have already printed the Table of Contents in step 1; now let us print the available dynamic tracks for os_signpost as per step 2:

```
xctrace list tracks --type "os_signpost/OS Logging Subsystem"
os_signpost/com.apple.AppKit
os_signpost/com.apple.coreanimation
os_signpost/com.apple.FileURL
```

It appears that signposts are present for the AppKit framework.
Now we have everything we need to execute the `show` command:

```
xctrace show --track "os_signpost/com.apple.AppKit" --summary "Summary: Intervals"
ID        Category / Name / Start Message / End Message                    Count   Duration  Min Duration  Avg Duration  Std Dev Duration  Max Duration
122176:0  * All *                                                             76  209.38 ms      22.25 µs       2.76 ms          15.18 ms     105.34 ms
122820:1  ├─ Application                                                       1    4.21 ms       4.21 ms       4.21 ms               n/a       4.21 ms
122820:2  │  └─ Deactivation                                                   1    4.21 ms       4.21 ms       4.21 ms               n/a       4.21 ms
122820:3  │     └─ BundleID=com.apple.example, LIWDT=0.                        1    4.21 ms       4.21 ms       4.21 ms               n/a       4.21 ms
122820:4  │        └─  enableTelemetry=YES                                     1    4.21 ms       4.21 ms       4.21 ms               n/a       4.21 ms
122176:1  ├─ UpdateCycle                                                      74   99.83 ms      22.25 µs       1.35 ms           9.51 ms      81.85 ms
122176:2  │  ├─ EventDispatch                                                 37   88.70 ms      22.25 µs       2.40 ms          13.44 ms      81.85 ms
56948:2   │  └─ UpdateSequence                                                37   11.13 ms      47.29 µs     300.78 µs         852.18 µs       3.89 ms
2116:1    └─ UpdateCycle.Stalls                                                1  105.34 ms     105.34 ms     105.34 ms               n/a     105.34 ms
2116:2       └─ UpdateSequence                                                 1  105.34 ms     105.34 ms     105.34 ms               n/a     105.34 ms
```

With `--format markdown`, the same summary is printed as a table:

```
|depth|ID|Category / Name / Start Message / End Message|Count|Duration|Min Duration|Avg Duration|Std Dev Duration|Max Duration|
|---|---|---|---|---|---|---|---|---|
|0|122176:0|* All *|76|209.38 ms|22.25 µs|2.76 ms|15.18 ms|105.34 ms|
|1|122820:1|Application|1|4.21 ms|4.21 ms|4.21 ms|n/a|4.21 ms|
|2|122820:2|Deactivation|1|4.21 ms|4.21 ms|4.21 ms|n/a|4.21 ms|
|3|122820:3|BundleID=com.apple.example, LIWDT=0.|1|4.21 ms|4.21 ms|4.21 ms|n/a|4.21 ms|
|4|122820:4| enableTelemetry=YES|1|4.21 ms|4.21 ms|4.21 ms|n/a|4.21 ms|
|1|122176:1|UpdateCycle|74|99.83 ms|22.25 µs|1.35 ms|9.51 ms|81.85 ms|
|2|122176:2|EventDispatch|37|88.70 ms|22.25 µs|2.40 ms|13.44 ms|81.85 ms|
|2|56948:2|UpdateSequence|37|11.13 ms|47.29 µs|300.78 µs|852.18 µs|3.89 ms|
|1|2116:1|UpdateCycle.Stalls|1|105.34 ms|105.34 ms|105.34 ms|n/a|105.34 ms|
|2|2116:2|UpdateSequence|1|105.34 ms|105.34 ms|105.34 ms|n/a|105.34 ms|
```

 - "depth" gives the row's level in the hierarchy: 0 for `* All *`, 1 for the first level named in the title header (`Category`), 2 for the second (`Name`), and so on. It is printed even with `--hide-ids`.
 - Rows are in pre-order: a row's parent is the nearest row above it with a smaller depth. To get a row's full path, walk up through its parents, e.g. `UpdateCycle.Stalls › UpdateSequence` for the last row.

**4. Focus Destinations**

Some Details have *Focus Destinations*: these focused Details show the data associated with a row.
Focus Destinations are listed with the `focus:` prefix below the connected Detail in the table of contents, and in a footer at the end of the `xctrace show` output.
For example:

```
This detail has 1 focus destination; follow it with --focus <ID> --<kind> <label>:
  [list] List: Intervals (schema: OSSignpostIntervals)
```

To follow a Focus Destination, pass the row's ID to the `--focus` option.
As with other *Details*, you also need to specify the label of that Focus Destination combined with the appropriate `--calltree`, `--summary`, `--list` or `--object-graph` option.
Because IDs are only stable if applied to exactly the same details with exactly the same configuration, it is important to keep options modifying content (such as `--function`) unchanged between executions when exploring focused details.
Using the `--focus` option changes the context for those options.
This means that all content-modifying options before `--focus` affect the original detail, and all such options after `--focus` affect the focused detail.

Focusing is useful when you need the individual rows that were merged into a summary row or call tree node.
For example, to list every interval merged into `UpdateCycle` in the summary above (it has a single destination, so `--list "List: Intervals"` could also be omitted):

```
xctrace show --track "os_signpost/com.apple.AppKit" --summary "Summary: Intervals" --focus "122176:1" --list "List: Intervals"
```

### Exploring Details

This Skill describes general patterns for exploring Details, demonstrated on the most frequently used features that most Details share.
For detailed exploration or when drilling down to a specific detail, it is always useful to start by printing the Overview of the Detail.
This can be done by adding the `--overview` option:

```
xctrace show --track "os_signpost/com.apple.AppKit" --summary "Summary: Intervals" --overview
```

The `--overview` option prints the following information:

 - *Available Columns*: Details have the form of tables. Columns indicate what kind of information is present in this detail. When printing a Call Tree, some Columns may be hidden by default.
 - *Available Weights*: Call Trees only; lists the metrics collected by the Call Tree. Most useful when applying thresholds.
 - *Available functions*: Functions are described in more detail below. All Details allow for some modification of the content through functions they expose.
 - *Filterable table columns*: There is a special function available in all Details with the mnemonic `string-matching`. This section lists all eligible columns which allow for string matching. These are the columns of the table the Detail is built from, not the columns the Detail displays; a Call Tree, for example, cannot be filtered on "Library Name". This includes columns containing numbers, but using string matching to filter numbers is discouraged.
 - *Focus destinations*: List of destinations available in this Detail.

Loading any given overview is not expensive, but most overviews are substantially similar.
Filling the context with repeated re-evaluations of the same thing might be counterproductive, so here are some useful tips to follow:

 - Summaries by default print all available columns, and Lists and Summaries provide the same set of functions: `string-matching`, `match-all`, `match-any`, `minimum-value` and `maximum-value`
 - The Focus Destinations in the Overview are the same as in the Table of Contents
 - Most Call Trees offer the same set of functions. Functions may differ if two Call Trees visualize different concepts, such as Profiling data vs. SwiftUI View data. Even in this scenario, most functions are offered by both.
 - Call Trees originating within the same Instrument usually have the same Columns and Weights. For example, the detail Profile of the track Time Profiler has the same configuration as the Profile detail of any dynamic track.
 - When invoking a function fails, the error message usually suggests available Columns or Weights. Guessing may be faster and more compact if an analogous Overview was printed previously.

#### Functions

Instruments calls transformations of a Detail's content Functions, and `xctrace show` applies them through the repeatable `--function <expression>` option.
The `<expression>` has the form `<mnemonic>:<argument>`, or just `<mnemonic>` for functions that take no argument.
To invoke a function, you need to know its mnemonic and the argument it requires, if any.
Both are listed in the *Available functions* section of the Overview.

Each function (e.g. "Invert Call Tree") consists of one or more mnemonics (e.g. "no-invert-calltree") and follows a rule that determines how its mnemonics can be combined (e.g. "mutually exclusive").
The rules are:

 - "mutually exclusive" - only one of the mnemonics can be applied to a given detail, and only once (allowed: `--function invert-calltree`) (not allowed: `--function invert-calltree --function invert-calltree`, `--function invert-calltree --function no-invert-calltree`)
 - "compoundable, each at most once" - different mnemonics can be combined, but each can be applied to a given detail at most once (allowed: `--function callees-of:<argument> --function callers-of:<argument>`) (not allowed: `--function callees-of:<argument> --function callees-of:<argument>`)
 - "compoundable" - all mnemonics can be applied to a given detail repeatedly (allowed: `--function charge:<argument> --function charge:<argument>`, `--function flatten-library:<argument> --function flatten-library:<argument>`)

#### Arranging Columns

Columns can be arranged by using the option `--arrange-columns`.
Note that not all columns are visible by default.
The option `--arrange-columns` takes a string argument `<arrangement expression>`.

The `<arrangement expression>` is a list of column names separated by the character `|`.
A special token `...` is used to indicate where the default columns are supposed to be displayed.
Every token can be used at most once in any expression.

The most common case for rearranging columns is revealing columns of a Call Tree which are hidden by default, as described in *Call Tree Columns*.
For Summaries or Lists, it can also be used to hide unimportant columns, or to rearrange columns to enable more powerful grep expressions.

#### Sorting Columns

It is possible to sort rows according to a specific column, for example: `--sort "# Samples"`.

### JSON output

`xctrace show --format json` prints a detail as a single JSON document.
Prefer it whenever the output is going to be processed by a script rather than read directly.
JSON is not available for `--overview`, `--resolve`, `--hide-heaviest-stack`, `--source`, or for `xctrace toc`.

#### JSON schema by detail kind

| Detail | Top-level keys |
|---|---|
| List | `columns`, `rows`, `focusDestinations`, `backtraces` (with `--include-backtraces`) |
| Summary, Call Tree | `columns`, `nodes`, `focusDestinations` |
| Object Graph | see *Reading Object Graphs* |

 - Each row and node has an `id` (what `--focus` takes) and its cells in `columns`, keyed by column title.
 - `nodes` are in pre-order; each has a `name` and, unless it is a root, a `parentIndex` pointing at its parent in `nodes`.

#### The `columns` key

`columns` describes each column, keyed by title: its `type`, and the base `unit` every `value` in it is stored in (`ns`, `Bytes`, `percent`, `cycles`, or `events`; left out when values have no unit).
Columns hidden by default are left out; add them with `--arrange-columns`.

#### Cells and units

Every cell is an object with up to three keys:

```json
"Duration":  { "formatted": "447.48 ms", "value": 447480458 },
"Thread":    { "formatted": "Main Thread (0xccf38)" },
"Backtrace": { "formatted": "RawKeyPathComponent.bodySize.getter ← (23 other frames)", "backtrace": "bt1" }
```

 - `formatted` is the text Instruments displays.
   It is always present.
 - `value` is the raw number, in the column's base unit (`unit` in `columns`).
   It is missing for text, and for cells with no number, such as a summary's "Std Dev Duration" of a single event (`n/a`); do not treat a missing `value` as 0.
 - `backtrace` names the entry in the top-level `backtraces` array that holds the cell's frames.

Compute with `value` and its column's base unit; never parse `formatted`, whose unit varies by cell (`ms`, `s`, …).
Two conventions are worth remembering:

 - Timestamps count nanoseconds from the start of the run, as `--time-start` does, so a value of `2069248083` can be passed back as `--time-start 2069248083ns`.
 - Percentages run from 0 to 100, not from 0 to 1.

When a value goes back to `xctrace`, e.g. as a threshold, it can be given in any unit `--overview` lists for that column.

#### Backtraces

With `--include-backtraces`, a list's distinct backtraces are printed once, in the top-level `backtraces` array, and referred to from cells by `id`:

```json
{ "id": "bt1", "rowCount": 1, "truncated": false,
  "frames": [ { "symbol": "RawKeyPathComponent.bodySize.getter", "library": "libswiftCore.dylib", "address": "0x1a0716579", "inlined": false }, ... ] }
```

 - `rowCount` is how many rows share the backtrace.
 - `truncated` means the recorded backtrace was cut short: the frames at the top of the stack, nearest the thread's entry point (such as `main` or `start`), are missing.
 - Each frame has a `symbol`, `library`, and `address`; `source` is present when the frame's source location is known, and `inlined` marks frames that were inlined into their caller.

### Reading Call Trees

A call tree is a prefix tree of backtraces collected during a program's execution, where individual nodes are stack frames.
This tree is used to analyze the cost of individual parts of the program.
A call tree can be built upon two different models:

 - *stochastic call trees*: Usually produced by sampling instruments, such as CPU Profiler or Time Profiler. Backtraces are sampled at regular intervals and are given a weight corresponding to the interval since the last sample was taken. Such a call tree does not give a *complete* picture.
 - *deterministic call trees*: Most commonly encountered when looking at System Call Calltree, Allocations Calltree or Filesystem Calltree. All events monitored by such an instrument (system calls, allocations) are recorded and all events have backtraces. This means that such a call tree offers a complete understanding of a measured metric.

#### Call Tree Columns

Most Call Trees contain the following columns:

 - "Symbol Names": the stack frames of backtraces
 - "# Samples": a 'metric' describing how many backtraces are passing through this node
 - "Library Name": name of the library the symbol belongs to

There may also be any number of different 'metrics'.
Each 'metric' column comes with a matching 'Self metric' column.
The 'Self metric' column contains a value which was measured directly within that function.
A node's 'metric' value is the sum of its own 'Self metric' and the 'Self metric' values of all its descendants.

As a general rule, "Symbol Names" is always displayed by default, while "Library Name" and "# Samples" are always hidden by default.
Examples:

 - `--arrange-columns "Library Name|..."` will display the column "Library Name" followed by all other columns.
 - `--arrange-columns "# Samples|...|Library Name|Symbol Names"` will display "# Samples" as the first column, followed by default columns and then "Library Name" and "Symbol Names". While "Symbol Names" is one of the default columns, it will only be displayed once with precedence given to the explicit place used in the expression.

There are also special CLI-only columns which always appear as a prefix in the CLI outputs.
Those columns are:

 - "is heaviest" (only in `markdown` formatting) indicating that the node belongs to the heaviest stack trace. The "is heaviest" column is always the first column and nodes belonging to the heaviest stack trace have a single "*" in that column. Use `grep '|\*|'` to extract just the frames of the heaviest stack.
 - "tree level" (only in `markdown` formatting) indicating the depth of the stack frame in the tree hierarchy, which the `text` formatting indicates with whitespace.
 - "ID": each node is associated with a Node ID which can be used to identify a specific node in a specific call tree with a specific configuration.

In `text` formatting, the heaviest stack trace is printed instead as a separate section above the call tree, so its frames appear twice in the output.
`--hide-heaviest-stack` omits that section in `text` formatting and the "is heaviest" column in `markdown` formatting.
`--top-functions` prints no heaviest stack trace.

#### Sorting a Call Tree

By default, the tree is sorted according to the first visible column which contains a 'metric'.
The "Symbol Names" column is always used as a tie breaker.

#### Reshaping the Call Tree with Functions

A call tree can be transformed so that its shape answers a specific question or has a more manageable size.
Several call tree functions take a symbol or a library as their argument:

```
$ xctrace show <file> --track <path> --calltree <name> --overview
...
Available functions (--function <expression>):
  ...
  Show Callers/Callees (compoundable, each at most once):
    callees-of - Shows only calls made by the given symbol or library. Argument: "symbol=" followed by a Symbol Descriptor as JSON, or "library=" followed by a library UUID string.
    callers-of - Shows only callers of the given symbol or library. Argument: "symbol=" followed by a Symbol Descriptor as JSON, or "library=" followed by a library UUID string.
  ...
  Charge, Prune, Flatten (compoundable):
    prune - Removes the given symbol and its subtree from the call tree. Argument: a Symbol Descriptor as JSON.
    charge - Charges the given symbol's weight to its caller. Argument: a Symbol Descriptor as JSON.
    flatten-library - Flattens the library with the given UUID into its caller. Argument: a library UUID string.
    charge-library - Charges the library with the given UUID to its caller. Argument: a library UUID string.
    ...
```

The Symbol Descriptors and library UUIDs these functions require are obtained through the *Node Resolution Flow*.

##### Node Resolution Flow

Identifiers such as the *Node ID* identify a node only as long as the call tree's content stays exactly the same.
Options that change the content, such as `--function` or the time range (`--time-start`, `--time-end`, `--duration`), can change its Node IDs, and `--top-functions` uses Node IDs of a different form.
Options that only change the presentation, such as `--format`, `--arrange-columns`, `--include-source-info` and `--hide-heaviest-stack`, keep the Node IDs, and so does `--sort`, except in `--top-functions` mode.
A *Subtree* focus keeps the Node IDs of the call tree it was taken from.
If a node has the same Node ID in two call trees with different content, that is a coincidence.
Distinct nodes within one call tree can also represent the same symbol or belong to the same library.
A stable identifier for a node's symbol or library can be retrieved with the `--resolve <Node ID>` option.

```
$ xctrace show recording.trace --track "Time Profiler" --calltree "Profile" --resolve 122820:3 --resolve 32820:1
Resolved Symbols:
122820:3: {"address":{...},"uuid":"...","isKernel":false}
32820:1: {"address":{...},"uuid":"...","isKernel":false}
```

As shown, the `--resolve` option is repeatable and can be applied to as many nodes as required.
These stable identifiers can then be used as arguments of functions that require them, such as `prune` or `flatten-library`.
A single stable identifier serves both individual symbols and whole libraries.
Passing the entire JSON to `prune` or `charge` targets that one symbol, whereas the `uuid` field inside it identifies the symbol's library — pass that UUID to `flatten-library` or `charge-library` to flatten or charge the entire library at once.
The `callers-of` and `callees-of` functions additionally require a prefix: `symbol=` followed by the JSON, or `library=` followed by the UUID.
If `--resolve`, `--focus` or `--source` rejects a Node ID printed with `minimum-threshold` or `minimum-sample` applied, run the command without those functions; the resulting Symbol Descriptor can still be used in the call tree that has them applied.

```
$ xctrace show recording.trace --track "Time Profiler" --calltree "Profile" --function invert-calltree --function 'prune:{...}'
$ xctrace show recording.trace --track "Time Profiler" --calltree "Profile" --function 'callers-of:symbol={...}'
```

##### Tips and tricks for call tree functions

 - **Uncovering language- or system-runtime overhead**: much of a program's cost hides in low-level functions — reference counting, memory operations, Objective-C message dispatch, etc. — which appear as leaves scattered across many different call paths. Inverting the call tree (`invert-calltree`) turns those leaves into roots and sums each one's cost across every path that reached it, revealing, for example, how much total time is spent retaining and releasing objects or copying memory.
 - **Shrinking an unwieldy tree**: a call tree is frequently enormous, and reducing it is often the difference between output you can read and output you cannot. Collapse the internals of system frameworks with `flatten-system-libraries` or fold recursive cycles into a single frame with `flatten-recursion`.
 - **Reducing noise**: it is not uncommon for a call tree to contain a large number of nodes with insignificant weight. You can hide branches below a specific threshold with `minimum-threshold:<weight>=<value><unit>`. The `<weight>` string must match the name of one of the call tree's weights, but it is safe to assume that the "# Samples" weight exists in most *stochastic call trees*. For example, `--function 'minimum-threshold:# Samples=0.1%'` drops nodes which represent less than 0.1% of samples, whereas `--function 'minimum-threshold:# Samples=10'` drops nodes with fewer than 10 samples.
 - **Searching for hidden overhead**: some functions which contribute significantly to the overall program execution may be scattered across different subtrees and won't be clearly visible just by looking at a regular or inverted (`invert-calltree`) call tree. Such functions are best found in the `--top-functions` mode. Functions with a significant `Self Weight` can be identified quickly, and the `--resolve` option can be used to obtain their symbols. A regular call tree with `callers-of` and `invert-calltree` applied can then reveal which functions invoke them, and `callees-of` can be used to drill down into their cost.

#### Inspecting Frames

The `xctrace` CLI can be used to project call tree data onto the source code or assembly corresponding to a given stack frame.
This can be achieved via the option `--source`.
Source code and disassembly may not always be available.
Using the option `--include-source-info` will reveal the source code location in the "Symbol Names" column.
Frames with a source code location are likely to work when using `--source`.

The `--source` option takes a Node ID; it cannot take a Symbol Descriptor obtained with `--resolve`.
The per-line weights it shows come only from the samples recorded under that node, so the same function shows different weights depending on which call tree node it is opened from.

The `--source-mode` option may be useful, for example when trying to analyze what Swift Runtime calls are made in the analyzed function.

### Reading Object Graphs

An object graph shows how recorded things relate, as nodes connected by edges.
In SwiftUI's Cause & Effect Graph, for example, nodes are view bodies, attributes, and `@Observable` properties, and an edge means one caused another to update or be created.
Graphs can have thousands of nodes, so never print a whole graph; find the nodes you care about and print only their neighborhood.

**1. Finding nodes**

Without `--seed`, `xctrace show --object-graph` prints a node index.
Narrow the index with `--function string-matching:label=<text>`:

```
xctrace show --track SwiftUI --object-graph "Cause & Effect Graph" --function string-matching:label=CalculateExpressionView.body
Cause & Effect Graph: 7996 nodes, 2 listed
  [251084] CalculateExpressionView.body  (35 in, 15 out)
  [305361] CalculateExpressionView.body [skipped]  (2 in, 4 out)
```

**2. Printing a neighborhood**

`--seed` takes comma-separated node IDs, or `all`, and prints those nodes together with every node within `--depth` edges of them, following edges in both directions.
`--depth` defaults to 2; `none` removes the limit.
`--depth 0` prints only the seeds themselves with their own edges; start there, since each extra level can add thousands of edges.

```
xctrace show --track SwiftUI --object-graph "Cause & Effect Graph" --seed 612057 --depth 0
Cause & Effect Graph: 1 node, 14 edges (* marks a seed)

* [612057] @Observable CalculateExpression.(Bool)
    Backtrace: [bt1] closure #2 in ObservationCenter.invalidate<A>(_:with:onChangeIn:) ← (20 other frames)
    -> [43397] ResolvedButtonStyleBody.body  "Update: 800"
    -> [251084] CalculateExpressionView.body  "Update: 46"
    ...

Some edges lead past --depth 0; raise it to follow them.
```

 - Each node is printed with its annotations, the nodes with edges to it (`<-`), and its own outgoing edges (`->`).
 - An edge's label is its type. Edges between the same two nodes are merged, so a label counts them and can list several types.
 - Edge annotations are printed under their edge; backtraces are footnoted as `[btN]` and printed at the end.
 - `--function string-matching:...` narrows the seeds (with `--seed all`, it picks them), but never their neighbors.

**3. Following a focus into a graph**

When a graph is reached through `--focus`, the focused row picks the seeds, so `--seed` is not needed (and cannot be used):

```
xctrace show --track SwiftUI --summary "Summary: All Updates" --focus 12888099368:5 --object-graph "Cause & Effect Graph" --depth 1
```

**4. Output formats**

In `markdown`, the neighborhood is a markdown document with a Mermaid flowchart (seeds bold, nodes past `--depth` dashed, edge labels on the arrows); it is meant for showing a small neighborhood to a person, not for processing.

In `json`, a neighborhood is an adjacency list: each node has an `id`, `label`, `seed`, `annotations` (cells, as in lists), `incoming` (node IDs only), and `outgoing` edges with `to`, `label`, and `annotations`.
`graphIncludesAdditionalNodes` is `true` when some edge points to a node past `--depth`, which is then not in `nodes`.

### Symbolication

A Call Tree may sometimes contain symbols which are labeled with an address instead of a name.
This is due to missing symbolication data.
Symbolication is the process of mapping addresses from memory to the names of functions they belong to.
Symbolication data might be contained within binaries themselves or in a dedicated `.dSYM` file.
An unsymbolicated label in a Call Tree can look like this:

```
0x10ba0fb8c (TestBinary +0xa2fb97) <67ERTE70-5899-1D59-XG44-347625943P58>
```

 - `0x10ba0fb8c`: return address on the stack
 - `TestBinary`: name of the binary
 - `+0xa2fb97`: offset of the return address from the load address of the binary
 - `67ERTE70-5899-1D59-XG44-347625943P58`: UUID corresponding to a specific build of the binary

Building the same library twice (even if the source code is exactly the same) may produce different binaries — for example, individual functions may be laid out in a different order.
The UUID can be used to determine whether a `.dSYM` (or a binary with symbolication data) corresponds to the binary which was traced.

If a `.dSYM` (or a binary with symbolication data) cannot be located automatically, ask the user to provide it.

After the user has provided matching `.dSYM`s (or binaries with symbolication data), `xctrace symbolicate` can be used to add symbols to the `.trace` file.
In order to avoid confusion, it is possible to check what the UUID of a `.dSYM` (or a binary with symbolication data) is via the utility `dwarfdump`.
Executing `dwarfdump <path to .dSYM or binary with symbolication data> --uuid` will print UUIDs for each architecture contained within:

```
$ dwarfdump /path/to/dSYM/or/binary/with/symbolication/data/TestBinary.dSYM --uuid
UUID: 67ERTE70-5899-1D59-XG44-347625943P58 (arm64) /path/to/dSYM/or/binary/with/symbolication/data/TestBinary.dSYM/Contents/Resources/DWARF/TestBinary
```

## Tips and tricks

- Some outputs, such as call trees, can be very long. Plan to redirect or filter them rather than relying on raw terminal output.
- When grepping a call tree printed in `text` formatting, add `--hide-heaviest-stack`. Otherwise, every frame of the heaviest stack trace matches twice: once in the heaviest stack section and once in the call tree.
- Call trees come with built-in metrics that depend on the instrument. For example, a CPU Profiler usually comes with Samples (number of backtraces) and Cycles (number of CPU cycles elapsed), while a Time Profiler usually comes with Samples and Weight (elapsed time). When in doubt about which metrics are present, inspect the columns of the call tree.

| Format | Good for | Bad for |
|---|---|---|
| `text` (default) | Reading | Processing |
| `markdown` | `grep`, saving tokens | Scripts, reading |
| `json` | Scripts, e.g. in Python | Token use: it is the most verbose |

| Command | Length | Commentary |
|---|---|---|
| `xctrace triage` | 100s of lines | We're trying to provide concise results by default. |
| `xctrace show` | 100s of kilobytes | `show` can potentially be very expensive because, depending on the configuration, the result might be worth an entire database table of data. |
| `xctrace toc` | usually <200 lines | Schema of the file; the length mostly depends on the number of instruments included in the run. |
| `xctrace list` | 100s of lines | Schema of the recorded data; the length mostly depends on what events were observed during recording.  |

## Common pitfalls

- Avoid writing scripts that count whitespace to infer node depth.
- It is almost always better to use `xctrace show` than `xctrace export`. The `show` command presents curated data, while the `export` command is a tool printing the raw data as XML.
- When specifying time, do NOT use real numbers; use integers. A unit is always required: nanoseconds (ns), microseconds (us), milliseconds (ms), or seconds (s). Negative integers are not permitted.
- Do not reuse a Node ID after changing the call tree's content (for example with `--function`, a different time range, or `--top-functions`). Resolve the node with `--resolve` first, and pass the resulting stable identifier instead. Presentation options such as `--format` or `--arrange-columns` keep Node IDs.
- Do not pass the whole Symbol Descriptor JSON to `flatten-library` or `charge-library`. These functions take only the value of its `uuid` field. `callers-of` and `callees-of` additionally require a `symbol=` or `library=` prefix.
- Do not use `string-matching` on the columns a Call Tree displays, such as "Library Name"; it only filters on the columns listed under *Filterable table columns*. To show only your own code, use `hide-system-libraries`, `flatten-system-libraries`, `callers-of` or `callees-of` with `library=`, or `--top-functions`.
- Wrap `--function` expressions in single quotes. Weight and column names such as "# Samples" contain spaces and `#`, and Symbol Descriptors contain JSON, which the shell would otherwise split or interpret.
