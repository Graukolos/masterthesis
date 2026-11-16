#import "@preview/fletcher:0.5.8": diagram, edge, node
#import "assets/variables.typ": title, author, examiner-a, examiner-b
#import "assets/slides-theme.typ": *
#import "assets/results.typ" as res
#import "assets/slide-plots.typ": speedup-vs-dcg, threads-vs-dcg-table

#show: slides.with(
  title: title,
  short-title: [Rust Code Synthesis from Dataflow Models],
  subtitle: [Master's Thesis Kolloquium],
  author: author,
  supervisors: (examiner-a, examiner-b),
  institute: [RPTU University Kaiserslautern-Landau],
  date: datetime.today(),
  logo: image("latex/BachelorMasterThesis/RPTU-Logo-RGB.pdf", width: 4.5cm),
)

#let fig-text = text.with(size: 12pt)

= Motivation

== Dataflow Models

#cols(
  columns: (1.1fr, 1fr),
  [
    - Program = network of *actors*
    - Actors communicate through *FIFO channels* @Kahn @DataflowProcessNetworks
    - Actors contain atomic operations called *actions*
    - Parallelism is explicit
    - Used in signal processing, multimedia, embedded systems @SynchronousDataflow @Orcc
  ],
  align(horizon + center, fig-text(size: 20pt, diagram(
    node-stroke: 1.5pt + accent,
    node-corner-radius: 4pt,
    node-inset: 12pt,
    spacing: (22mm, 16mm),
    node((0, 1), [Source]),
    node((1, 0), [A]),
    node((1, 2), [B]),
    node((2, 1), [Sink]),
    edge((0, 1), (1, 0), "-|>"),
    edge((0, 1), (1, 2), "-|>"),
    edge((1, 0), (2, 1), "-|>"),
    edge((1, 2), (2, 1), "-|>"),
  ))),
)

== How to Execute a Dataflow Model?

#let option(ok, name, reason) = {
  let color = if ok { accent } else { muted }
  (
    text(fill: color, weight: "bold", if ok [✓] else [✗]),
    text(fill: color, weight: "bold", name),
    text(fill: color, reason),
  )
}

#v(1fr)
#grid(
  columns: (auto, auto, 1fr),
  column-gutter: 1em,
  row-gutter: 1.1em,
  align: left + horizon,
  ..option(false, [Dataflow processor], [not generally available]),
  ..option(false, [Emulation/Interpretation], [slow, runtime overhead per execution @OpenDF]),
  ..option(false, [Dedicated compiler], [high effort, one backend per target ISA]),
  ..option(true, [Transpilation], [reuse mature compilers of C, C++, ... @Orcc @Streamblocks @Cal2Many]),
)
#v(1fr)

== Why Rust as a Target?

#cols(
  [
    *Today:* Orcc @Orcc, StreamBlocks @Streamblocks, DCG @DCG emit C or C++
    - C/C++ well known for their high performance
    - Data-race and memory corruption freedom rests on the generator alone
  ],
  [
    *Rust:*
    - Performance comparable to C and C++ @RustvsC @EnergyEfficiency
    - More expressive type system
    - Memory and thread safety checked by the compiler @RustBook @RustBelt
    - A racy generated program *does not compile*
  ],
)

#v(1fr)
#highlight-box(title: [Research Question])[
  Can Rust's safety guarantees be had without giving up the performance of generated C++ code?
]
/*
= Background

== CAL Actor Language

#cols(
  columns: (1.4fr, 1fr),
  [
    #show raw.where(block: true): set text(size: 0.8em)
    ```cal
    actor foo()
        uint in_port_1, uint in_port_2
        ==> uint out_port_1, uint out_port_2 :

        uint local_variable_1;
        uint local_variable_2;

        action_1: action in_port_1:[x]
                         ==> out_port_1:[y]
        do
            y := x + 1;
        end

        action_2: action in_port2:[x] ==>
        guard x < 42
        ...

        schedule fsm state_1 :
            state_1 (action_1) --> state_2;
            state_2 (action_2, action_1)  --> state_2;
        end
        priority action_2 > action_1; end
    end
    ```
  ],
  [
    - Actors with typed ports and private state @CALReport @RVC-CAL
    - *Actions* with input patterns, guards and bodies
    - *FSM schedules* and *priorities* select the action
  ],
)
*/
= Implementation

== `crt`: The CAL to Rust Transpiler

#let cpp-style = (fill: white, stroke: (paint: muted, thickness: 1pt, dash: "dashed"))
#let rust-style = (fill: accent.lighten(80%), stroke: 1pt + accent)
#let swatch(style) = box(width: 1em, height: 1em, radius: 2pt, ..style, baseline: 0.15em)

#v(1fr)
#align(center, fig-text(size: 17pt, diagram(
  node-stroke: 1pt + accent,
  node-corner-radius: 4pt,
  node-inset: 10pt,
  spacing: (20mm, 16mm),
  edge-stroke: 1pt + accent,
  node((0, 0), [XDF network, \ CAL sources], stroke: none),
  node((1, 0), [Lexer, parser \ of DCG @DCG], ..cpp-style),
  node((2, 0), [Rust syntax tree], ..rust-style),
  node((2, 1), [Code generator], ..rust-style),
  node((1, 1), [Parse-back, \ formatting], ..rust-style),
  node((0, 1), [Cargo project], stroke: none),
  edge((0, 0), (1, 0), "-|>"),
  edge((1, 0), (2, 0), "-|>", [`cxx` @Cxx], label-side: left),
  edge((2, 0), (2, 1), "-|>"),
  edge((2, 1), (1, 1), "-|>"),
  edge((1, 1), (0, 1), "-|>"),
)))
#v(0.4em)
#align(center, text(size: 0.75em, fill: muted)[
  #swatch(cpp-style) C++, reused from DCG #h(2em) #swatch(rust-style) Rust
])
#v(1fr)

- Four execution backends, selected by a command line option
- Optional *typestate* encoding of FSM schedules

== Mapping CAL onto Rust

#let mapping(..rows) = table(
  columns: (auto, auto, auto),
  align: (right + horizon, center + horizon, left + horizon),
  stroke: none,
  inset: (x: 12pt, y: 7pt),
  fill: (_, y) => if y > 0 and calc.even(y) { accent.lighten(94%) },
  table.header(
    text(fill: accent, weight: "bold")[CAL],
    [],
    text(fill: accent, weight: "bold")[Rust],
  ),
  table.hline(stroke: 1pt + accent),
  ..rows.pos().map(((cal, rust)) => (cal, text(fill: accent)[→], rust)).flatten(),
)

#v(1fr)
#align(center, text(size: 0.95em, mapping(
  ([Actor], [`struct` with `schedule` function]),
  ([Local variable], [struct field]),
  ([Channel], [queue chosen by execution backend]),
  ([Action], [block in `schedule`]),
  ([Guard], [condition in `schedule`]),
  ([Priority], [order of the checks]),
  ([FSM schedule], [`enum` field or typestate]),
)))
#v(1fr)

== Typestate FSMs

#cols(
  [
    *State field* (default)
    #show raw.where(block: true): set text(size: 0.95em)
    ```rust
    struct foo {
      state: State,
      local_variable_1: i64,
      ...
    }

    match self.state {
      State::state_1 => {
        ...
        self.state = State::state_2;
      }
      ...
    }
    ```
    - Bodies can write `state`
    - Transitions not type-checked
  ],
  [
    *Typestate* (`--typestate`) @Typestate1986 @RustTypestates
    #show raw.where(block: true): set text(size: 0.95em)
    ```rust
    struct state_1;
    struct foo<'a, S> {
      d: &'a mut Data,
      _s: PhantomData<S>,
    }

    impl<'a> foo<'a, state_1> {
      fn step(self) -> Next<'a> {
        ...
        Next::state_2(self.into_state())
      }
    }
    ```
    - `step` exists only in its state
    - Bodies cannot touch the state
  ],
)

#v(1fr)
#text(size: 0.7em, fill: muted)[Simplified names. The view borrows the actor's data, so a transition moves only a reference.]

== Four Execution Backends

#v(1fr)
#align(center, text(size: 0.85em, table(
  columns: 5,
  stroke: none,
  align: left + horizon,
  inset: (x: 8pt, y: 8pt),
  table.hline(stroke: 0.8pt),
  table.header([*Backend*], [*Idea*], [*Actor access*], [*Channels*], [*Idle actors*]),
  table.hline(stroke: 0.4pt),
  `single`, [single-threaded \ round-robin], [one thread], [ring of cells], [polled],
  `threads`, [multi-threaded \ round-robin], [`Mutex` per actor], [SPSC ring], [polled, yield],
  [`rayon` @Rayon], [supersteps over \ all actors @BSP], [disjoint borrows \ per superstep], [SPSC ring], [polled every \ superstep],
  [`tokio` @Tokio], [one task \ per actor], [owned by its task], [`tokio` mpsc], [wait for input],
  table.hline(stroke: 0.8pt),
)))
#v(1fr)
- Same actor code and port interface for all backends
- `threads` reproduces the scheduling of DCG

== Channels

Same port interface for all actor code, channel implementation *per backend*:

#let chan-card(backends, body) = block(
  width: 100%,
  height: 100%,
  inset: 10pt,
  radius: 3pt,
  stroke: 1pt + accent,
  {
    text(fill: accent, weight: "bold", raw(backends))
    parbreak()
    set text(size: 0.8em)
    body
  },
)

#block(height: 3.2cm, grid(
  columns: (1fr, 1.3fr, 1fr),
  column-gutter: 0.8em,
  chan-card("single")[Ring of `Cell`s, \ no synchronisation],
  chan-card("threads, rayon")[Lock-free SPSC ring, \ atomics only, no `unsafe`],
  chan-card("tokio")[Chunks of tokens over \ `tokio::sync::mpsc`],
))

#v(0.5em)
*SPSC ring*
- Lock-free with one producer and one consumer @LamportQueue @MCRingBuffer
- Indices published *once per `schedule` call*, not per token
- Per-token release stores made crt on the Raspberry Pi far slower than DCG @ARMv8Concurrency

= Evaluation

== Setup

#cols(
  [
    *Machines*
    - AMD Ryzen 7 5700G \ 8 cores, 16 threads
    - Raspberry Pi 4 \ 4 × Cortex-A72

    *Baseline:* DCG (C++)
  ],
  [
    *Networks*
    #set text(size: 0.85em)
    #table(
      columns: 4,
      stroke: none,
      align: (left, right, right, right),
      table.hline(stroke: 0.8pt),
      table.header([], [Actors], [Depth], [Width]),
      table.hline(stroke: 0.4pt),
      `balanced`, [100], [38], [8],
      `wide`, [200], [11], [24],
      `pipeline`, [100], [71], [4],
      `zigbee`, [6], [6], [1],
      table.hline(stroke: 0.8pt),
    )
    - First three generated by DPN\_Generator @DPNGenerator
    - `zigbee`: hand-written, IO-bound @OrcApps
  ],
)

== Baseline: Speedup over DCG

#align(center, fig-text(size: 14pt, grid(
  columns: 2,
  column-gutter: 1.5em,
  speedup-vs-dcg("ryzen", [Ryzen 7 5700G (16 CPUs)], width: 9cm, height: 7.5cm, legend: false),
  speedup-vs-dcg("rpi", [Raspberry Pi 4 (4 cores)], width: 9cm, height: 7.5cm),
)))

#v(1fr)
Default FIFO capacity and firing budget, all cores.

== `threads` vs. DCG

#align(center, box(width: 80%, threads-vs-dcg-table()))

#v(1fr)
- Faster on every generated network, on both machines
- Channels cost about the same in both (profiles differ by < 1%)
- DCG spends about 1.6× as many samples inside the actors

== Core Scaling: `balanced`

#align(center, fig-text(size: 14pt, res.pair-plot(
  "core-scaling",
  network: "balanced",
  ticks: (ryzen: (1, 4, 8, 12, 16)),
  width: 9cm,
  height: 7cm,
)))

== Typestate Is Free

- 32 pairs with and without `--typestate`:
  - None differ by more than *6.4%*
  - 23 within one standard deviation

= Conclusion

== Summary

- `crt` translates CAL into self-contained Cargo projects
- Generated code is safe Rust: no data races, `unsafe` only at the C boundary
- `threads` is *1.14× to 1.70×* faster than DCG on the generated networks
- Typestate encoding costs nothing measurable
- Cost of Rust lies in *generator design effort*, not run time

#v(1fr)
#highlight-box(title: [Result])[
  Rust's guarantees need not be paid for in throughput, if the generator is designed around ownership from the start.
]

== Limitations and Future Work

#cols(
  [
    *Limitations*
    - We only support DCG's CAL subset
      => Comparison only with DCG
    - GCC vs. LLVM back end in Evaluation
  ],
  [
    *Future Work*
    - Performance improvements
      - Native functions in Rust
      - Actor merging
    - Energy efficiency
      - Sleeping instead of yielding
    - New features
      - Graceful termination
      - GPU and `no_std` embedded backends
  ],
)

#focus[Thank you! \ Questions?]

#references(bibliography("assets/references.bib"))

#appendix()

== Wall Time: Ryzen

#align(center, fig-text(size: 14pt, res.baseline-table(res.run("baseline", "ryzen"))))

#v(1fr)
#text(size: 0.7em, fill: muted)[Wall time in ms, all 16 CPUs, default capacity and budget.]

== Wall Time: Raspberry Pi

#align(center, fig-text(size: 14pt, res.baseline-table(res.run("baseline", "rpi"))))

#v(1fr)
#text(size: 0.7em, fill: muted)[Wall time in ms, all 4 cores, default capacity and budget.]

== Flame Graph: DCG on `balanced`

#align(center, image("assets/figures/flamegraph-dcg-balanced.svg", width: 100%))

#v(1fr)
#text(size: 0.7em, fill: muted)[Flame graphs @Flamegraph recorded with `cargo-flamegraph` @CargoFlamegraph]

== Flame Graph: `crt` `threads` on `balanced`

#align(center, image("assets/figures/flamegraph-crt-balanced.svg", width: 100%, height: 85%, fit: "contain"))

== Core Scaling: `zigbee`

#align(center, fig-text(size: 14pt, res.pair-plot(
  "core-scaling",
  network: "zigbee",
  ticks: (ryzen: (1, 4, 8, 12, 16)),
  width: 9cm,
  height: 7cm,
)))