= Introduction <Introduction>

Modern software systems are expected to exploit the increasing degree of hardware parallelism while remaining portable, maintainable, and reusable across a wide range of target platforms.
Achieving these goals simultaneously is challenging.
Optimizations that maximize performance on a specific architecture,
such as architecture-dependent @simd instructions or specialized threading models,
often reduce portability and increase implementation complexity.

The dataflow @moc @DataflowProcessNetworks addresses these challenges by expressing programs as directed graphs that expose inherent parallelism explicitly.
In a dataflow network,
computational units called actors communicate exclusively through @fifo channels that transport data tokens.
Since actors interact only through these channels,
independent actors can execute concurrently without requiring the programmer to coordinate synchronization or scheduling manually.

Besides enabling parallel execution,
the dataflow paradigm provides additional structural advantages.
The graphical representation improves comprehensibility and simplifies debugging and verification.
Actors and subnetworks also form modular components with clearly defined interfaces,
encouraging reuse and scalable system design @Orcc.
Dataflow-based approaches are therefore widely used in domains such as digital signal processing @SynchronousDataflow @DataflowProcessNetworks, multimedia processing @Orcc, and embedded systems,
where predictable communication behavior is particularly important,
and where the deterministic subclasses of the model additionally guarantee reproducible parallel execution @Kahn.

Dataflow is also one of the models of computation on which model-based design builds @ModelBasedDesign.
In model-based design,
a system is first described as a model that is analysed,
simulated and verified before an implementation exists.
A formal model of computation makes properties such as determinism,
memory usage and latency accessible to analysis at this stage,
and the implementation is then synthesised from the model rather than written by hand @ModelBasedDesign.
The Averest framework @Averest,
for instance,
supports the model-based design of reactive embedded systems,
and its programs can be translated into dataflow networks.
In such a design flow,
the code generator is what turns the model into a program.
Its output decides both how fast that program runs and whether the properties verified on the model still hold for it.

== General Problem Setting

Although dataflow networks can be executed using interpreters or virtual machines,
compiled implementations generally provide considerably better runtime performance and lower overhead @OpenDF.
Developing and maintaining dedicated compiler infrastructures,
however,
requires substantial engineering effort.
In particular,
supporting multiple hardware targets,
such as general-purpose processors, @gpu:pl, @fpga:pl, or @asic:pl,
often demands several backend implementations.

To reduce this effort,
many existing projects use _transpilation_ instead of direct compilation @Orcc @Streamblocks @Cal2Many.
In this approach,
dataflow descriptions are translated into established general-purpose programming languages whose mature compiler ecosystems can then be reused.
Common target languages include C and C++,
as well as @hls languages for hardware generation.

The Rust programming language offers an attractive alternative target for dataflow code generation.
Rust combines performance comparable to C and C++ @RustvsC @EnergyEfficiency
with strong compile-time guarantees for memory safety and thread safety @RustBelt.
In safe code,
its ownership and borrowing model prevents common concurrency issues such as data races without introducing garbage collection overhead @RustBook.
For a code generator,
this turns a class of its own errors into compile errors:
unsynchronised access to a shared channel yields a C++ program with a data race,
but a Rust program that does not compile (@ChannelsAndPorts).
Additionally,
Rust provides modern abstractions for asynchronous and parallel programming while still allowing low-level control over memory layout and execution behavior @RustReference.

This thesis investigates the synthesis of efficient Rust code from dataflow models.
The objective is to explore how dataflow semantics can be mapped onto Rust's concurrency and ownership model without sacrificing performance or the safety guarantees the language provides.
The work designs and implements a transpilation-based approach that generates executable Rust programs from dataflow descriptions,
and evaluates different execution strategies and runtime environments.

== New Contributions

The primary contributions of this thesis are as follows:
#v(1em)
- The design of `crt`,
  the CAL to Rust Transpiler,
  a transpilation framework for generating Rust code from dataflow models. @Implementation
- The implementation of execution backends for said framework based on different Rust concurrency frameworks,
  including Rayon @Rayon and Tokio @Tokio.
- An evaluation of the generated implementations with respect to performance and scalability,
  against the C++ generator @dcg on an embedded ARM board and an x86 desktop.
- A typestate-based encoding of @fsm action schedules that lifts the actor state into Rust's type system @Typestate1986.

== Outline of the Thesis

@Background introduces the three foundations the rest of the thesis builds on:
dataflow process networks as the underlying model of computation,
@cal @CALReport as the concrete input language,
and the Rust features that make it a plausible synthesis target.
@RelatedWork positions the work against existing dataflow toolchains and reactive frameworks,
and locates the gap it fills.
@Implementation forms the core of the thesis and follows the translation from front end to generated program:
the mapping of @cal constructs onto Rust types and control flow,
the channel implementations that connect actors,
and the four execution backends that schedule them.
Because those design decisions trade against one another,
@Evaluation measures the generated code across core counts, channel capacities and firing budgets on two very different machines,
checking the qualitative arguments of the preceding chapter against measured behaviour.
@Conclusion summarises what the results say about Rust as a target for dataflow synthesis and identifies what remains open.
