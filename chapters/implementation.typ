#import "@preview/fletcher:0.5.8": diagram, edge, node

= Implementation <Implementation>

== Overview

The @cal to Rust Transpiler `crt` is a command line program written in Rust.
It reads an @xdf network and the @cal sources it references,
and writes a Cargo project that executes the network.
The front end parses the input with the lexer and parser of @dcg and converts the result into a Rust syntax tree.
The code generator emits one Rust module per actor class,
the channel types,
and a `main` function that creates the instances and drives their execution.
The emitted source is finally parsed back,
formatted and written to disk.
There is no intermediate representation:
all analyses,
such as token rates or priority orders,
work directly on the syntax tree of the actor being translated.
@PipelineFigure shows these stages.

#figure(
  diagram(
    node-stroke: 0.6pt,
    node-corner-radius: 3pt,
    spacing: (12mm, 10mm),
    node((0, 0), [XDF network, \ CAL sources], stroke: none),
    node((1, 0), [Lexer, parser and \ network reader of DCG]),
    node((2, 0), [Conversion to a \ Rust syntax tree]),
    node((2, 1), [Code generator]),
    node((1, 1), [Parse-back and \ formatting]),
    node((0, 1), [Cargo project], stroke: none),
    edge((0, 0), (1, 0), "->"),
    edge((1, 0), (2, 0), "->", [`cxx`]),
    edge((2, 0), (2, 1), "->"),
    edge((2, 1), (1, 1), "->", [text], label-side: left),
    edge((1, 1), (0, 1), "->"),
  ),
  caption: [Stages of `crt`.
    The front end runs C++ code of DCG through the `cxx` bridge (@ReuseFrontend),
    all later stages are written in Rust.],
) <PipelineFigure>

@Scaffolding covers the front end and the command line interface,
and @CodeEmission the infrastructure shared by all backends.
@TranslatingActors maps actors,
actions and schedules onto Rust.
@ChannelsAndPorts and @ExecutionBackends describe the parts that differ between backends,
and @GeneratedCodeProperties discusses the properties the generated code has by construction.

=== Performance Comparisons
For many parts of the transpiler,
several implementation approaches were tried.
These are compared by stating a relative performance difference,
e.g. "approach A turned out to be about 25% faster than approach B".
Such measurements follow the methodology described in @Methodology;
only the deviations from it are listed here.

Unless stated otherwise,
these measurements were taken on the eight-core Ryzen machine,
not on the Raspberry Pi.
The Ryzen machine also served as the development machine,
and its shorter build times made it the practical choice for comparisons carried out while the implementation was still changing.
Compiler versions and settings are those of @Methodology unless explicitly stated otherwise.
Unless noted otherwise,
the numbers refer to the `balanced` network with both `FIRE_BUDGET` and `CAP` at their default value of `1024`.
For changes that are independent of the execution backend,
they are the average over the `threads`,
`rayon` and `tokio` backends;
the `single` backend is excluded for all changes that relate to parallelism.

These numbers come with clear limitations.
Each comparison was made against the implementation as it stood at that point in development,
so the backends may be in different states from one comparison to the next.
Absolute figures are therefore not comparable across sections,
and only the relative difference within a single comparison is reported.
No claims are made about the interaction of several changes at once:
whether individual speedups accumulate,
multiply or cancel out depends on a variety of factors that were not tested for.
The purpose of these numbers is not a final evaluation but an illustration of the decisions taken during development.
They should be read as qualitative statements such as "this change yields a measurable speedup" rather than as quantitative results.
A detailed,
comparable and quantitative analysis is given in @Evaluation.

Similar limitations apply to the profiling results shown in this chapter.
For changes that are independent of the execution backend,
flame graphs @Flamegraph were recorded with `cargo-flamegraph` @CargoFlamegraph,
a wrapper around the Linux `perf` profiler,
from a single run of the `balanced` network on the `single` backend,
which keeps scheduling noise out of the profile.
For changes that relate to parallelism,
`samply` @Samply was used instead,
because it can attribute samples to individual threads.
In both cases,
the generated project was built in release mode with debug symbols and frame pointers enabled,
so that the profiler can unwind the call stack correctly.
Because the profiles stem from a single run,
only clearly dominant entries carry meaning;
differences of a few percent between neighbouring frames are within sampling noise.

=== Deliberate Limitations

`crt` supports the subset of @cal that @dcg supports,
and no more.
Partly this follows from the reused front end,
but it is also deliberate:
@dcg is the baseline of @Evaluation,
so a feature only `crt` supported would add effort without enabling any additional measurement.
The excluded features are those listed by @dcg @DCG:
`choose`,
sets,
collections and maps,
time and delay,
multichannel access with `at` and `all`,
regular expression schedules,
`old`,
`let`,
`mutable`,
lambdas,
type inference for actors,
imports with renaming,
and non-constant token rates.
For most of them,
@dcg names a supported alternative,
such as @fsm schedules instead of regular expressions.

Like @dcg,
`crt` assumes valid input.
It performs no semantic analysis of its own,
so errors such as an undeclared variable only surface when `rustc` compiles the generated project.
`crt` also omits the stages of @dcg behind its front end:
there is no actor classification,
no mapping and no optimisation phase.
Mapping is replaced by scheduling at run time in all four backends (@Positioning).
Restrictions on fan-out and multiple producers stem from the channel implementations and are discussed in @StructuralRestrictions.

== Scaffolding <Scaffolding>

A practical advantage of Rust is its build tooling:
Cargo fetches dependencies,
runs build scripts and builds the crate from a single manifest @RustBook.
`crt` keeps this on both sides of the translation.
`crt` itself is a Cargo crate whose build script also compiles the reused C++ sources of @dcg (@ReuseFrontend),
and its output is again a Cargo project,
with the backend's dependencies declared in the manifest and native C sources compiled by a generated build script.
`cargo run --release` thus builds and runs a generated network.
@dcg instead emits C++ sources and optionally a basic CMake file,
to which native sources have to be added by hand @DCG.

=== Reusing the Lexer, Parser and Network Reader of DCG <ReuseFrontend>

`crt` reuses the lexer,
parser and network reader of @dcg,
which guarantees that both generators accept the same language.
The fork of @dcg used in this thesis carries a few fixes,
among them for compilation with @gcc and Clang and for parsing list constants.
The baseline in @Evaluation is built from the same fork,
so both generators parse their input with identical code.

The two languages are connected with the `cxx` crate @Cxx,
which generates both sides of the foreign function interface from a module annotated with `#[cxx::bridge]`.
`cxx` checks the declarations against the C++ signatures at build time,
only admits types it can use safely from both sides,
such as references,
strings and `UniquePtr`,
and turns a C++ exception into an `Err` for functions declared to return a `Result`.
The build script compiles the generated glue,
two small shim files and four translation units of @dcg,
namely lexer,
parser,
syntax tree builder and network reader,
into a static library.
The rest of @dcg is not compiled.

The network crosses the boundary as plain _shared_ structs,
which `cxx` lays out identically in both languages:
the instances with their parameters,
the edges,
and the mapping from class names to files.
The shim runs the network reader of @dcg,
which also flattens hierarchical networks,
copies the result into these structs and frees the objects of @dcg.
Since the reader takes its paths from a global configuration object normally filled by the `main` function of @dcg,
which is not linked,
the shim defines that object itself.

The syntax tree cannot be passed this way.
It is a class hierarchy of 36 node types with raw owning pointers and polymorphic statements and expressions,
and `cxx` cannot express inheritance.
The node types are therefore _opaque_ to Rust,
and the shim provides one accessor function per field (@BridgeListing),
generated by a few preprocessor macros,
almost 200 in total.
In @BridgeListing,
the node types `Action` and `Expression` are only declared (lines 5-6),
so Rust can hold references to them but cannot see their fields.
`parse_cal` returns the root of the tree (line 14),
and the functions in lines 16-18 read the name of an action and its guard expressions,
the latter as a length and one accessor per position.
For polymorphic nodes,
the shim returns a numeric tag determined by `dynamic_cast`,
plus one downcast function per subclass.
Node types that only the actor merging optimisation of @dcg creates,
such as return statements,
are omitted,
and the conversion stops with an error should one appear.
The parse result is handed to Rust as a `UniquePtr` whose destructor frees the tree.

#figure(
  ```rust
  #[cxx::bridge(namespace = "shim")]
  pub mod ffi {
      #[namespace = "AST"]
      unsafe extern "C++" {
          type Action;
          type Expression;
      }

      unsafe extern "C++" {
          include!("cpp/shim.hpp");

          type Ast;

          fn parse_cal(code: &str) -> Result<UniquePtr<Ast>>;

          fn action_name(x: &Action) -> String;
          fn action_guard_len(x: &Action) -> usize;
          fn action_guard_at(x: &Action, i: usize) -> &Expression;
      }
  }
  ```,
  caption: [Excerpt of the bridge to the syntax tree of DCG.
    The node types are opaque,
    and every field is reached through an accessor function implemented in the C++ shim.],
) <BridgeListing>

Directly after parsing,
a conversion pass walks the C++ tree once and builds an equivalent Rust tree,
with enums for statements and expressions and `Option` for nullable children.
The C++ tree is then dropped,
and the code generator only works on plain Rust data.
The `unsafe` of the bridge thus stays in the front end and does not reach the generated programs.
Lexer and parser errors,
and files the reader cannot open,
arrive as `Err` values,
which `crt` reports with the offending file before stopping.

=== Command Line Interface <CLI>

`crt` takes the top-level network file and the source directory for resolving class names,
as in @InvocationListing.

#figure(
  ```sh
  crt ZigBee/src/multitoken_tx/Top_ZigBee_tx.xdf ZigBee/src \
      --backend rayon --out zigbee
  ```,
  caption: [Invocation of `crt` that generates the `zigbee` network with the `rayon` backend.],
) <InvocationListing>

@CliTable lists the options.
All of them are fixed at generation time,
so the generated code needs no run-time switches and only depends on the crates its backend uses.
The thread count is deliberately not fixed at generation time:
the parallel backends size their thread pools at startup to the available cores (@ExecutionBackends),
whereas @dcg fixes it during code generation for its mapping.

#figure(
  {
    set par(justify: false)
    table(
      columns: 3,
      stroke: none,
      align: (left, left, left),
      column-gutter: 0.6em,
      table.hline(stroke: 0.6pt),
      table.header([Option], [Default], [Effect]),
      table.hline(stroke: 0.4pt),
      `--out <DIR>`, `generated`, [Directory the Cargo project is written to.],
      `--backend <B>`, `single`, [Execution backend, one of `single`, `threads`, `rayon` and `tokio` (@ExecutionBackends).],
      `--cap <N>`, `1024`, [Capacity of every channel in tokens, at least 1 (@ChannelsAndPorts).],
      `--fire-budget <N>`, `1024`, [Maximum number of consecutive firings of one actor per scheduling call, where 0 means unlimited (@FiringLoop).],
      `--native-dir <DIR>`, [see text], [Directory of the C and C++ sources implementing native functions (@NativeFunctions).],
      `--orcc`, [off], [Emit the compatibility layer for native code written for ORCC (@OrccCompat).],
      `--typestate`, [off], [Encode FSM schedules in the type system (@Typestate).],
      table.hline(stroke: 0.6pt),
    )
  },
  caption: [Options of the `crt` command line interface.],
) <CliTable>

The capacity applies to all channels,
even though @xdf allows a size per connection.
@dcg also takes a default @fifo size from the command line,
and since no test network specifies per-connection sizes,
both generators run with identical capacities on every channel,
which allows varying the capacity for both alike in @CapScaling.
Without `--native-dir`,
`crt` looks for native sources in `lib/native` next to the source directory,
following the layout of the @ORCC applications.

=== Class Path Resolution and Imported Units <ClassPathResolution>

@xdf instances name their class with a dotted path such as `common_tx.source`.
The network reader of @dcg replaces the dots with path separators and looks for a `.xdf` file,
which it parses recursively and inlines as a subnetwork,
prefixing the instance identifiers to keep them unique.
Otherwise,
the class is an actor in the `.cal` file of that name.
`crt` receives the resulting mapping from class names to files,
parses each file once per class,
and keeps the actors in a map ordered by class name,
so the generated project does not depend on the order of the reader.

Units,
which hold constants,
functions and procedures shared between actors,
are imported by actors rather than referenced by the network.
`crt` collects all import paths into an ordered set and resolves each against the source directory,
first as a unit and,
if no such file exists,
with the last segment stripped as a symbol name.
Imports that resolve to no unit are skipped,
and units that fail to parse only produce a warning,
since a missing declaration that is actually used surfaces when the project is compiled.
Imports are deliberately resolved only one level deep:
recursive resolution would be simple to add,
but no test network needs it.
@SharedDecls describes how unit contents are emitted.

== Code Emission Infrastructure <CodeEmission>

This section covers the parts of the generator that are independent of the actor and the backend.

=== Layout of the Generated Project <ProjectLayout>

@LayoutListing shows the structure of a generated project.

#figure(
  ```
  out/
    Cargo.toml
    build.rs          only if the network uses native code
    native/           copies of the native C and C++ sources
    src/
      main.rs         shared declarations, channels, instances, scheduler
      chan.rs         channel and port types, capacity constant
      m_<actor>.rs    one module per actor class
  ```,
  caption: [Structure of a generated project.],
) <LayoutListing>

Each actor class gets its own module,
mirroring the one-file-per-actor structure of the @cal sources and keeping the files readable,
which a single generated file in early versions of `crt` was not.
`chan.rs` holds the channel and port types and the capacity `CAP`.
`main.rs` declares the modules,
defines `FIRE_BUDGET`,
holds the shared declarations of @SharedDecls,
and ends with `main`,
which creates channels and instances,
runs the initialize actions and starts the scheduler.
Actor modules begin with `use super::*` to see everything at the crate root.
Every file starts with `#![allow(warnings)]`,
because the generated code keeps @cal names and contains unused variables and redundant parentheses,
for which the warnings would not be actionable.

The manifest names the package after the network.
Only the `rayon` and `tokio` backends add a dependency,
the crate they are named after @Rayon @Tokio.
Native code adds the `cc` crate @CcCrate as build dependency,
plus `clap` @Clap for the compatibility layer of @OrccCompat.
The release profile enables thin link-time optimisation,
which allows inlining across crates,
and `panic = "abort"`.
Besides removing unwinding code,
aborting ends the whole program on a panic,
whereas unwinding would end only one thread and,
in the `threads` backend,
leave a poisoned actor mutex behind while the other threads keep running.
Native sources are copied into `native` and compiled by a generated build script (@NativeFunctions),
so the project is self-contained and builds without the original sources.

=== Emission, Parse-Back and Formatting

The generator emits Rust source as text built with formatting macros,
rather than as a syntax tree,
for example with the `quote` crate @Quote.
This keeps the templates close to the code they produce,
and @cal expressions translate almost verbatim.
Text,
however,
may be invalid Rust and is formatted inconsistently.
`crt` therefore parses every file back before writing it:
`proc-macro2` @ProcMacro2 tokenises it,
`syn` @Syn parses it into the syntax tree of a Rust file,
and `prettyplease` @Prettyplease prints it in a uniform style.
If parsing fails,
`crt` stops and prints the offending text,
so generator bugs show up during generation rather than as compiler errors in written files.
Every written file is thus syntactically valid,
while type and borrow checking is left to `rustc`.
Unlike `rustfmt` @Rustfmt,
`prettyplease` is a library,
so the output does not depend on an installed tool or its configuration.

=== Identifier Mangling and Name Hygiene <NameHygiene>

Every @cal name passes through one mangling function,
which replaces characters other than @ascii letters,
digits and underscores with underscores and prepends an underscore if the result is empty or starts with a digit.
This mostly affects instance identifiers from @xdf and from flattening.
Case is preserved,
so @cal names stay recognisable.

Names the generator introduces carry a fixed prefix per kind (@PrefixTable),
so they cannot collide with @cal names or each other.
The module prefix,
for example,
keeps an actor named `tokio` from shadowing the crate,
and the port prefix separates a port from a state variable of the same name.
Internal helpers start with two underscores,
which @cal programs do not use in practice.

#figure(
  table(
    columns: 3,
    stroke: none,
    align: (left, left, left),
    column-gutter: 0.6em,
    table.hline(stroke: 0.6pt),
    table.header([Kind], [Pattern], [Defined in]),
    table.hline(stroke: 0.4pt),
    [Actor module], `m_<class>`, [`main.rs`],
    [Actor instance], `inst_<id>`, [`main`],
    [Channel], `ch_<id>_<port>`, [`main`],
    [Port field], `port_<port>`, [actor struct],
    [FSM state], `St_<state>`, [actor module],
    [Raw native function], `__crt_ffi_<name>`, [`main.rs`],
    [Internal helper], `__<name>`, [anywhere],
    table.hline(stroke: 0.6pt),
  ),
  caption: [Prefixes of names introduced by the generator.],
) <PrefixTable>

Inside an actor,
the generator tracks the local variables in scope and the state variables of the actor.
Locals are emitted as they are,
state variables as fields of `self`,
and locals take precedence,
as in @cal.
Any other name refers to an item at the crate root,
so the generator never needs to know where it is defined.

The scheme has gaps.
The mangling is not injective,
also for composed names like `ch_<id>_<port>`,
and Rust keywords such as `match` are not escaped,
although the parse-back step reports the latter.
Moreover,
Rust rejects a local binding that shadows a constant,
which @cal allows.
None of this occurs in the test networks,
and raw identifiers,
uniqueness checks and renaming would close these gaps.

=== Mapping CAL Types to Rust Types

@TypeTable shows the type mapping.

#figure(
  table(
    columns: 2,
    stroke: none,
    align: (left, left),
    column-gutter: 0.8em,
    table.hline(stroke: 0.6pt),
    table.header([CAL], [Rust]),
    table.hline(stroke: 0.4pt),
    [`int`, `uint`, `int(size=n)`, `uint(size=n)`], `i64`,
    [`float`, `half`, `double`], `f64`,
    `bool`, `bool`,
    `String`, `String`,
    [`List(type: T, size=n)`], `Vec<T>`,
    [variable `T x[n][m]`], `Vec<Vec<T>>`,
    [array constant in a unit], `&'static [&'static [T]]`,
    table.hline(stroke: 0.6pt),
  ),
  caption: [Mapping of CAL types to Rust types.],
) <TypeTable>

Every integer type becomes `i64`.
Rust has no implicit integer conversions,
so mapping each width to its own type would require inferring the type of every subexpression and inserting casts,
which is the type checking `crt` does not perform.
With a single type,
every integer expression is well typed,
and the only casts needed are those to and from `usize` for indices and token counts.
That type must hold every value of every integer type in the program,
which rules out anything narrower than 64 bits,
and since `u64` cannot represent negative numbers,
`i64` is used.
It holds all values of @cal integer types up to 63 bits,
so only an unsigned value that needs all 64 bits would be lost.

This has two consequences.
Values do not wrap at their declared width,
so a program relying on the overflow of a narrow type behaves differently than under @dcg,
which uses the narrowest fitting C type.
No test network relies on such an overflow,
as the reference output of ZigBee confirms.
And narrow tokens take more space:
a `uint(size=8)` token occupies eight bytes instead of one,
which,
if anything,
works against `crt` in @Evaluation.
Declared widths still matter at the boundary to native code (@NativeFunctions).

All floating point types become `f64` for the same reasons,
lists become vectors pre-filled with default values,
and multidimensional variables become nested vectors.
Since indices are cast to `usize`,
Rust checks every array access at run time,
where an out-of-bounds access in the C++ code of @dcg is undefined behaviour.

=== Shared Declarations: Constants, Functions and Procedures from Units <SharedDecls>

The declarations of all units,
and the functions and procedures of all actors,
are emitted once at the crate root in `main.rs`.
Scalar constants become `const` items.
Array constants become `static` items instead,
because a `const` is inlined at every use,
which duplicated large lookup tables and inflated the binary size considerably in early versions of `crt` when testing with the AddArray network of the @ORCC applications.

A function becomes a Rust function whose body is its expression,
and a procedure a function without return value.
Functions and procedures of actors are emitted as free functions in the same place rather than as methods,
which keeps all callable code in one namespace,
as the name resolution of @NameHygiene assumes.
This requires that they do not access actor state,
and that function names are unique across the network,
because only the first definition of a name is emitted.
Both hold for all networks in this thesis,
whose functions are small helpers such as the fixed-point multiplication of ZigBee.

== Translating Actors <TranslatingActors>

Every actor becomes a struct in its own module,
with a constructor `new`,
an `init` method for the initialize action,
and a `schedule` method that fires the actor up to the firing budget.
The actor `headerAdd` of ZigBee (@ZigBee) serves as the running example,
with its @cal source in @HeaderAddListing, @ActionsListing and @ScheduleListing.
@ScheduleSkeletonListing shows its `schedule` method with only the state `s_idle` spelled out.
It summarises how the parts described in the following subsections fit together,
before they are described one by one.

#figure(
  ```rust
  pub fn schedule(&mut self) -> usize {
      let mut __avail_port_pl_bits = self.port_pl_bits.len();
      let mut __room_port_data = self.port_data.room();
      let mut __room_port_len = self.port_len.room();
      let mut __fired = 0usize;
      '__sched: while __fired < FIRE_BUDGET {
          match self.state {
              headerAddState::St_s_header => { ... }
              headerAddState::St_s_idle => {
                  if __avail_port_pl_bits >= 1 {
                      if __room_port_len >= 1 {
                          let __take_port_pl_bits = 1;
                          let __take_port_len = 1;
                          let mut bits_in = self.port_pl_bits.recv();
                          self.octet_index = 0;
                          self.octet_count = bits_in
                              + self.HEADER_LEN + 1;
                          self.port_len.push_back(self.octet_count);
                          self.state = headerAddState::St_s_header;
                          __avail_port_pl_bits -= __take_port_pl_bits;
                          __room_port_len -= __take_port_len;
                          __fired += 1;
                          continue '__sched;
                      }
                  }
              }
              headerAddState::St_s_payload => { ... }
          }
          break;
      }
      __fired
  }
  ```,
  caption: [The `schedule` method generated for `headerAdd`,
    with the arms of the states `s_header` and `s_payload` elided.],
) <ScheduleSkeletonListing>

`schedule` first reads how many tokens each input port holds and how much room each output port has (lines 2-4),
and from then on tracks both in local counters (@RateAnalysis).
The loop labelled `'__sched` fires one action per iteration until the firing budget is exhausted (line 6, @FiringLoop).
Each iteration matches on the current @fsm state (line 7, @ValueFsm)
and tests the actions this state allows in priority order (@ActionSelection).
In `s_idle`,
the only such action is `get_data_len`,
which needs one token on `pl_bits` (line 10) and room for one token on `len` (line 11).
If both are available,
it consumes the token (line 14),
runs the body of the action (lines 15-17),
writes its output (line 18)
and moves to `s_header` (line 19).
It then updates the counters (lines 20-22)
and starts the next iteration (line 23).
If no action of the current state can fire,
control reaches the `break` in line 29,
and `schedule` returns the number of firings (line 31).
The body in lines 15-17 is a direct translation of the @cal source in @ActionsListing,
while everything around it is generated from the declarations of the action and the actor.

=== Actor State: Parameters, Variables and Port Fields

The struct has one field per parameter and state variable,
including constants declared with `=`,
one for the @fsm state,
and one public field per port,
of type `InPort<T>` or `OutPort<T>` (@PortInterface),
which the schedulers access directly.
The constructor takes the parameters and ports,
binds each state variable to its initial value with a `let` in declaration order,
and then builds the struct.
Initializers that refer to parameters or earlier variables thereby resolve to the constructor's own bindings.
Uninitialised variables receive the default value of their type,
since Rust requires initialisation and @cal leaves the value unspecified.
`main` passes the parameter values from the @xdf network,
falling back to the default from the actor declaration and then to the type's default value.

=== Expressions

Most @cal operators are spelled the same in Rust;
only `=`,
`and`,
`or`,
`not`,
`mod` and `div` are mapped to `==`,
`&&`,
`||`,
`!`,
`%` and `/`.
Binary operators are emitted without added parentheses,
while those of the source are kept,
so grouping follows the precedence rules of Rust,
which agree with @cal for the operators used in the test networks.
Indices are cast to `usize`.
The conditional expression `if c then a else b end` maps onto Rust's `if` expression,
and list literals become `vec!` invocations.
A list comprehension becomes a block filling a vector in nested `for` loops over `a..=b`,
since the @cal range `a .. b` includes its upper bound.

=== Statements and Control Flow

Statements map onto Rust almost one to one:
`:=` becomes `=`,
and `if`,
`while`,
`foreach` and blocks become their Rust counterparts,
with one nested `for` loop per generator.
Procedure calls call the corresponding crate-level function,
and `print` and `println` become the Rust macros,
with string concatenation flattened into `{}` placeholders.
Local variables are declared with `let mut` and default-initialised if needed.

=== Actions: Input Patterns, Guards and Output Expressions

Actions are not separate methods.
Each becomes a block inside `schedule` that checks whether the action can fire and,
if so,
fires it,
which gives the compiler the entire selection loop to optimise.
The block binds the input tokens to variables,
collecting $n$ tokens into a vector for patterns with `repeat n`,
declares the local variables,
and runs the statements.
Only then are the output expressions evaluated and written,
so they see the final values,
as @cal requires.
Finally,
the block updates the @fsm state and the counters of @RateAnalysis.
Multiple guard expressions are joined with `&&`,
and where the guard is evaluated is the subject of @Peeking.
@ValueFsmListing shows the result for two actions of `headerAdd`.

=== Static Rate Analysis and Firing Conditions <RateAnalysis>

An action needs enough tokens on its inputs and,
because channels are bounded,
enough room on its outputs.
Input rates follow from the input patterns and are constant,
as @dcg requires.
Output rates are derived from the output expressions,
unless a repeat count depends on the input tokens or local variables,
in which case the action only requires room for one token and the output port holds back any surplus (@PortInterface).

`schedule` reads the available tokens and free space of each port once per call into local counters,
and after each firing subtracts the amounts consumed and produced instead of reading the channels again.
This is sound because every channel has a single producer and a single consumer (@StructuralRestrictions):
while an actor runs,
others can only add input tokens and free output space,
so the counters only underestimate,
and anything that appears is seen in the next call.
In the parallel backends,
this avoids loading indices written by other cores on every firing.
@dcg offers the same optimisation with its option `--opt_sched` @DCG.
The amounts are bound before the action body runs,
in case a repeat count refers to a variable the body modifies,
and counters of outputs with unknown rate are re-read after the firing.

=== Peeking: Evaluating Guards Without Consuming <Peeking>

A guard may depend on the tokens the action would consume,
as in most actions of the generated test networks,
but the tokens may only be consumed if the guard holds.
If the guard refers to no input token,
it is checked together with the token counters,
and the tokens are then read with `recv`.
Otherwise,
the action checks the counters,
reads its tokens with `peek`,
which does not remove them,
and evaluates the guard on these values.
Only if the guard holds and there is room are the tokens removed,
and the body runs on the peeked values.
The choice is made per action,
so only actions whose guard depends on their input pay for peeking.
@dcg instead fetches the tokens up front for actors it classifies as static and passes them to the action functions @DCG.

=== Action Selection Under Priorities <ActionSelection>

A priority chain `a > b > c` makes every action outrank all later ones in the chain.
An entry may also name a tag,
matching every action named after it or with it followed by a dot.
Entries matching no action and self-edges such as `act1 > act1`,
which occur in the generated test networks,
are ignored with a warning.
For each set of candidates,
that is,
all actions or those of one @fsm state,
the generator orders the actions by repeatedly picking the first remaining one in declaration order that no remaining one outranks.
This respects all priorities and otherwise keeps the declaration order,
to which it also falls back with a warning if the priorities are cyclic.

The candidates are emitted in this order.
Each block first checks whether its action is enabled in the sense of @cal,
that is,
whether its tokens are available and its guard holds,
and only then whether there is room on its outputs.
The first action that is enabled and has room fires,
and the selection starts over at the highest priority (@FiringLoop).

The separate room check is needed for priorities.
@cal forbids an action to fire while one of higher priority is enabled,
and an action lacking room is still enabled.
In `crt`,
a candidate that is enabled but blocked therefore sets a flag,
which every candidate it outranks,
directly or transitively,
checks first.
Candidates it does not outrank may still fire,
since @cal leaves that choice open.
@dcg is more conservative and stops at the first enabled action that lacks room.
Compared to @SelectionTree,
the room check thus moves behind the guard,
and a blocked candidate only passes the turn to candidates it does not outrank.

=== FSM Schedules as a State Field <ValueFsm>

By default,
the @fsm becomes an enum with one `St_` variant per state,
stored in a field of the actor.
`schedule` matches on it,
and each arm holds the candidates of its state in priority order,
each ending with an assignment of its target state (@ValueFsmListing).
Every state gets an arm,
even one that no transition leaves.

#figure(
  ```rust
  headerAddState::St_s_header => {
      let mut __held_0 = false;
      if self.octet_index < self.HEADER_LEN {
          if __room_port_data >= 1 {
              let __take_port_data = 1;
              let mut data_out: i64 = 0;
              data_out = self.Header[(self.octet_index) as usize];
              self.octet_index = self.octet_index + 1;
              self.port_data.push_back(data_out);
              self.state = headerAddState::St_s_header;
              __room_port_data -= __take_port_data;
              __fired += 1;
              continue '__sched;
          } else {
              __held_0 = true;
          }
      }
      if !__held_0 {
          if __room_port_data >= 1 {
              let __take_port_data = 1;
              self.octet_index = self.octet_index + 1;
              self.port_data
                  .push_back(self.octet_count - self.HEADER_LEN - 1);
              self.state = headerAddState::St_s_payload;
              __room_port_data -= __take_port_data;
              __fired += 1;
              continue '__sched;
          }
      }
  }
  ```,
  caption: [The state `s_header` of `headerAdd` as generated by `crt`.
    `send_header` precedes `send_length` because of the priority between them,
    and blocks it while it lacks room.],
) <ValueFsmListing>

In @ValueFsmListing,
`send_header` is tested first,
because it outranks `send_length`.
Its guard is checked in line 3,
and since it refers to no input token,
no peeking is needed (@Peeking).
If the guard holds and `data` has room (line 4),
the action declares its local variable (line 6),
runs its body (lines 7-8),
writes the header octet (line 9)
and remains in `s_header` (line 10).
If the guard holds but `data` is full,
`send_header` is enabled but blocked,
and sets `__held_0` in line 15.
`send_length` checks this flag first (line 18),
so it cannot overtake the header,
as @ActionSelection requires.
Once all five header octets are sent,
the guard of `send_header` fails,
and `send_length` fires and moves on to `s_payload` (line 24).

This translation is simple and fast,
but the @fsm exists only at run time:
nothing but the generator ensures that an action is only fired in a state that allows it.

=== Typestate FSMs: Lifting the State into the Type System <Typestate>

@dcg,
like the state field translation of @ValueFsm,
represents the @fsm state as a run-time value.
With `--typestate`,
`crt` instead moves the state into the type of the actor,
which is one of the main differences between the two generators.
The typestate pattern encodes an object's state in a type parameter,
so operations are only defined in the states that allow them,
and invalid calls are rejected at compile time @Typestate1986 @RustTypestates.

In both designs described below,
the generator emits a zero-sized marker type per state,
and the actions of each state go into a method `step` that only exists for that state.
Firing an action in the wrong state is therefore a type error,
and every transition target is checked by the compiler.
Since the type changes with every transition,
the rest of the program uses a wrapper that hides the state and forwards `init`,
`schedule` and the port accessors,
so the backends treat it like any other actor.
Because `step` consumes its receiver,
the counters of @RateAnalysis live in a small per-actor struct that `schedule` fills once per call and passes to every `step`,
so the firing conditions are identical to @ValueFsm.

The first design made the actor struct itself generic over the state,
held in a `PhantomData<S>` field (@TypestateMoveListing, line 4).
`step` took the actor by value (line 8),
so the actor could no longer be used in the old state once it was called.
The body of `get_data_len` in lines 11-20 is the same as in @ScheduleSkeletonListing,
except that the counters are reached through `__c`.
If the action fired,
`into_state` moved all fields into the struct for the target state (line 22),
and otherwise `step` returned the actor unchanged (line 27).
The wrapper was the enum in lines 30-35,
with one variant per state,
whose method `fire` took the actor out,
called `step` and stored the result,
using the placeholder variant `__Moving` (line 34) in between.

#figure(
  ```rust
  pub struct St_s_idle;
  pub struct headerAdd<S> {
      octet_count: i64,
      __state: core::marker::PhantomData<S>,
  }
  impl headerAdd<St_s_idle> {
      fn step(
          mut self,
          __c: &mut headerAddCounters,
      ) -> (headerAddFsm, bool) {
          if __c.__avail_port_pl_bits >= 1 {
              if __c.__room_port_len >= 1 {
                  let __take_port_pl_bits = 1;
                  let __take_port_len = 1;
                  let mut bits_in = self.port_pl_bits.recv();
                  self.octet_index = 0;
                  self.octet_count = bits_in + self.HEADER_LEN + 1;
                  self.port_len.push_back(self.octet_count);
                  __c.__avail_port_pl_bits -= __take_port_pl_bits;
                  __c.__room_port_len -= __take_port_len;
                  return (
                      headerAddFsm::St_s_header(self.into_state()),
                      true,
                  );
              }
          }
          (headerAddFsm::St_s_idle(self), false)
      }
  }
  pub enum headerAddFsm {
      St_s_header(headerAdd<St_s_header>),
      St_s_idle(headerAdd<St_s_idle>),
      St_s_payload(headerAdd<St_s_payload>),
      __Moving,
  }
  ```,
  caption: [Excerpt of the first typestate translation of `headerAdd`,
    with all but one field of the struct omitted.],
) <TypestateMoveListing>

This design turned out to be slow,
because every firing moved the whole actor:
`fire` moved it out of the enum,
`step` took it by value,
a transition moved all fields into the struct of the target state,
and `fire` wrote the result back.
The state field translation instead works on the actor in place,
so the compiler can keep its fields in registers across firings.
Removing the moves would have required the compiler to inline `fire` and `step` completely and to recognise that source and destination are the same memory,
which it did not do.
In the release build of `balanced`,
7 of the `fire` functions were not inlined,
and the program contained 75 calls to `memcpy` copying actors of 152 to 256 bytes,
against a single one with state fields.
Forcing inlining with `#[inline(always)]` removed most `memcpy` calls but not the copies,
which were then performed inline in the firing loop,
and made the translation about 11% slower.

The final design therefore separates the data of the actor from its state (@TypestateListing).
The data lives in a plain struct,
and the type generic over the state is only a _view_ of it,
consisting of a mutable reference to the data (line 3) and the `PhantomData<S>` field (line 4).
`step` still takes the view by value (line 8),
but now returns a view of the target state built from the same reference (line 22).
The action body is unchanged apart from reaching the fields through `self.d` (lines 15-18).
The wrapper stores the data together with a plain enum tag,
creates the view for the current tag in `fire`,
and stores the tag of the returned view.
A transition now moves only a reference while the data stays in place,
so the compiler can treat it like the state field translation.
This made the typestate translation about 30% faster than the first design and on par with the state field translation.

#figure(
  ```rust
  pub struct St_s_idle;
  pub struct headerAdd<'a, S> {
      d: &'a mut headerAddData,
      __state: core::marker::PhantomData<S>,
  }
  impl<'a> headerAdd<'a, St_s_idle> {
      fn step(
          mut self,
          __c: &mut headerAddCounters,
      ) -> (headerAddNext<'a>, bool) {
          if __c.__avail_port_pl_bits >= 1 {
              if __c.__room_port_len >= 1 {
                  let __take_port_pl_bits = 1;
                  let __take_port_len = 1;
                  let mut bits_in = self.d.port_pl_bits.recv();
                  self.d.octet_index = 0;
                  self.d.octet_count = bits_in + self.d.HEADER_LEN + 1;
                  self.d.port_len.push_back(self.d.octet_count);
                  __c.__avail_port_pl_bits -= __take_port_pl_bits;
                  __c.__room_port_len -= __take_port_len;
                  return (
                      headerAddNext::St_s_header(self.into_state()),
                      true,
                  );
              }
          }
          (headerAddNext::St_s_idle(self), false)
      }
  }
  pub enum headerAddNext<'a> {
      St_s_header(headerAdd<'a, St_s_header>),
      St_s_idle(headerAdd<'a, St_s_idle>),
      St_s_payload(headerAdd<'a, St_s_payload>),
  }
  ```,
  caption: [Excerpt of the final typestate translation of `headerAdd`.],
) <TypestateListing>

The guarantee this buys is narrower than the pattern suggests,
because the generator writes both the schedule and the code it constrains.
In the final design,
action bodies only see the data of the actor,
while the state is held by the wrapper and changes only through the view that `step` returns.
No statement can therefore read or overwrite the state in the middle of a firing,
which the state field translation permits,
since every action there has mutable access to the whole actor.
What the compiler cannot check is that the generator placed each action in the states the @cal schedule allows:
an action emitted into the wrong `step` would still compile.
The encoding thus protects the structure of the generated code,
for example against a later optimisation in the generator that rearranges actions,
rather than the translation of the schedule itself.
The remaining run-time cost of the typestate translation is measured in @Evaluation.

=== The Initialize Action

The initialize action becomes the method `init`,
emitted without @fsm transition and counters.
`main` calls it once per instance before scheduling starts,
when all channels are empty,
so its output always fits.
An initialize action that consumes tokens could only fire if another instance had produced them before,
so `crt` warns about it.

=== The Firing Loop and the Firing Budget <FiringLoop>

`schedule` repeats the selection of @ActionSelection until no action can fire or `FIRE_BUDGET` firings have happened,
and returns the number of firings,
which the `threads` and `tokio` backends use to detect idle actors.
The budget defaults to 1024,
and 0 removes the bound.
Without it,
an actor with a full input channel fires up to `CAP` times in a row,
delaying downstream actors,
lengthening a Rayon superstep,
and holding the actor's mutex in the `threads` backend.
A smaller budget returns control more often at the cost of scheduling overhead,
as measured in @BudgetScaling.
After `schedule` returns,
the backends with shared channels commit the actor's ports,
making its effects visible to its neighbours (@ChannelsAndPorts).

In an earlier design,
an actor fired at most once per call,
leaving it to the scheduler to call it again quickly.
A budget of 1 reproduces this behaviour,
and on `balanced` the default budget of 1024 is about 34 times faster on average.
Firing once per call pays the scheduling cost for every firing:
a lock and a commit of all ports in the `threads` backend,
and in `tokio` a channel send per output port,
each carrying the tokens of a single firing.
The effect is largest for Rayon,
about 80 times,
where every superstep then advances each actor by at most one firing.

=== Native Functions and Procedures <NativeFunctions>

For every `@native` function or procedure,
`crt` declares the C symbol in an `unsafe extern "C"` block under a prefixed name,
and emits a safe wrapper with the @cal name that converts between the Rust types of @TypeTable and C types using `as` casts.
The C type follows the declared width and signedness,
so `uint(size=8)` becomes an unsigned char and an unsized integer an int,
as in @dcg.
Booleans are passed as int,
floating point values as float,
or as double if declared as `double` or wider than 32 bits.
Lists and strings cannot be passed by value,
so `crt` rejects natives that use them.
Actor code calls the wrapper like any other function,
so the only `unsafe` blocks are inside the wrappers (@UnsafeConfinement).

To keep the Cargo workflow of @Scaffolding,
`crt` also takes care of building the native code.
It collects the C sources recursively from the native directory,
copies them,
headers included,
into the `native` directory of the generated project,
and emits a build script that compiles them with the `cc` crate (@BuildScriptListing).
`cc` invokes the system C compiler for every translation unit,
bundles the objects into a static library,
and tells Cargo to link it into the program,
so `cargo build` compiles and links the native code without further configuration.
For ZigBee,
the build script compiles the single file `linux.c` (line 5),
which implements the file access of `source` and `sink`.
The `native` directory is on the include path (line 3),
and changes to it trigger a rebuild (line 7).
Because `cc` respects the target that Cargo builds for,
cross-compiling the project cross-compiles the C code as well.
@dcg,
in contrast,
leaves adding the native sources to its CMake file to the user @DCG.

#figure(
  ```rust
  fn main() {
      cc::Build::new()
          .include("native")
          .opt_level(3)
          .file("native/linux.c")
          .compile("crt_native");
      println!("cargo:rerun-if-changed=native");
  }
  ```,
  caption: [The build script generated for ZigBee.],
) <BuildScriptListing>

A cleaner option would be to write native functions in Rust.
They could then take and return any type of @TypeTable,
including lists and strings,
and the generated program would contain no `unsafe` code at all.
This was left out,
because the native code of the test networks and of the @ORCC applications is written in C,
and using it unchanged keeps the comparison with @dcg on identical code.
The boundary to C is not free either:
the C code is compiled separately,
so the Rust compiler cannot inline calls across it.
How much this costs is left to future work (@FutureWork).

=== The ORCC Compatibility Layer <OrccCompat>

Native code written for @ORCC,
such as the file access of ZigBee,
reads its settings,
among them input and output file names,
through a global pointer `opt` to a struct declared in `options.h`.
Like @dcg,
`crt` provides this with `--orcc`.
It writes `options.h` into the `native` directory,
where the generated build script of @NativeFunctions puts it on the include path,
adds the command line parser `clap` to the manifest,
emits a `#[repr(C)]` struct of the same layout,
and exports `opt` as an unmangled `static mut`.
At startup,
`main` parses the options `-i` and `-w`,
the only ones the test networks need,
fills a heap-allocated options struct with them and the @ORCC defaults,
and stores its address in `opt`,
deliberately leaking it for the lifetime of the program.
This single `unsafe` write happens before any actor runs or any thread starts,
so nothing can race with it.

== Channels and Ports <ChannelsAndPorts>

Every connection of the network becomes a bounded @fifo channel that holds up to `CAP` tokens,
and actors reach channels only through ports.
This section first describes the concepts shared by all backends:
the port interface that the actor code is written against (@PortInterface)
and the ring buffer behind most channels (@RingBuffers).
It then turns to the earlier channel designs that led to this structure,
and to the channel implementations of the individual backends.

=== The Port Interface Shared by All Backends <PortInterface>

Actor code only uses two port types,
whose methods are the same in every backend.
An `InPort` offers `len` for the number of available tokens,
`peek` to read a token at an offset without removing it,
and `recv` and `pop_front` to remove tokens.
An `OutPort` offers `room` for the free space and `push_back` to write a token.
Both have a `commit` method that the parallel backends call after `schedule` (@BatchedCommit).
Since the generated actor code depends only on this interface,
it is identical for all backends;
only `chan.rs` and the scheduler differ.

`push_back` never fails.
If the channel is full,
the token goes into a local overflow queue of the output port,
which is drained into the channel whenever there is room,
and the port reports no room while the queue is not empty.
The overflow queue is needed for actions whose output rate is unknown (@RateAnalysis) and for initialize actions,
which only check for room for a single token.
An output port that is not connected is represented by an empty variant that discards all tokens and always has room.

=== Ring Buffers <RingBuffers>

All channels except those of the `tokio` backend are ring buffers:
an array of slots with a read and a write position,
both of which wrap around to the start of the array when they reach its end.
The slots from the read position up to the write position hold the queued tokens,
and the others are free.
Since equal positions mean an empty ring,
one slot always stays free,
and a ring for `CAP` tokens has `CAP + 1` slots.

When a ring is shared between threads,
each side also decides when the other side learns about its progress.
Every side therefore has two positions:
its _head_,
where it reads or writes next,
and its _index_,
the position it has last published to the other side.
The consumer only reads tokens up to the published write index,
and the producer only reuses slots up to the published read index.
Publishing happens in the `commit` method of the ports,
which the parallel backends call after every call of `schedule` (@BatchedCommit).
@RingFigure shows the four positions on the channel `chip` of ZigBee,
from `chipMapper` to `qpskMod`.
While both actors are in the middle of a call (a),
`qpskMod` has read two tokens whose slots `chipMapper` cannot reuse yet,
and `chipMapper` has written two tokens that `qpskMod` cannot see yet.
After both have committed (b),
each index has caught up with its head,
and the two tokens written by `chipMapper` have become visible.

#let ring-colors = (
  read: luma(205),
  visible: rgb("#a6cee3"),
  written: rgb("#fdbf6f"),
  free: white,
)

#let ring-row(kinds, marks) = {
  let w = 10mm
  let h = 6mm
  block(width: w * kinds.len(), height: h + 13mm, {
    for (i, k) in kinds.enumerate() {
      place(dx: w * i, box(width: w, height: h, fill: ring-colors.at(k), stroke: 0.6pt))
    }
    for (i, names) in marks {
      place(dx: w * i + w / 2 - 15mm, dy: h + 1mm, box(width: 30mm, align(center, text(
        size: 0.8em,
        [↑ \ ] + names.map(raw).join(linebreak()),
      ))))
    }
  })
}

#figure(
  kind: image,
  {
    let swatch(k) = box(width: 3mm, height: 3mm, fill: ring-colors.at(k), stroke: 0.6pt, baseline: 0.5mm)
    grid(
      columns: 2,
      column-gutter: 3mm,
      align: (right + top, left),
      [(a)],
      ring-row(
        ("free", "read", "read", "visible", "visible", "visible", "written", "written", "free", "free"),
        ((1, ("cons.index",)), (3, ("cons.head",)), (6, ("prod.index",)), (8, ("prod.head",))),
      ),
      [(b)],
      ring-row(
        ("free", "free", "free", "visible", "visible", "visible", "visible", "visible", "free", "free"),
        ((3, ("cons.index", "cons.head")), (8, ("prod.index", "prod.head"))),
      ),
    )
    set text(size: 0.85em)
    grid(
      columns: 2,
      column-gutter: 6mm,
      row-gutter: 2mm,
      align: left,
      [#swatch("read") read, not yet released], [#swatch("visible") visible to the consumer],
      [#swatch("written") written, not yet published], [#swatch("free") free],
    )
  },
  caption: [Positions in the ring buffer of the channel `chip` from `chipMapper` to `qpskMod`,
    (a) while both actors are in the middle of a call of `schedule`
    and (b) after both have committed their ports.
    The ring is shortened to ten slots.],
) <RingFigure>

=== Earlier Channel Designs

The ring buffers are the third design of the channels.
The first used the unbounded channels of `std::sync::mpsc` from the standard library @RustStd.
They offer no way to query the number of queued tokens,
so a separate shared counter had to track it,
and no way to read a token without removing it.
On `balanced`,
these channels were about 4.2 times slower than the final implementation,
averaged over `threads` and `rayon`.
@MpscFlamegraph shows where the time goes:
about 65% of the samples fall into the channel code of the standard library,
mostly atomic read-modify-write operations performed for every single token.
The standard library channels support any number of producers,
and pay for this generality on every send and receive.

#figure(
  image("../assets/figures/flamegraph-mpsc.svg", width: 100%),
  caption: [Flame graph of `balanced` on the `single` backend with `std::sync::mpsc` channels,
    with the frames of all actors merged into `actor_*`.],
) <MpscFlamegraph>

The second used the bounded channels of the `crossbeam-channel` crate @Crossbeam,
which offer bounded and unbounded variants,
but no way to read a token without removing it.
Since guards need exactly that (@Peeking),
every input port had to move tokens from the channel into a local buffer before it could inspect them.
`crt` therefore implements its own channels.
For the comparisons below,
the earlier channels were placed behind the current port interface,
so only the channel implementation differs.

=== Single-Threaded Channels: Ring of Cells

The `single` backend runs all actors on one thread,
so its channels need no synchronisation.
The first version wrapped a `VecDeque` in a `RefCell`,
shared through an `Rc`.
Every access then checks the borrow flag of the `RefCell` at run time,
and the queue may reallocate as it grows.
The current version is a ring buffer as described in @RingBuffers.
Since nothing has to be published to another thread,
it has only one read and one write position,
which are stored in `Cell`s,
as are the slots,
which allow mutation through a shared reference without any run-time check.
Tokens of a `Copy` type are read with `Cell::get`,
others are taken out,
cloned and put back.
This made `single` about 1.9 times faster.

=== Lock-Free SPSC Ring Buffers

The `threads` and `rayon` backends share their channels between threads.
Every channel has exactly one producer and one consumer (@StructuralRestrictions),
so the shared ring buffer of @RingBuffers needs no locks @LamportQueue.
@SpscListing shows its producer side.
Each side of the ring is a `Side` struct with its index,
its head and a cache (lines 2-6).
`try_push` writes a token into the slot at the producer's head (line 19) and advances the head (line 20),
both with relaxed stores only.
Before that,
it checks whether the next slot is still occupied (lines 11-18).
For this check it uses `cache`,
the last read index the producer has seen,
and only loads the consumer's index when the ring looks full according to the cache (line 13).
Most pushes thus never touch the consumer's side @MCRingBuffer.
`publish_write` makes the written tokens visible by storing the head into the index with release ordering (line 27).
The consumer loads this index with acquire ordering,
which guarantees that it also sees the tokens written before.
The consumer side,
with `pop` and `publish_read`,
mirrors the producer side and is not shown.
Both sides are aligned to 128 bytes (line 1) to keep them on separate cache lines,
since otherwise every update by one side would invalidate the cache line the other side is working on.
A `peek` reads the slot at the given offset from the consumer's head,
without any intermediate buffer.
Replacing the `crossbeam` channels with these rings made `balanced` about 3.9 times faster,
averaged over the two backends that use them.

The channels of @dcg follow the same scheme,
but in the version this work started from,
the read and write index were `volatile`,
and a `full` flag was written by both producer and consumer.
`volatile` provides neither atomicity nor any ordering between threads,
so these accesses were data races,
which are undefined behaviour in C and C++ @Cpp20 @CppMemoryModel,
and in multithreaded runs the generated programs dropped tokens.
The fork of @dcg used in @Evaluation replaces them with atomic indices with release and acquire ordering,
as in `crt`.
In Rust,
the original structure does not compile:
mutating a value through a reference shared between threads requires interior mutability,
and the only kinds safe Rust accepts across threads are atomics and locks,
each with an explicit ordering.
Atomics alone do not make a flag written by both sides correct,
but such a mistake remains an ordinary logic error with defined behaviour,
whereas the data race that caused @dcg to drop tokens is ruled out at compile time (@DataRaceFreedom).

#figure(
  ```rust
  #[repr(align(128))]
  pub struct Side {
      index: AtomicUsize,
      head: AtomicUsize,
      cache: AtomicUsize,
  }

  impl<T: Slot> Chan<T> {
      pub fn try_push(&self, value: T) -> bool {
          let w = self.prod.head.load(Ordering::Relaxed);
          let next = if w + 1 == self.slots { 0 } else { w + 1 };
          if next == self.prod.cache.load(Ordering::Relaxed) {
              let r = self.cons.index.load(Ordering::Acquire);
              self.prod.cache.store(r, Ordering::Relaxed);
              if next == r {
                  return false;
              }
          }
          T::put(&self.buf[w], value);
          self.prod.head.store(next, Ordering::Relaxed);
          true
      }

      pub fn publish_write(&self) {
          let head = self.prod.head.load(Ordering::Relaxed);
          if head != self.prod.index.load(Ordering::Relaxed) {
              self.prod.index.store(head, Ordering::Release);
          }
      }
  }
  ```,
  caption: [Producer side of the SPSC ring buffer.],
) <SpscListing>


=== The Slot Abstraction: Atomics and the Locking Fallback

The slots of a ring shared between threads must be writable through a shared reference.
The usual way to achieve this is an `UnsafeCell` @RustStd,
whose use requires `unsafe` code and relies on the index protocol to rule out concurrent access to the same slot.
`crt` instead stores tokens through the `Slot` trait (@SlotListing),
which maps every token type to a thread-safe cell.
The associated type `Cell` must be `Send` and `Sync` (line 2),
so that a ring of such cells can be shared between threads,
and `put` and `get` access a cell through a shared reference (lines 4-5).
Integers and booleans are stored in the atomic type of the same size,
such as `AtomicI64` for `i64` (line 9),
and floating point values in an `AtomicU64` holding their bit pattern.
Slots are accessed with relaxed ordering (lines 14 and 17),
which compiles to plain loads and stores on x86-64 and AArch64 @CppMappings,
while the acquire and release operations on the indices provide the necessary ordering.
Types without an atomic counterpart,
such as lists and strings,
fall back to a `Mutex` per slot.
The ring itself thus contains no `unsafe` code,
and a mistake in the index protocol could produce wrong tokens but never a data race (@DataRaceFreedom).
For `i64` tokens,
the `Mutex` fallback would make `balanced` about 2.2 times slower than the atomic slots.

#figure(
  ```rust
  pub trait Slot: Clone + Default {
      type Cell: Send + Sync;
      fn cell(value: Self) -> Self::Cell;
      fn put(cell: &Self::Cell, value: Self);
      fn get(cell: &Self::Cell) -> Self;
  }

  impl Slot for i64 {
      type Cell = std::sync::atomic::AtomicI64;
      fn cell(value: Self) -> Self::Cell {
          std::sync::atomic::AtomicI64::new(value)
      }
      fn put(cell: &Self::Cell, value: Self) {
          cell.store(value, Ordering::Relaxed);
      }
      fn get(cell: &Self::Cell) -> Self {
          cell.load(Ordering::Relaxed)
      }
  }
  ```,
  caption: [The `Slot` trait and its implementation for `i64`.],
) <SlotListing>

=== Batched Transfers and Deferred Commit <BatchedCommit>

The first version of the @spsc rings published the index after every token,
with a release store on every push and pop.
On the Ryzen machine this was barely noticeable,
but on the Raspberry Pi the generated programs were far slower than those of @dcg.
The reason is the memory model of the two architectures.
x86-64 already orders stores with respect to each other @X86TSO,
so a release store compiles to an ordinary store @CppMappings.
AArch64 has a weaker memory model @ARMv8Concurrency,
and a release store compiles to an instruction that orders all preceding memory accesses,
which the core has to pay for on every token.
In addition,
every published index transfers the cache line holding it to the other core.

The current version therefore separates moving tokens from publishing them,
as described in @RingBuffers.
`push_back` and `recv` only advance the private heads,
and the `threads` and `rayon` backends call `commit` on all ports of an actor after `schedule` returns,
which publishes both indices once.
Tokens produced during a call thus become visible as one batch,
and the consumer frees space in batches as well.
This interacts with the counters of @RateAnalysis,
which are read once per call anyway,
so an actor never needs to see its neighbours' progress before the next call.
Tokens and indices now only use relaxed operations per token,
and a single release store per port and call publishes the result,
so the cost of the ordering is paid once per batch instead of once per token.
On the Ryzen machine,
deferring the commit made `balanced` only about 5% faster,
averaged over `threads` and `rayon`,
as expected for an architecture on which release stores are free.
On the Raspberry Pi,
it made `balanced` about 2.3 times faster,
2.6 times for `threads` and 2.0 times for `rayon`.
There,
`threads` needs 10.3 s with a release store per token and 4.0 s with deferred commits,
which turns a large deficit against the 6.0 s of @dcg (@Baseline) into a clear lead.
The `single` backend needs no commit,
since its channels are not shared between threads.

=== Structural Restrictions: Fan-Out and Multiple Producers <StructuralRestrictions>

Two network structures are rejected during generation.
The first is fan-out,
an output port connected to several input ports,
which would have to duplicate every token.
The `crossbeam`-based ports supported it,
but the current output port writes to at most one channel,
and none of the test networks needs it.
The second is an input port fed by several connections.
It breaks the single-producer assumption of the @spsc rings,
so the `threads` and `rayon` backends reject it,
while `single` and `tokio`,
whose channels allow several producers,
accept it.
Both checks name the offending ports,
so the network can be adapted,
for example by inserting an actor that duplicates tokens.

== Execution Backends <ExecutionBackends>

The four backends share the actor code and differ only in how they call the actors' `schedule` methods and,
for `tokio`,
in their channels.
The scheduler is generated at the end of `main`,
after the channels and instances have been created and the initialize actions have run.
The listings in this section show the generated scheduler for ZigBee (@ZigBeeNetwork),
whose six instances are named after their position in the network,
such as `inst_source_inst` and `inst_tx_inst_headerAdd_inst`.

=== Single-Threaded Round Robin

The `single` backend was originally written as the simplest possible backend,
to get generated programs running at all.
Since it needs no synchronisation between actors,
its communication overhead is very low,
and it was kept deliberately for its efficiency.
Dataflow networks are also used in embedded systems,
where power consumption matters as much as speed,
and there the @cpu time spent on a given amount of work is the relevant measure.
On `balanced`,
the parallel backends finish sooner,
but `threads` spends about 3.2 times as much @cpu time as `single`,
`rayon` about 5.4 times and `tokio` about 7.2 times,
spent on synchronisation and,
in `threads` and `rayon`,
on idle threads polling for work.

It calls `schedule` on every instance in a fixed order,
in an endless loop (@SingleListing).
Each call fires its actor until it is blocked or the firing budget is exhausted,
so the loop moves tokens through the network in bursts of up to `FIRE_BUDGET` firings per actor.
No synchronisation and no commit is needed,
and the backend serves as the baseline against which the parallel backends are compared.

#figure(
  ```rust
  loop {
      inst_sink_inst.schedule();
      inst_source_inst.schedule();
      inst_tx_inst_chipMapper_inst.schedule();
      inst_tx_inst_headerAdd_inst.schedule();
      inst_tx_inst_pulseShape_inst.schedule();
      inst_tx_inst_qpskMod_inst.schedule();
  }
  ```,
  caption: [Scheduler of the `single` backend for ZigBee.],
) <SingleListing>

=== Multi-Threaded Round Robin <ThreadsBackend>

The `threads` backend competes directly with @dcg.
It mirrors the architecture of @dcg without a mapping,
so that comparing the two shows how similar Rust and C++ code perform.
A fixed number of operating system threads compete for all actors (@ThreadsListing).
Every instance is moved into a `Mutex`,
and each worker,
spawned in lines 2-3,
loops over all instances in the same order.
`try_lock` skips an instance that another worker currently holds (lines 6 and 12-13).
Otherwise,
the worker runs `schedule` and commits the ports while it holds the lock (lines 7-9),
for the sink of ZigBee its two input ports `done` and `hsp`.
`__idle` remains true only if no instance fired in the whole round (lines 10 and 17),
in which case the worker yields its time slice (lines 19-21).
@dcg has no such step:
its workers loop over the actors without pause.
Yielding matters most where few actors have work,
as in ZigBee,
whose six actors in a chain leave most workers idle.
There,
it reduces the @cpu time of `threads` by about a quarter compared with the same backend without yielding,
and the wall time by a similar amount,
since idle workers leave the cores to the busy ones.
On `balanced`,
where workers rarely find a round without work,
the effect is below 3%.
The number of workers is taken from the environment variable `CRT_THREADS`,
or else from the number of available cores.
The workers are scoped threads @RustStd,
so they can borrow the mutexes from `main` without reference counting.

#figure(
  ```rust
  std::thread::scope(|s| {
      for _ in 0..__threads {
          s.spawn(|| {
              loop {
                  let mut __idle = true;
                  if let Ok(mut __actor) = inst_sink_inst.try_lock() {
                      let __n = __actor.schedule();
                      __actor.port_done.commit();
                      __actor.port_hsp.commit();
                      __idle &= __n == 0;
                  }
                  if let Ok(mut __actor) =
                      inst_source_inst.try_lock()
                  {
                      let __n = __actor.schedule();
                      __actor.port_pl_bits.commit();
                      __idle &= __n == 0;
                  }
                  if __idle {
                      std::thread::yield_now();
                  }
              }
          });
      }
  });
  ```,
  caption: [Scheduler of the `threads` backend for ZigBee,
    shortened to two of its six instances.],
) <ThreadsListing>

=== Bulk-Synchronous Supersteps with Rayon

The `rayon` and `tokio` backends are more experimental,
and try scheduling models that the established Rust libraries suggest.
Rayon is the common choice for data parallelism in Rust,
and its scoped tasks let the borrow checker prove that parallel firings never share an actor,
so the `rayon` backend explores whether this comes at an acceptable cost.

The `rayon` backend runs the network in bulk-synchronous supersteps @BSP (@RayonListing).
Each superstep opens a `rayon::scope` (line 2),
spawns one task per instance that runs `schedule` and commits the ports (lines 3-7 and 8-11),
and waits for all of them at the end of the scope (line 12),
which acts as a barrier between supersteps.
@SuperstepDiagram shows the resulting cycle.

#figure(
  diagram(
    node-stroke: 0.6pt,
    node-corner-radius: 3pt,
    spacing: (4mm, 9mm),
    node((1.5, 0), [Open `rayon::scope`]),
    node((0, 1), [Actor 1: \ `schedule`, `commit`]),
    node((1, 1), [Actor 2: \ `schedule`, `commit`]),
    node((2, 1), [...], stroke: none),
    node((3, 1), [Actor $n$: \ `schedule`, `commit`]),
    node((1.5, 2), [Wait for all tasks], corner-radius: 0pt),
    edge((1.5, 0), (0, 1), "->", [spawn], label-side: right),
    edge((1.5, 0), (1, 1), "->"),
    edge((1.5, 0), (3, 1), "->"),
    edge((0, 1), (1.5, 2), "->"),
    edge((1, 1), (1.5, 2), "->"),
    edge((3, 1), (1.5, 2), "->"),
    edge((1.5, 2), (4.2, 2), "-", [next superstep], label-side: right),
    edge((4.2, 2), (4.2, 0), (1.5, 0), "->"),
  ),
  caption: [One superstep of the `rayon` backend.
    The tasks run in parallel on the thread pool,
    and the next superstep starts only when all of them have finished.],
) <SuperstepDiagram>
The tasks are distributed over the thread pool of Rayon @Rayon,
which by default has one thread per core and balances the tasks by work stealing @WorkStealing.
Each task captures a mutable reference to a different instance,
so the borrow checker proves that no two tasks access the same actor,
and no locks are needed.
The price is the barrier:
a superstep lasts as long as its slowest actor,
and actors with nothing to do still cost a task per superstep.

The firing budget of @FiringLoop determines how this cost is spread.
Since each actor fires at most `FIRE_BUDGET` times per superstep,
the budget sets how much work the barrier and the spawning of tasks are amortised over.
With a budget of 1,
every superstep advances each actor by at most one firing,
which made `balanced` about 80 times slower than with the default budget of 1024.
A large budget,
on the other hand,
lets a busy actor run long after the others have finished,
while their threads wait at the barrier,
and its tokens only reach their consumers in the next superstep.
@BudgetScaling measures this trade-off.

#figure(
  ```rust
  loop {
      rayon::scope(|s| {
          s.spawn(|_| {
              inst_sink_inst.schedule();
              inst_sink_inst.port_done.commit();
              inst_sink_inst.port_hsp.commit();
          });
          s.spawn(|_| {
              inst_source_inst.schedule();
              inst_source_inst.port_pl_bits.commit();
          });
      });
  }
  ```,
  caption: [Superstep loop of the `rayon` backend for ZigBee,
    shortened to two of its six instances.],
) <RayonListing>

=== One Asynchronous Task per Actor

One operating system thread per actor is not feasible for larger networks,
since the cost of switching between hundreds of threads would dominate.
The green threads of an asynchronous runtime switch far more cheaply,
so one task per actor might work out,
and the `tokio` backend was designed mainly with networks of many actors in mind.

The `tokio` backend turns every instance into an asynchronous task on the multi-threaded runtime of Tokio @Tokio,
which `main` spawns into a `JoinSet` and then awaits.
Its channels are bounded `tokio::sync::mpsc` channels that carry whole chunks of tokens.
An output port collects the tokens of a `schedule` call and sends them as one chunk in `flush`,
and an input port appends received chunks to a local buffer.
Since the channel bounds the number of chunks rather than tokens,
a shared counter per channel tracks the tokens in flight,
from which the output port computes its room.

@TokioListing shows the task of `qpskMod`,
the @qpsk modulator of ZigBee.
It first runs `schedule` until nothing fires,
flushing its output after each call (lines 7-13).
Before waiting for input,
it checks whether its output has room for a whole firing,
32 tokens in this case (line 17),
and yields to the runtime and retries if not (lines 18-19),
so a full output is polled rather than awaited.
Once there is room,
it calls `schedule` once more (lines 21-25),
since tokens already buffered at its input may only have been held back by the full output.
If that fires nothing either,
it suspends in `tokio::select!` until a chunk arrives on any of its inputs (lines 26-33),
here only on `chip`,
and appends the chunk to the buffer of the input port (line 29).
An idle actor therefore costs nothing until new tokens arrive,
unlike in the other backends.
When an input channel is closed,
the task notes this (line 30),
and once all inputs are closed and the actor can no longer fire,
its task ends (lines 14-16),
which drops its output channels and closes the inputs of its successors.

The release profile's `panic = "abort"` (@ProjectLayout) particularly benefits this backend.
Tokio wraps every poll of a task in `catch_unwind` @Tokio,
so that a panic inside one task can be reported through its handle instead of taking down the runtime.
With `panic = "abort"`,
a panic ends the process directly,
and the unwinding paths around each poll disappear.
Since a task is polled many times,
once for every chunk it waits for,
this matters most for networks with many actors:
on `wide`,
aborting instead of unwinding made the `tokio` backend about 5% faster,
while `balanced` and the other backends showed no measurable difference.

#figure(
  ```rust
  pub async fn run_qpskMod(
      mut __actor: qpskMod,
      mut rx_chip: Rx<i64>,
  ) {
      let mut open_chip = true;
      loop {
          loop {
              let __n = __actor.schedule();
              __actor.port_symb.flush().await;
              if __n == 0 {
                  break;
              }
          }
          if !open_chip {
              break;
          }
          if !(__actor.port_symb.room() >= (1 * (32)) as usize) {
              tokio::task::yield_now().await;
              continue;
          }
          let __n = __actor.schedule();
          __actor.port_symb.flush().await;
          if __n > 0 {
              continue;
          }
          tokio::select! {
              biased;
              __m = rx_chip.recv(), if open_chip => match __m {
                  Some(__c) => __actor.port_chip.extend(__c),
                  None => open_chip = false,
              },
              else => break,
          }
      }
  }
  ```,
  caption: [Task of the QPSK modulator of ZigBee in the `tokio` backend,
    with the body of `tokio::select!` formatted by hand.],
) <TokioListing>

=== Comparison of the Scheduling Models

@BackendTable summarises the four backends.
The `threads` backend reproduces the scheduling of @dcg,
`rayon` replaces the locks with a barrier,
and `tokio` replaces polling with waiting.
Which of these trade-offs pays off depends on the shape of the network and the number of cores,
which @Evaluation measures.

#figure(
  {
    set par(justify: false)
    table(
      columns: 4,
      stroke: none,
      align: (left, left, left, left),
      column-gutter: 0.6em,
      table.hline(stroke: 0.6pt),
      table.header([Backend], [Actor access], [Channels], [Idle actors]),
      table.hline(stroke: 0.4pt),
      `single`, [one thread], [ring of cells], [polled],
      `threads`, [`Mutex` per actor], [SPSC ring], [polled, yield after idle round],
      `rayon`, [disjoint borrows per superstep], [SPSC ring], [polled every superstep],
      `tokio`, [owned by its task], [chunks over `tokio::sync::mpsc`], [wait for input],
      table.hline(stroke: 0.6pt),
    )
  },
  caption: [Comparison of the execution backends.],
) <BackendTable>

== Properties of the Generated Code <GeneratedCodeProperties>

=== Confinement of Unsafe Code to the Native Interface <UnsafeConfinement>

The generated code contains `unsafe` in exactly two places:
the native interface of @NativeFunctions,
with one `unsafe extern "C"` block and one `unsafe` call per wrapper,
and the global options pointer of the @ORCC compatibility layer (@OrccCompat).
Actors,
channels and schedulers are entirely safe code,
in all four backends and with or without typestate encoding.
A network without native code thus contains no `unsafe` at all,
and for ZigBee,
`unsafe` appears on eight lines,
all of them at the boundary to C.
The standard library,
Rayon and Tokio contain `unsafe` internally,
but they are widely used and outside the responsibility of the generator.

=== Data-Race Freedom <DataRaceFreedom>

Since the generated Rust code is safe,
the compiler guarantees that it is free of data races (@Rust).
This holds for every generated program individually,
regardless of whether the generator itself is correct:
a defect that let two threads reach the same mutable state without synchronisation would make the generated project fail to compile.
The backends rely on three mechanisms for this:
the `Mutex` per actor in the `threads` backend,
disjoint mutable borrows in the `rayon` backend,
and ownership of each actor by its task in the `tokio` backend.
The channels shared between threads are built from atomics and,
for types without an atomic counterpart,
mutexes (@ChannelsAndPorts).
The guarantee ends at the native interface.
The native code of ZigBee,
for example,
keeps its file handles in global variables,
and whether it may be called from several threads is up to its authors.
The single write to the options pointer of the @ORCC layer happens before any thread is started,
so it cannot race with the reads of the native code.
As discussed in @Rust,
data-race freedom does not imply determinism:
which action fires can still depend on the timing of the threads,
as described in @CalActionSelection.

=== Progress, Blocking and Termination <Termination>

No generated operation blocks a thread.
Ports never wait,
since `push_back` always succeeds and actors only fire when their inputs are available.
The `threads` and `rayon` backends poll their actors,
and the `tokio` backend waits only when an actor cannot fire.
Since channels are bounded,
a network can still deadlock artificially when a cycle of full channels prevents every actor from firing,
which Rust does not prevent (@Rust).
None of the test networks contains a cycle.

@cal itself does not define when a network ends,
so `crt` had to choose a mechanism.
Lingua Franca distinguishes four ways in which a program can terminate @LFTermination,
and all four were considered as candidates:

- *Timeout.*
  The program ends after a fixed time.
  Since dataflow networks have no notion of logical time,
  this could only be wall-clock time,
  so the amount of work done would depend on the speed of the machine,
  which rules it out for comparing implementations on equal work.
- *Starvation.*
  The program ends when no event is left to process,
  for a dataflow network when no actor can fire and no token is in flight.
  The first versions of `crt` implemented this:
  the `single` and `rayon` backends stopped after a round in which nothing fired,
  and the `tokio` backend kept a shared count of idle actors and chunks in flight and cancelled all tasks once it reached quiescence.
  However,
  networks with an internal feedback loop,
  such as recursive filters,
  keep tokens circulating and never become quiescent,
  so they never stopped,
  and the logic was removed again.
- *Stop request.*
  A reaction asks the runtime to stop,
  which in Lingua Franca completes the current step and runs the shutdown reactions.
  The closest equivalent in `crt` is a native function that calls `exit`,
  which is abrupt rather than graceful,
  since tokens still in flight are lost.
- *External signal.*
  The program is interrupted from outside,
  for example with Control-C.
  This always works and is how networks without any of the other mechanisms are stopped,
  such as those of the build checks.

The current version relies on stop requests in the form of native `exit` calls,
which is also how the programs generated by @dcg end,
so both generators terminate the test networks the same way.
If native functions were written in Rust (@NativeFunctions),
a graceful stop request would become possible:
a built-in procedure that the generator recognises could set a flag that makes the schedulers finish their current round,
commit their ports and return from `main`,
so that all actors are dropped normally.
Calling `std::process::exit` would not suffice,
since it ends the process without running any destructors @RustStd.
The `single`,
`threads` and `rayon` schedulers run until native code calls `exit`.
In the generated test networks,
a sink does so after its last token.
In ZigBee,
the sink does so once it has received the end-of-packet flag of the last packet,
provided the source has exhausted its input file.
Since the flag arrives on a channel of its own,
the sink can end the process before the last samples of that packet have arrived (@Correctness).
The `tokio` backend additionally ends by a form of starvation:
the closing of channels propagates from the sources to the sinks,
so a network whose sources stop terminates once all tasks have ended.
