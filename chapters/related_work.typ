= Related Work <RelatedWork>

The work presented in this thesis touches three lines of research.
The first consists of compilers that accept @cal and emit code for a general-purpose language or a hardware description,
and that therefore share both the input language and the overall transpilation strategy.
The second comprises design flows for dataflow programs built around different input languages or around deliberately restricted models of computation,
most of which are primarily concerned with mapping actors onto the resources of a concrete platform.
The third covers recent coordination languages and libraries that pursue deterministic or safe concurrency in modern general-purpose languages,
and that therefore meet this work not at its input but at its output.
The chapter follows that order,
moving away from the input language and towards the target language.

To keep the discussion comparable,
every system is described along the same four axes.
The first is the input language together with the expressiveness of the model of computation behind it,
ranging from synchronous dataflow @SynchronousDataflow,
where token rates are known at compile time and a periodic schedule can be computed statically,
to dynamic process networks such as those @cal describes,
in which guards, action priorities and @fsm schedules make the firing behaviour data-dependent.
The second axis is the target language and the guarantees it provides,
in particular whether the absence of data races in generated concurrent code follows from the type system or rests on the discipline of the generator.
The third is the point at which the parallelism decision is taken,
either as a static mapping of actors onto processing elements at compile time or as a scheduling decision made at run time.
The fourth is the targeted hardware,
from single processors over multicore systems to heterogeneous @mpsoc:pl and @fpga:pl.

The first axis is largely fixed for the present work.
The front end is inherited from @dcg (@ReuseFrontend),
so the accepted input is RVC-CAL,
and the comparison with the other @cal compilers concerns only what happens behind the front end.
The second and third axes are the ones this thesis actually varies,
and the sections below are weighted accordingly:
Rust is chosen as a target precisely for the guarantees named in the second axis,
and the four execution backends of @ExecutionBackends explore the third instead of committing to a single answer.
@Positioning collects the comparison in tabular form and states the gap that remains.

== CAL-Based Code Generators

The systems in this section accept the same input language as the present work and pursue the same strategy of translating it into a language with an established compiler ecosystem.
They are therefore the closest points of comparison,
and the differences between them and this thesis lie entirely in the choice of target and in what happens after the front end.

=== ORCC

@ORCC
is the most widely used open toolchain for RVC-CAL @Orcc.
It is built as a set of Eclipse plugins that provide an editor,
a front end lowering RVC-CAL into a common intermediate representation,
and a collection of backends generating C, @hls, Jade, LLVM @ir and Promela from that representation.
Its original motivation was the @mpeg @rvc effort,
in which video decoders are specified once as @cal networks and are then to be deployed on both software and hardware platforms @RVC-CAL.
The application suite distributed alongside the compiler is a body of realistic @cal networks that is also used in this thesis,
as a regression corpus for code generation @OrcApps,
and as the source of the ZigBee network that serves as running example (@ZigBee).

The software backends translate each actor in a way that @dcg and the generator presented here share (@ActionSelection):
each action becomes a function,
and each actor receives an action scheduler that evaluates the firing conditions in the order dictated by priorities and the @fsm schedule,
then invokes the selected action.
In @ORCC,
actor instances are grouped into partitions,
one operating system thread executes each partition,
and within a partition the scheduler cycles over the assigned instances.
Connections become circular buffers in shared memory,
with the read and write indices maintained separately by consumer and producer.
The assignment of instances to partitions may be supplied as a file or derived from profiling data gathered by the companion framework TURNUS @Turnus.

@ORCC shares with this work the argument set out in @Introduction,
that reusing a mature compiler for a general-purpose language is cheaper than maintaining a code generator per hardware target,
and it shares the full dynamic semantics of @cal.
It differs in what the target language contributes,
since generated C leaves the separation of producer and consumer to the correctness of the emitted index arithmetic and memory fences rather than to a checked property,
a point taken up in @Positioning.
It differs further in that each backend commits to one execution model,
so the effect of a scheduling decision cannot be isolated within the tool.
Finally,
@ORCC is no longer maintained:
its last release,
version 2.3.0,
dates from December 2014,
and its repository has not changed since July 2018 @OrccRepo.
It is therefore not used as a baseline in @Evaluation.

=== StreamBlocks <StreamBlocks>

StreamBlocks @Streamblocks is a more recent open-source @cal compiler,
built on the Tÿcho compiler infrastructure @Tycho,
and, unlike @ORCC, is still under development,
with commits as recent as October 2025 @StreamblocksRepo.
Its defining concern is heterogeneous hardware and software co-design:
a single @cal network is partitioned,
with one part compiled to multicore code for the host processor and the other synthesised into hardware for an @fpga.
On the software side the generated code resembles that of @ORCC,
with threads that execute groups of instances and shared-memory @fifo:pl between them,
but the actor code itself is derived differently:
Tÿcho compiles each actor into an _actor machine_,
a controller representation that records which firing conditions have already been tested so that they need not be evaluated again for every firing,
and that can also fold several actors into a single machine and remove the channels between them @ActorMachines @Tycho.

StreamBlocks is nevertheless not used as a baseline in @Evaluation.
It binds native functions differently from @ORCC, @dcg and this work,
so the `@native` declarations of every test network would have to be rewritten specifically for StreamBlocks.
The measured programs would then no longer be generated from identical sources,
and the comparison would no longer isolate the code generator the way the comparison with @dcg does.
One direct comparison with StreamBlocks was still carried out during development.
Of the networks introduced in @TestNetworks,
`balanced` could be brought to run under StreamBlocks,
and the resulting program outperformed both @dcg and the generator presented here by roughly a factor of three.
This was an informal measurement,
taken outside the procedure of @Methodology and on a single network,
and it is reported as an observation rather than as a result.

Two properties of the actor machine model are the likely explanation,
and a single measurement does not separate them.
The first is composition.
The `balanced` network is synthetic,
its actions consist of long sequences of integer assignments to local variables most of which never reach an output port,
and its rates are fixed.
Folding several such actors into one machine removes the @fifo between them and brings the arithmetic of both into a single optimisation scope,
so that constant folding and dead code elimination collapse across actor boundaries what @dcg in the configuration used here and this work keep apart.
The second is the memoisation of firing conditions inside a single actor.
Each `balanced` actor selects among four actions by guards over its state variables,
and the action scheduler generated here re-evaluates those guards from the top of the priority order on every firing (@ActionSelection),
whereas an actor machine carries forward the conditions it has already tested.
This second effect applies per actor and is therefore independent of how the network is partitioned.
The network is unusually favourable to both,
and how much of the factor survives on actors with genuine state and data-dependent rates is an open question.
Quantifying the difference and attributing it to the two mechanisms is left to future work and taken up again in @Conclusion.

StreamBlocks therefore shares the input language and the transpilation strategy of this work,
but optimises along a different axis.
Its contribution is the placement of a network across a heterogeneous system,
and the quality of the software runtime is one design point within that larger search rather than the object of study.
The safety situation is that of @ORCC,
since the software side is C++ and the hardware side is generated @hdl.

=== DCG

@dcg @DCG is both the code generator this work builds upon, as well as the main comparison target,
and consequently the most important point of reference in this chapter.
It reads a network from @cal and @xdf sources,
flattens hierarchical networks so that network instances and network ports are replaced by the instances and connections they contain,
transforms the result into an intermediate representation,
and then classifies each actor as one of several classes ranging from static to dynamic,
with input and output behaviour classified separately.
Two optimisation phases surround a mapping phase,
and code generation finally emits one C++ class per actor variant, a local scheduler inside each actor, a global scheduler, a buffer implementation, and optionally a CMake project file.

Instances are assigned to cores either from a mapping file or by a computed mapping,
and where no mapping is available each instance has to be guarded so that at most one core executes it at a time.
The actor classification in turn feeds the local schedulers,
since a static actor allows them to fetch the required tokens up front and pass them to the action functions as arguments.

Only the lexer, the parser and the network reader of @dcg are reused here,
through the @ffi bridge described in @ReuseFrontend;
everything from the intermediate representation onward is new.
That division is what makes the measurements in @Evaluation a controlled comparison rather than a comparison of two independent tools:
both generators accept the same sources,
parse them with the same code,
and are run at matched @fifo capacities,
so the remaining difference is attributable to the target language and the generated runtime.
The `threads` backend of @ExecutionBackends deliberately mirrors @dcg's architecture,
with a fixed number of operating system threads contending for guarded actor instances,
so that the change of language can be separated from the change of scheduling model.

== Dataflow Design Flows Beyond CAL

The two systems in this section accept different input languages.
They are relevant because they show which problems a dataflow toolchain can choose to solve,
and because one of them is where @cal originated.

=== Ptolemy II

Ptolemy II @PtolemyII is an actor-oriented modelling and simulation framework in which the model of computation is not fixed by the language but supplied by a component called a _director_.
Directors exist for synchronous dataflow, dynamic dataflow, process networks, discrete events, continuous time and finite state machines,
and because directors compose hierarchically,
a subsystem can obey semantics different from those of its context.
The framework is written in Java and is aimed at building, simulating and comparing such models.

Its significance for this thesis is genealogical rather than technical.
@cal was designed in this group @CALReport @Ptolemy,
originally as a language for writing actors whose behaviour is independent of the director that will execute them,
which is why the language expresses firing conditions declaratively through input patterns and guards instead of by reading from channels imperatively.
The dataflow process networks that provide the semantics used in @Background are likewise from this lineage @DataflowProcessNetworks.
Both the input language of this work and the model of computation underlying it therefore originate here.
The framework itself differs in purpose:
execution is the interpretation of a model graph by a director,
which suits simulation and the study of how models of computation interact but was never meant to compete with compiled native code.
This thesis takes the opposite position and treats the quality of the generated code as the object of study.

=== MAPS

MAPS @MAPS is a design flow for programming heterogeneous @mpsoc:pl.
Its input language,
@cpn,
extends C with constructs for processes and channels and gives them Kahn process network semantics @Kahn,
so that communication is through unbounded @fifo:pl with blocking reads.
The targeted platforms combine general-purpose cores with @dsp:pl and dedicated accelerators.

The centre of the flow is mapping and scheduling.
Applications are traced to obtain cost estimates per process,
a design space exploration then searches over assignments of processes to processing elements,
and the flow explicitly addresses the case of several applications running concurrently and competing for the same resources.
Backends emit code for the runtime environment of the target platform,
and the approach was subsequently developed into a commercial product.

MAPS shares with this work the premise that placement and scheduling,
rather than the efficiency of individual actor code,
dominate the throughput a dataflow program achieves.
It differs in the two directions that matter most here.
Its input model is less expressive than @cal,
since a Kahn process blocks on a designated channel and cannot make its firing conditional on a guard or select among alternative actions by priority,
which is exactly what makes static analysis tractable.
And its decisions are taken at compile time,
whereas the backends of @ExecutionBackends leave placement to the runtime.

== Deterministic Concurrency in Modern Target Languages

The systems discussed so far meet this work at its input.
Those in this section meet it at its output:
they are concerned with expressing concurrency safely and predictably in modern general-purpose languages,
and one of them already generates Rust.

=== Lingua Franca

@lf @LF is a coordination language built on _reactors_,
components with ports, state variables and reactions that are triggered by events.
Every event carries a tag on a logical timeline,
and the semantics fix a precedence order among the reactions that share a tag.
Determinism follows from this ordering rather than from the structure of the communication channels,
and because the timeline is explicit,
the language can also express deadlines and other timing constraints.
Reaction bodies are written directly in the target language,
and the compiler generates the surrounding coordination code for C, C++, Python, TypeScript and Rust @LFPerformance.

The Rust target,
backed by the reactor-rs runtime,
makes Lingua Franca the closest existing instance of generating safe concurrent Rust from a coordination language,
and therefore the most direct competitor to this thesis on the target-language axis:
both must express a set of concurrently executing components with private state in a language whose type system forbids the shared mutable state that the straightforward implementation would use.

The differences are semantic and structural.
The model of computation here is an untimed process network in which an actor fires as soon as its input pattern is satisfied,
the relative order of firings of independent actors is not specified,
and determinism follows from blocking reads in the sense of Kahn @Kahn.
Lingua Franca instead orders all reactions by tag,
which buys timing semantics that dataflow does not offer at the price of synchronisation at every tag boundary.
It has no counterpart to @cal's guards, action priorities or @fsm schedules.
Most importantly for the scope of this work,
Lingua Franca is a coordination language and does not translate the bodies of its components:
the programmer writes those in Rust already.
The translation of expressions, statements, actions and action selection that makes up the bulk of @Implementation has no analogue there.

=== Dataflow and Streaming Frameworks in Rust

Rust also has an established set of dataflow and streaming libraries.
Timely Dataflow implements the model introduced by Naiad @Naiad,
in which nested timestamps and a distributed progress tracking protocol allow iterative and incremental computations to proceed asynchronously while still detecting when a round is complete.
Differential Dataflow builds incremental computation on top of it.
The Hydro project pursues a related goal for distributed programming,
compiling a dataflow intermediate representation to Rust for each node of a distributed system @Hydro.
Alongside these sit actor libraries such as Actix @Actix,
which provide message passing between independently scheduled components on top of an asynchronous runtime,
and the primitives the present work builds on directly:
Rayon @Rayon for scoped data-parallel tasks,
Tokio @Tokio for asynchronous tasks with a work-stealing executor,
and lock-free single-producer single-consumer queues in the style of Crossbeam @Crossbeam.

What separates all of these from the present work is the direction in which they are used.
They are hand-written runtimes that a programmer targets by writing Rust,
and their design problem is an expressive and ergonomic @api for a human author.
None accepts a dataflow model as input,
and none is a code generation target,
so the constraints differ:
generated code need not be pleasant to write,
but it must be produced mechanically from semantics that were fixed by a different language,
and it must compile without human intervention for every network the front end accepts.
Their relevance here is as building material.
The backends of @ExecutionBackends are generated code layered on precisely these libraries,
and the question @Evaluation answers is which of these execution models suits generated dataflow code,
not which library is preferable in the abstract.

== Positioning <Positioning>

@ComparisonTable summarises the main systems discussed in this chapter along the axes introduced at its beginning.

#figure(
  caption: [Comparison of the discussed systems along the axes of @RelatedWork.],
  {
    set par(justify: false)
    set text(size: 0.85em, hyphenate: false)
    table(
      columns: 6,
      align: left + top,
      stroke: none,
      inset: (x: 4pt, y: 4pt),
      table.hline(stroke: 0.8pt),
      table.header([*System*], [*Input*], [*Target*], [*Parallelism*], [*Hardware*], [*Races excluded by*]),
      table.hline(stroke: 0.4pt),
      [This work], [CAL, XDF], [Rust], [run time], [multicore CPU], [type system],
      [DCG], [CAL, XDF], [C, C++], [compile time and run time], [multicore CPU], [generator],
      [ORCC], [CAL, XDF], [C, HLS, Jade, LLVM IR, Promela], [compile time], [CPU or FPGA], [generator],
      [StreamBlocks], [CAL, XDF], [C++, HLS], [compile time], [CPU and FPGA], [generator],
      [Ptolemy II], [model graph], [Java (interpreted)], [director], [JVM], [framework],
      [MAPS], [CPN], [C], [compile time], [heterogeneous MPSoC], [generator],
      [Lingua Franca], [LF], [C, C++, Python, Rust, TypeScript], [run time], [CPU, distributed], [runtime and target],
      [Timely Dataflow], [Rust API], [library], [run time], [cluster], [type system],
      table.hline(stroke: 0.8pt),
    )
  },
) <ComparisonTable>

The last column divides the table.
Every system that accepts @cal emits C, C++ or a hardware description,
so the absence of data races in its generated software rests on the generator alone.
In @ORCC,
the separation of producer and consumer depends on emitted index arithmetic and memory fences that no compiler checks.
The original channels of @dcg show how such code fails:
their indices were plain `volatile` variables,
and multithreaded runs lost tokens (@ChannelsAndPorts).
The two systems that rely on the guarantees of Rust,
the Rust target of Lingua Franca and Timely Dataflow,
do not accept @cal.
Lingua Franca leaves the bodies of its reactions to the programmer,
and Timely Dataflow is a library that is programmed directly.

The parallelism column shows a second pattern.
The @cal compilers take the parallelism decision at compile time,
by mapping actors onto threads or hardware from a file,
from profiling data or by partitioning,
and @dcg falls back to guarded instances only where no mapping is given.
Each of their backends commits to one execution model,
so its effect cannot be measured separately from the rest of the tool.
This work omits mapping entirely and leaves placement to the scheduler at run time.
Its four backends share the same generated actor code,
so the execution model is the only thing that changes between them.

No existing system therefore translates @cal actors,
including their guards,
priorities and @fsm schedules,
into a target language whose type system excludes data races from the generated program.
Nor does any compare several run-time execution models on identical generated actors.
This thesis addresses both gaps,
and measures against @dcg what the guarantees of Rust cost relative to generated C++.