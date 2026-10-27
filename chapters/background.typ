#import "@preview/fletcher:0.5.8": diagram, edge, node
#import "@preview/cetz:0.3.4"

= Background <Background>

This chapter introduces the three foundations the rest of the thesis builds on.
@DPN describes dataflow process networks,
the model of computation behind @cal,
and the conditions under which their results are independent of the schedule.
@CAL presents the @cal actor language in which the input networks are written,
with emphasis on the constructs that decide when an actor fires.
@Rust covers the properties of Rust that make it a promising target for dataflow synthesis,
and the limits of the guarantees it provides.

== Dataflow Process Networks <DPN>

The model of computation underlying this thesis goes back to Kahn @Kahn.
A Kahn process network consists of concurrent sequential processes,
which communicate exclusively through unbounded @fifo channels.
Writes never block,
while a read from an empty channel suspends the process until a token arrives,
so a process cannot test a channel for the absence of data.
Under this restriction,
the sequence of tokens on every channel is determined by the network and its inputs alone,
independent of the order in which the processes are scheduled @Kahn.
Lee and Parks @DataflowProcessNetworks describe _dataflow process networks_ as the special case in which each process is a sequence of indivisible _firings_ of an _actor_.
A firing consumes tokens from the inputs of the actor and produces tokens on its outputs,
and _firing rules_ specify which tokens must be present for the actor to fire.

The subclasses of this model differ in how much of the firing behaviour is known before execution.
In _static_ dataflow,
of which @sdf @SynchronousDataflow is the best known example,
every actor consumes and produces a fixed number of tokens on each port in every firing.
From these rates,
a compiler can construct a periodic schedule,
compute the capacity every channel needs,
and prove the absence of deadlocks,
so no scheduling decisions remain for run time @SynchronousDataflow.
In _dynamic_ dataflow,
the number of tokens a firing consumes and produces may depend on the values of the tokens and on the state of the actor.
This makes the model Turing complete @Turing,
so whether a network deadlocks or runs in bounded memory is undecidable in general,
and scheduling has to happen at run time.
@cal describes dynamic dataflow,
since guards, action priorities and @fsm schedules make the firing behaviour depend on the data (@CAL).

Kahn's determinacy does not carry over to dataflow process networks unconditionally.
Lee and Parks show that it holds if the firing rules of every actor are _sequential_,
meaning that they can be tested by blocking reads in an order fixed in advance @DataflowProcessNetworks.
A nondeterministic merge,
which forwards a token from whichever of two inputs has one,
is the standard counterexample:
a blocking read on either input may wait forever while tokens are queued on the other,
and which input is served depends on the order in which tokens arrive @DataflowProcessNetworks.
For a determinate network,
all execution backends of @ExecutionBackends must produce the same token streams,
however differently they interleave the firings.
@cal, however, does not enforce sequential firing rules @CALReport @ActorClassification.
Action priorities and guards can make the choice of action depend on whether a token is present at the moment the actor is tested (@CalActionSelection),
and functions declared `@native` are implemented in C (@NativeFunctions),
where they can read clocks, perform @io or share global state outside the channels.
A network using either may legitimately produce different results under different backends,
or from one run to the next.

== The CAL Actor Language <CAL>

@cal @CALReport @CALTradeoff was designed as a language for writing dataflow actors,
independent of the model of computation that eventually executes them.
The networks in this thesis are written in RVC-CAL,
the subset of @cal that @mpeg standardised as part of @rvc,
where codecs are described as networks of actors drawn from a common library @RVC-CAL @RVCStandard.
RVC-CAL requires every variable and port to have an explicit type with a fixed bit width,
and omits features of full @cal that are hard to map onto C or hardware,
such as first-class functions @RVCStandard.
The remainder of this thesis refers to RVC-CAL simply as @cal.

=== Running Example: The ZigBee Transmitter <ZigBee>

The examples in this and the following chapters are taken from a single network,
the ZigBee transmitter of the @ORCC applications repository @OrcApps.
It implements the baseband transmitter of IEEE 802.15.4,
the physical layer underneath ZigBee,
and turns a stream of payload octets into the samples of the modulated signal.
@ZigBeeNetwork shows its six actors,
which form a chain with one side channel.

#figure(
  kind: image,
  cetz.canvas({
    import cetz.draw: *
    let actor(x0, x1, yc, name) = {
      rect((x0, yc - 0.4), (x1, yc + 0.4), radius: 0.08, stroke: 0.6pt)
      content(((x0 + x1) / 2, yc), text(size: 0.9em, raw(name)))
    }
    let label(pos, anchor, name) = content(
      pos,
      anchor: anchor,
      padding: 0.06,
      text(size: 0.75em, raw(name)),
    )
    let conn(a, b, gap: 0.07) = {
      let dx = b.at(0) - a.at(0)
      let dy = b.at(1) - a.at(1)
      let len = calc.sqrt(dx * dx + dy * dy)
      let tip = (b.at(0) - dx / len * gap, b.at(1) - dy / len * gap)
      line(a, tip, stroke: 0.6pt, mark: (end: ">", fill: black, scale: 0.6))
    }
    let port(p) = rect(
      (p.at(0) - 0.06, p.at(1) - 0.06),
      (p.at(0) + 0.06, p.at(1) + 0.06),
      fill: black,
      stroke: none,
    )
    let net-port(p) = rect(
      (p.at(0) - 0.08, p.at(1) - 0.08),
      (p.at(0) + 0.08, p.at(1) + 0.08),
      fill: white,
      stroke: 0.6pt,
    )

    rect(
      (2.9, -0.2),
      (10.0, 3.4),
      radius: 0.12,
      stroke: (paint: gray, thickness: 0.6pt, dash: "dashed"),
    )
    content((2.9, 3.45), anchor: "south-west", text(size: 0.8em, fill: luma(90), raw("ZigBee_tx")))

    actor(0, 1.4, 2.6, "source")
    actor(3.6, 5.8, 2.6, "headerAdd")
    actor(7.0, 9.2, 2.6, "chipMapper")
    actor(7.0, 9.2, 0.6, "qpskMod")
    actor(3.6, 5.8, 0.6, "pulseShape")
    actor(0, 1.4, 0.6, "sink")

    conn((1.4, 2.6), (2.9, 2.6), gap: 0.09)
    conn((2.9, 2.6), (3.6, 2.6))
    conn((5.8, 2.6), (7.0, 2.6))
    conn((8.1, 2.2), (8.1, 1.0))
    conn((4.7, 2.2), (4.7, 1.0))
    conn((7.0, 0.6), (5.8, 0.6))
    conn((3.6, 0.8), (2.9, 0.8), gap: 0.09)
    conn((2.9, 0.8), (1.4, 0.8))
    conn((3.6, 0.4), (2.9, 0.4), gap: 0.09)
    conn((2.9, 0.4), (1.4, 0.4))

    label((2.15, 2.6), "south", "pl_bits")
    label((6.4, 2.6), "south", "data")
    label((8.1, 1.6), "west", "chip")
    label((4.7, 1.6), "west", "len")
    label((6.4, 0.6), "south", "symb")
    label((2.15, 0.8), "south", "hsp")
    label((2.15, 0.4), "north", "done")

    for p in (
      (1.4, 2.6),
      (3.6, 2.6),
      (5.8, 2.6),
      (7.0, 2.6),
      (8.1, 2.2),
      (8.1, 1.0),
      (4.7, 2.2),
      (4.7, 1.0),
      (7.0, 0.6),
      (5.8, 0.6),
      (3.6, 0.8),
      (3.6, 0.4),
      (1.4, 0.8),
      (1.4, 0.4),
    ) {
      port(p)
    }
    for p in ((2.9, 2.6), (2.9, 0.8), (2.9, 0.4)) {
      net-port(p)
    }
  }),
  caption: [The ZigBee transmitter.
    Filled squares are the ports of the actors,
    hollow squares the ports of the subnetwork `ZigBee_tx` (dashed),
    which the top-level network instantiates between `source` and `sink`.
    Every channel connects two ports of the same name.],
) <ZigBeeNetwork>

The input file holds a sequence of frames,
each given as its payload length followed by the payload octets.
`source` reads them through native C functions and emits the length and then the octets on `pl_bits`.
`headerAdd` prepends the synchronisation header,
four zero octets and the start-of-frame delimiter 167,
followed by the frame length,
and then forwards the payload.
It also sends the total number of octets on `len` past the middle of the chain.
`chipMapper` splits every octet into two four-bit symbols and replaces each with one of sixteen 32-chip spreading sequences,
emitted as one 32-bit token,
and `qpskMod` turns every chip of such a token into a symbol of value $127$ or $-128$.
`pulseShape` shapes each pair of symbols with a half-sine pulse into 16 output samples.
Since it knows the length of the frame from `len`,
it ends every frame with a short tail and a token on `done`.
`sink` writes every sample to an output file,
again through native code,
and ends the program once the last frame is complete.

The rates grow along the chain:
a single payload octet becomes two chip tokens,
64 symbols and finally 512 samples.
ZigBee thus combines actors with fixed rates,
such as `chipMapper`,
with actors whose behaviour depends on the data,
such as `headerAdd`,
whose @fsm schedule is described below.
@Evaluation uses it under the name `zigbee` as the only hand-written test network.

=== Actors, Ports and Tokens

The examples in this section are taken from the actor `headerAdd` of ZigBee.
The actor head in @HeaderAddListing declares its parameters in parentheses,
none in this case,
followed by the typed input ports,
the arrow `==>`,
and the typed output ports.
Ports are the only interface of an actor:
tokens arrive through its input ports and leave through its output ports.
The declarations after the colon are state variables and constants,
which are private to the actor and persist from one firing to the next.
Types and constants can also be imported from _units_,
here the constants that give the bit widths of the ports.

#figure(
  ```cal
  import common_tx.constants.*;

  actor headerAdd()
      uint(size=PL_DATA_SZ) pl_bits
      ==>
      uint(size=DATA_SZ) data, uint(size=PAYLOAD_LEN_SZ) len
  :
      uint(size=PAYLOAD_LEN_SZ) octet_count;
      uint(size=PAYLOAD_LEN_SZ) octet_index;
      int HEADER_LEN = 5;
      List(type: int(size=DATA_SZ), size=HEADER_LEN) Header =
          [0, 0, 0, 0, 167];
      ...
  end
  ```,
  caption: [Head and declarations of the actor `headerAdd` of ZigBee.],
) <HeaderAddListing>

=== Actions: Input Patterns, Guards and Bodies

The behaviour of an actor is given by its _actions_,
each of which describes one kind of firing.
An input pattern such as `pl_bits:[bits_in]` in `get_data_len` (@ActionsListing) names the tokens the action consumes from a port,
and binds them to variables.
An output expression such as `len:[octet_count]` gives the tokens the action produces.
The number of tokens an action consumes and produces is fixed by its patterns,
but an actor with several actions can vary its rates from firing to firing,
which makes @cal a dynamic dataflow language in the sense of @DPN.
An optional _guard_ is a Boolean expression over the state variables and the input tokens,
and the action may only fire if it holds.
The body between `do` and `end` updates the state,
and may declare local variables after `var`.

#figure(
  ```cal
  get_data_len: action pl_bits:[bits_in] ==> len:[octet_count]
  do
      octet_index := 0;
      octet_count := bits_in + HEADER_LEN + 1;
  end

  send_header: action ==> data:[data_out]
  guard octet_index < HEADER_LEN
  var uint(size=DATA_SZ) data_out
  do
      data_out := Header[octet_index];
      octet_index := octet_index + 1;
  end
  ```,
  caption: [Two actions of `headerAdd`.
    `send_header` may only fire while its guard holds.],
) <ActionsListing>

A special `initialize` action fires once before any other action and consumes no input,
which `headerAdd` uses to reset `octet_count` (@InitializeListing).

#figure(
  ```cal
  initialize ==>
  do
      octet_count := 0;
  end
  ```,
  caption: [The `initialize` action of `headerAdd`.],
) <InitializeListing>

=== Action Selection: Priorities and FSM Schedules <CalActionSelection>

Several actions of an actor can be enabled at the same time.
@cal offers two constructs to decide between them.
An @fsm schedule restricts which actions may fire in each state,
and names the state the actor moves to after each firing.
In @ScheduleListing,
`headerAdd` waits in `s_idle` for the length of the next frame,
then emits the header in `s_header`,
and finally forwards the payload in `s_payload`.
Priorities order actions that are enabled simultaneously.
In `s_header`,
the unguarded `send_length` is enabled as well as long as the guard of `send_header` holds,
and the priority ensures that the header is complete before the length follows.
Among actions that no priority orders,
@cal leaves the choice open to the implementation @CALReport.

#figure(
  ```cal
  schedule fsm s_idle :
      s_idle    (get_data_len)       --> s_header;
      s_header  (send_header)        --> s_header;
      s_header  (send_length)        --> s_payload;
      s_payload (send_payload_octet) --> s_payload;
      s_payload (done)               --> s_idle;
  end

  priority
      send_header > send_length;
      send_payload_octet > done;
  end
  ```,
  caption: [FSM schedule and priorities of `headerAdd`.],
) <ScheduleListing>

#figure(
  diagram(
    node-stroke: 0.6pt,
    node-corner-radius: 3pt,
    spacing: (8mm, 7mm),
    node((0, 0), [Select actions of current FSM state]),
    edge("->"),
    node((0, 1), [Next action in priority order]),
    edge("->", [none left], label-side: right),
    node((-1.6, 1), [Actor not enabled]),
    edge((0, 1), (0, 2), "->"),
    node((0, 2), [Enough tokens on inputs?], corner-radius: 0pt),
    edge("->", [yes], label-side: left),
    node((0, 3), [Enough room on outputs?], corner-radius: 0pt),
    edge("->", [yes], label-side: left),
    node((0, 4), [Guard holds?], corner-radius: 0pt),
    edge("->", [yes], label-side: left),
    node((0, 5), [Fire action, take FSM transition]),
    edge((0, 2), (1.2, 2), "-", [no], label-side: left),
    edge((0, 3), (1.2, 3), "-", [no], label-side: left),
    edge((0, 4), (1.2, 4), "-", [no], label-side: left),
    edge((1.2, 4), (1.2, 1), (0, 1), "->"),
  ),
  caption: [Selection of the next action to fire.],
) <SelectionTree>

@SelectionTree shows how an implementation,
including the one in this thesis,
typically combines these constructs to select the next firing @Orcc.
The @fsm state determines the candidate actions,
which are tested in an order consistent with the priorities.
The first candidate that finds enough tokens on its inputs,
enough room on its outputs,
and a guard that holds is fired.
The check for room on the outputs is not part of the language,
but a consequence of bounded channels.
Because a lower priority action fires whenever a higher priority one lacks input tokens,
the outcome can depend on when tokens arrive,
which is the source of nondeterminism discussed in @DPN.

=== Network Definition

Actors are instantiated and connected in networks,
which @rvc describes in the @xdf @RVCStandard.
Each `Instance` element creates an instance of an actor class,
identified by its package and name,
and can assign values to its parameters.
Each `Connection` element creates a @fifo channel from an output port to an input port.
An empty `src` or `dst` attribute refers to a port of the network itself,
which allows networks to be instantiated inside other networks like actors.
@XdfListing shows the start of the subnetwork `ZigBee_tx`,
the dashed box in @ZigBeeNetwork.

#figure(
  ```xml
  <XDF name="ZigBee_tx">
      <Port kind="Input" name="pl_bits">...</Port>
      <Instance id="headerAdd_inst">
          <Class name="common_tx.headerAdd"/>
      </Instance>
      <Instance id="chipMapper_inst">
          <Class name="common_tx.chipMapper"/>
      </Instance>
      <Connection src="" src-port="pl_bits"
                  dst="headerAdd_inst" dst-port="pl_bits"/>
      <Connection src="headerAdd_inst" src-port="data"
                  dst="chipMapper_inst" dst-port="data"/>
      ...
  </XDF>
  ```,
  caption: [Excerpt of the XDF network of the subnetwork `ZigBee_tx`.],
) <XdfListing>

== Rust <Rust>

Rust is a systems programming language that aims at the performance and low-level control of C and C++,
but rules out the memory errors and data races these languages permit,
without relying on a garbage collector @RustBook.
It achieves this mostly at compile time,
through an ownership model that is enforced by the type system.
This section covers the parts of the language that make it attractive as a target for dataflow synthesis.

=== Memory Safety

Rust defines memory safety as the absence of _undefined behaviour_.
The Rust Reference lists the behaviour that is undefined,
among it data races,
accesses through dangling or misaligned pointers,
violations of the aliasing rules,
and the creation of invalid values such as a `bool` that is neither `true` nor `false` @RustReference.
The central promise of the language is that code written in its safe subset cannot cause any of these.

The compiler enforces this through _ownership_ and _borrowing_ @RustBook.
Every value has exactly one owner,
and the value is freed when its owner goes out of scope.
Other code can access a value through references,
either through any number of shared references `&T` or through exactly one mutable reference `&mut T`,
but never both at the same time.
The borrow checker additionally ensures that no reference outlives the value it points to.
The code in @BorrowListing is therefore rejected:
`push` may reallocate the vector,
which would leave `first` dangling.

#figure(
  ```rust
  let mut tokens = vec![1, 2, 3];
  let first = &tokens[0];
  tokens.push(4); // error[E0502]: cannot borrow `tokens` as mutable
  println!("{first}");
  ```,
  caption: [Code rejected by the borrow checker,
    since `push` may reallocate the vector that `first` points into.],
) <BorrowListing>

Some code cannot be expressed within these rules,
such as calls into C or data structures that manage raw memory.
Rust allows such code inside `unsafe` blocks,
where the programmer rather than the compiler is responsible for upholding the rules.
The idiomatic use of `unsafe` is to hide it behind a safe interface,
as the standard library does for types such as `Vec` and `Mutex` @Rustonomicon @UnsafeRust.
RustBelt proved for several of these abstractions,
among them `Rc`, `Cell` and `Mutex`,
that they are sound,
that is, that no safe code using them can cause undefined behaviour @RustBelt.
In the code generated in this thesis,
`unsafe` is confined to the calls of native C functions (@NativeFunctions).

Not every bug counts as a violation of memory safety.
Memory leaks,
deadlocks and integer overflow are explicitly not considered undefined behaviour @RustReference.
Leaking memory is even possible in safe code,
either through the standard library function `mem::forget` or through a cycle of reference-counted pointers @RustStd @RustBook.
For this thesis,
this means that the artificial deadlocks of bounded dataflow networks are not prevented by the language.

=== "Fearless Concurrency"

A data race occurs when two threads access the same memory location concurrently,
at least one of them writes,
and the accesses are not synchronised @Rustonomicon.
Rust rules out data races in safe code,
which its documentation calls _fearless concurrency_ @RustBook.
Two marker traits carry this guarantee.
A type is `Send` if ownership of a value can be transferred to another thread,
and `Sync` if references to it can be shared between threads @RustBook.
The compiler derives both automatically from the fields of a type,
and functions that start threads,
such as `thread::spawn`,
require everything they capture to be `Send` @RustStd.
Together with the rule that mutable references are exclusive,
this leaves synchronised types such as `Mutex` and atomics as the only way for threads to share mutable state.
The reference-counted pointer `Rc` and the interior-mutable `Cell` are cheaper,
but neither synchronises,
so the compiler rejects them in threaded code such as @SendListing,
reporting that `Rc<Cell<i32>>` cannot be sent between threads safely.

#figure(
  ```rust
  let count = Rc::new(Cell::new(0));
  let c = Rc::clone(&count);
  thread::spawn(move || c.set(c.get() + 1)); // error[E0277]
  ```,
  caption: [Code rejected because `Rc<Cell<i32>>` is not `Send`.],
) <SendListing>

This is directly relevant to the generated code,
since the channels of the single-threaded backend are built on exactly these two types,
and a generator defect that placed them in a multi-threaded backend would make the generated project fail to compile (@DataRaceFreedom).

The guarantee is narrower than the name suggests.
Rust does not prevent deadlocks,
and it does not prevent race conditions on a higher level,
where the result depends on the order in which threads perform correctly synchronised operations @Rustonomicon.
Data race freedom therefore does not imply determinism.
For the networks of this thesis,
determinism follows from the dataflow model as described in @DPN,
while Rust ensures that the implementation of the channels does not break it through undefined behaviour.

=== Advantages over C++

Besides C,
C++ is the usual target of the software code generators surveyed in @RelatedWork,
among them @dcg @DCG,
which serves as the baseline in @Evaluation.
Apart from memory and thread safety,
Rust differs from it in four ways that matter for this thesis.

The first is its use in safety-critical systems,
one of the domains dataflow models are used in.
Such software has to be built with a toolchain qualified for the relevant safety standard,
such as ISO 26262 in the automotive industry @ISO26262.
Qualified compilers have long been available for C and C++.
With Ferrocene,
a Rust toolchain qualified for ISO 26262 up to @asil D,
the highest level of the standard,
as well as for IEC 61508 and IEC 62304,
is available as well @Ferrocene.

The second is the way generic code is checked.
A C++ template is type-checked only when it is instantiated with concrete types.
C++20 concepts constrain which types a template accepts,
but the body of the template is still not checked against them @Cpp20.
A Rust generic function or type declares the traits its type parameters must implement,
and its body is checked once against these bounds,
independent of any instantiation @RustReference.
An error in generic code is thus reported at its definition,
not at the first place it is instantiated with an unsuitable type.
For a code generator,
this means that generic runtime code,
such as ports that are generic over their channel type,
type-checks for every backend once it type-checks at all.

The third is the absence of a stable @abi.
Rust guarantees a fixed layout and calling convention only where it is requested,
for example for types marked `#[repr(C)]` and functions declared `extern "C"`,
as needed at the boundary to C.
For all other types,
the compiler is free to reorder struct fields to minimise padding @RustReference,
and to store the discriminant of an enum in otherwise invalid values of its payload.
`Option<&T>` and `Option<Box<T>>`,
for example,
are guaranteed to be no larger than a pointer,
because the null pointer is not a valid reference @RustStd.
C++ compilers are bound by the platform @abi instead,
which on Linux and macOS is the Itanium C++ @abi or a variant of it.
It fixes the member order of a class to its declaration order,
and requires that a type with a non-trivial destructor,
such as `std::unique_ptr`,
is passed to a function through a temporary in memory rather than in a register @ItaniumABI.
Its Rust counterpart `Box` has no such restriction.

The fourth is that the stricter rules of Rust give the compiler more information to optimise with.
Because a mutable reference is guaranteed to be the only way to access its target while it exists,
a write through it cannot change the value behind any other reference.
In @AddTwiceListing,
the compiler may therefore load `*b` once and add it twice,
whereas the equivalent C++ function with `int&` and `const int&` parameters has to reload `b` after the first write,
since `a` and `b` might refer to the same integer.

#figure(
  ```rust
  fn add_twice(a: &mut i32, b: &i32) {
      *a += *b;
      *a += *b;
  }
  ```,
  caption: [A function in which the compiler may load `*b` only once,
    since `a` and `b` cannot alias.],
) <AddTwiceListing>

With @gcc and `rustc` at the highest optimisation level,
the Rust version indeed compiles to a single load of `b` and a single store to `a`,
while the C++ version loads `b` and stores `a` twice @AddTwiceGodbolt.
C offers the `restrict` qualifier to make the same promise @C99,
and C++ compilers offer it as the non-standard extension `__restrict` @GCCRestrict,
but in both cases the programmer has to uphold it without any check,
and a violation is undefined behaviour.
In Rust,
the borrow checker establishes the guarantee,
and `rustc` passes it on to LLVM by default since version 1.54 @Rust1.54.
The same code can therefore compile to faster machine code in Rust than in C++,
although how much this matters depends on how much of a program the compiler cannot otherwise prove free of aliasing @Aliasing.
