= Conclusion <Conclusion>

This thesis set out to investigate whether Rust is a suitable target for the synthesis of dataflow programs,
that is,
whether its guarantees of memory and thread safety can be had without giving up the performance of generated C++ code.
This chapter summarises the work,
draws conclusions about Rust as a synthesis target,
and names the limitations of the work and the directions in which it could be continued.

== Summary

=== From CAL to Rust

`crt` translates RVC-CAL networks into self-contained Cargo projects (@Implementation).
It reuses the lexer,
parser and network reader of @dcg through a foreign function interface,
so that both generators accept the same language and can be compared on identical input.
Every actor becomes a struct whose `schedule` method fires it until it is blocked or a firing budget is exhausted.
Firing conditions are determined from statically known token rates and checked against counters cached for the duration of a call,
guards that depend on input tokens are evaluated by peeking,
and priorities are respected even when an enabled action lacks room on its outputs.
@fsm schedules are translated either into a state field or,
with the typestate encoding,
into the type of the actor,
in which case action bodies cannot touch the state,
and it changes only through the transitions the generator emits.

=== Channels and Execution Backends

All backends share the generated actor code and one port interface,
and differ only in their channels and schedulers.
The channels went from the standard library and `crossbeam` to single-producer single-consumer ring buffers that are built from atomics only,
keep producer and consumer on separate cache lines,
and publish their indices once per scheduling call,
which made them about four times faster and contain no `unsafe` code.
Four backends schedule the actors:
`single` as a round robin on one thread,
`threads` with workers competing for mutex-guarded actors as in @dcg,
`rayon` in bulk-synchronous supersteps whose disjointness the borrow checker proves,
and `tokio` with one asynchronous task per actor that waits instead of polling.

=== Evaluation Results

On the three generated networks,
the `threads` backend is faster than @dcg on both machines,
by 1.14 to 1.43 times on the Ryzen and 1.41 to 1.70 times on the Raspberry Pi (@Baseline).
Profiles show that the channels of both generators cost about the same,
and that the advantage of `crt` lies in the layout of its scheduler locks and in its actor code.
The typestate encoding costs nothing measurable,
since no pair of a backend with and without it differs by more than 6.4%.
No backend is best everywhere:
`threads` is the fastest on the generated networks,
`single` on the narrow `zigbee` network and in @cpu time,
`tokio` uses idle @cpu:pl least,
and `rayon` depends most on the channel capacity and the firing budget (@Discussion).

== Rust as a Target for Dataflow Synthesis

=== Guarantees Carried by the Type System

The strongest argument for Rust is that its guarantees apply to every generated program individually,
regardless of whether the generator is correct.
Since the generated actors,
channels and schedulers contain no `unsafe` code,
every generated program is free of data races,
and a generator defect that broke this would surface as a compilation error rather than as a fault at run time (@DataRaceFreedom).
The race in the original channels of @dcg,
which lost tokens in multithreaded runs,
is exactly the kind of defect that safe Rust cannot express.
Array accesses are checked against their bounds,
`Send` and `Sync` keep single-threaded channels out of the parallel backends,
and the typestate encoding confines changes of the @fsm state of an actor to its transitions,
although it cannot check that these match the @cal schedule.
The remaining `unsafe` code is confined to the boundary to native C code,
where Rust's guarantees end by necessity.

=== Costs Imposed by Ownership and Borrowing

The guarantees are not free to obtain,
but in this work their cost lay in design effort rather than in run time.
Several first designs that followed directly from the ownership rules were slow,
and each had a faster alternative that was equally safe.
The first typestate encoding moved the whole actor on every firing,
because a value of one type cannot change into another in place;
a view that borrows the actor's data reduced the cost to that of moving a reference.
Sharing a ring buffer between threads without `unsafe` requires every slot to be thread-safe,
which atomics provide at the cost of plain loads and stores,
while types without an atomic counterpart need a lock per slot.
The lack of implicit integer conversions led to a single 64-bit integer type,
which doubles the memory of narrow tokens,
and some @cal programs,
such as those whose functions access actor state,
do not map onto Rust's scoping rules without a more elaborate translation.
None of these costs is visible in the final measurements,
which suggests that Rust is a viable target for dataflow synthesis,
provided the generator is designed with its ownership model in mind from the start.

== Limitations

`crt` supports only the subset of @cal that @dcg supports,
and it rejects networks with fan-out,
as well as input ports fed by several connections in its parallel backends.
Integer values do not wrap at their declared width and always occupy 64 bits,
native functions must be written in C and cannot take lists or strings,
and networks do not terminate on their own.
The evaluation covers four networks,
three of them from the same generator and all of them acyclic,
on two machines with at most eight physical cores.
The further networks of @Representativeness were only compared at the default settings on one machine,
and no cyclic network whose loops hold several tokens at once was measured.
It compares against @dcg without a mapping of actors to cores,
built from a fork that carries fixes made for this work,
among them the atomic channel indices (@ChannelsAndPorts).
@dcg is compiled with @gcc and `crt` with LLVM,
so part of the measured difference may stem from the compiler back end.
The correctness of the generated networks is only checked through the number of tokens their sinks receive,
not through the values of these tokens (@Correctness).
@cpu time was measured,
but energy was not,
although the case for the `single` backend on embedded systems rests on it.
Finally,
the comparison with StreamBlocks rests on a single informal measurement and is not part of the evaluation.

== Future Work <FutureWork>

- *Native functions in Rust.*
  Native code is currently written in C and called through `extern "C"` declarations,
  which is the one place where generated projects need `unsafe`.
  Implementing native functions in Rust would remove that boundary and with it the last exception to the argument of @DataRaceFreedom,
  allow lists and strings as parameters,
  and avoid the rewriting of `@native` declarations that blocked a wider comparison with StreamBlocks (@StreamBlocks).
  It would also make it possible to measure the cost of the boundary to C itself (@NativeFunctions).
- *Graceful termination.*
  With native functions in Rust,
  a built-in stop request could let the schedulers finish their current round and return from `main`,
  so that all actors are dropped normally instead of the process ending abruptly through `exit`.
- *Sleeping instead of yielding.*
  Idle workers of the `threads` backend yield,
  which does not free their @cpu when no other thread is ready.
  Letting them sleep until a commit wakes them would reduce the @cpu time of the parallel backends on networks with little parallelism,
  which matters for embedded systems.
- *Actor merging.*
  Folding connected actors into a single unit would remove the channel between them and put their arithmetic into one optimisation scope,
  in the spirit of the actor machines of Tÿcho (@StreamBlocks).
  @dcg already merges connected instances that are mapped to the same core @DCG.
  This was not used in @Evaluation,
  since without a mapping all instances count as mapped to one core,
  and the whole network would become a single actor.
  Merging in `crt` would therefore need a criterion of its own for which actors to fold together.
  Combined with a quantified comparison against StreamBlocks across all test networks,
  it would separate the gain from composition from the gain from memoising firing conditions.
- *@gpu backends.*
  Code for data-parallel accelerators could be emitted through a Rust @gpu compute stack,
  or as kernels for actors whose rates and bodies permit it,
  which requires extending the port interface of @PortInterface across the host boundary.
- *Embedded targets without an operating system.*
  The Embassy executor @Embassy would allow the asynchronous backend of @ExecutionBackends to run on `no_std` microcontrollers,
  with static allocation,
  no heap and cooperative scheduling.
