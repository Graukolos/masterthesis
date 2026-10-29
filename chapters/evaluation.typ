#import "../assets/results.typ" as res

= Evaluation <Evaluation>

== Methodology <Methodology>

=== Hardware <Hardware>

Measurements were taken on the two machines listed in @HardwareTable.
Besides their difference in scale,
the two behave differently in one respect that bears directly on the core scaling results of @CoreScaling:
how their clock frequency responds to load.

#figure(
  table(
    columns: 5,
    stroke: none,
    align: (left, left, right, right, right),
    column-gutter: 0.6em,
    table.hline(stroke: 0.6pt),
    table.header([Machine], [CPU], [Cores], [Threads], [RAM]),
    table.hline(stroke: 0.4pt),
    `ryzen`, [AMD Ryzen 7 5700G], [8], [16], [32 GB],
    `rpi`, [Raspberry Pi 4 (Cortex-A72)], [4], [4], [4 GB],
    table.hline(stroke: 0.6pt),
  ),
  caption: [The two measurement machines.],
) <HardwareTable>

The two were chosen to cover the ends of the range of targets that dataflow programs are deployed on.
The Raspberry Pi stands in for embedded systems,
where dataflow models are used for the benefits they bring to signal processing:
static structure,
explicit communication,
and analysability at design time.
The Ryzen machine stands in for desktop and server multicore processors,
where the same explicit parallelism is used to fill as many cores as are available.
With eight cores,
it covers the lower end of that range,
and the results do not extrapolate to systems with far more cores.

The pairing also separates two effects that a single machine would conflate.
The Ryzen has considerably more performance per core,
so the time an actor spends computing shrinks relative to the time spent moving tokens between actors,
and the communication overhead of a runtime is what the measurement mostly exposes.
The Raspberry Pi,
with its slower cores,
is compute bound by comparison:
the same network spends a larger share of its wall time inside actor bodies,
and the runtime's overhead is correspondingly harder to see.
A difference between backends that appears on both machines is therefore not an artefact of either regime.

The Raspberry Pi runs at its maximum of 1.5 GHz under load.
All four cores share a single clock,
and the processor has no boost above that maximum,
so its frequency does not depend on the number of active cores.
A measurement on a single core and a measurement on all cores therefore execute at the same clock,
and any difference in wall time between them is attributable to the change in parallelism alone.

The Ryzen machine scales its frequency dynamically.
A single active core boosts to a higher clock frequency than the machine sustains once all cores are busy,
because the boost is bounded by a power and thermal budget shared across the package.
The single-core measurement of a configuration is therefore taken at a higher clock than its multi-core measurements,
and the speedups reported relative to a configuration's own single-core time understate the benefit of the added cores:
part of what the parallelism gains is given back by the lower clock at which the cores then run.
This affects only the absolute scaling factors on that machine.
Every configuration is subject to the same effect,
so comparisons between backends,
and between `crt` and @dcg,
remain valid.

=== Software Versions <SoftwareVersions>

Both machines run the same minimal Fedora 44 installation,
differing only in architecture: `x86_64` on the Ryzen machine and `aarch64` on the Raspberry Pi.
The compilers and tools are the same versions on both,
and the two kernels differ only by one patch release,
so any difference in the generated code between the machines comes from the target architecture rather than from a difference in toolchain.
The installation carries no desktop environment and no services beyond those the base system requires,
which keeps unrelated processes from competing with a measurement for cores.

#figure(
  table(
    columns: 2,
    stroke: none,
    align: left,
    column-gutter: 0.8em,
    table.hline(stroke: 0.6pt),
    table.header([Component], [Version]),
    table.hline(stroke: 0.4pt),
    [Operating system], [Fedora Linux 44],
    [Kernel], `7.2.9`,
    [rustc / cargo], `1.98.1`,
    [gcc / g++], `16.2.1`,
    [CMake], `4.3.0`,
    [hyperfine], `1.20.0`,
    table.hline(stroke: 0.6pt),
  ),
  caption: [Operating system, compilers and tools of both machines.],
) <SoftwareTable>

=== Test Networks <TestNetworks>

Four networks are used throughout this chapter:
`balanced`,
`wide`,
`pipeline` and `zigbee`.
Their topologies are summarised in @NetworkTable.
Depth there is the number of layers obtained by placing every actor at its longest distance from a source,
and maximum width the largest number of actors in one such layer;
both are upper bounds on how much of the network can be occupied at once.
All four networks are acyclic.

#figure(
  table(
    columns: 6,
    stroke: none,
    align: (left, right, right, right, right, right),
    column-gutter: 0.6em,
    table.hline(stroke: 0.6pt),
    table.header(
      [Network], [Actors], [Channels], [Actions], [Depth], [Max. width],
    ),
    table.hline(stroke: 0.4pt),
    `balanced`, [100], [245], [290], [38], [8],
    `wide`, [200], [329], [450], [11], [24],
    `pipeline`, [100], [145], [302], [71], [4],
    `zigbee`, [6], [7], [15], [6], [1],
    table.hline(stroke: 0.6pt),
  ),
  caption: [Topology of the four test networks. Actor counts include the source
    and sink actors.],
) <NetworkTable>

`balanced`,
`wide` and `pipeline` were generated with DPN\_Generator @DPNGenerator.
Their purpose is to stress the system with networks far larger than one would write by hand,
and to do so in three different shapes.
`pipeline` is a long chain:
71 layers deep and never more than four actors wide,
so the only parallelism available is the pipelining of one stage against the next,
and a token must pass through many hops before it reaches a sink.
`wide` is the opposite:
only 11 layers deep but up to 24 actors per layer,
fed by 24 independent source actors and drained by 24 sinks,
so a large number of actors is runnable at any moment and the network is limited by how well the runtime spreads them over the cores.
`balanced` sits between the two at 38 layers and a maximum width of 8,
and is the network the sweeps in the following sections use by default.

The three generated networks share a workload.
Each source actor emits one million tokens.
The actors between source and sink consume and produce several tokens per firing and carry internal state,
so which action fires depends on the data and on the history of the actor rather than on a fixed schedule.
Execution ends when a sink actor has received its millionth token,
at which point it calls a native function that terminates the process.
In `wide`,
where 24 sinks count independently,
the first sink to reach that count ends the run.

`zigbee` is the ZigBee transmitter of @ZigBee,
and the only network here that was written by hand for a real signal processing task rather than generated.
It is small and strictly narrow:
six actors in a chain (@ZigBeeNetwork),
with a single side channel carrying the frame length past the middle of the chain.
There is almost no parallelism to extract from six actors in a row,
which is the point of including it:
it shows what the runtimes cost when the network gives their schedulers nothing to work with.

What `zigbee` adds beyond its shape is file access,
which was deliberately left in place.
The source actor reads each payload octet from an input file,
and the sink writes every output sample to an output file,
both through the C standard library,
so the run is dominated by formatted @io performed inside two actor bodies rather than by the signal processing spread across the rest of the chain.
How much of that cost is blocking depends on the machine.
On the Ryzen,
the file traffic is absorbed by the page cache,
and the formatting itself is what the run spends its time on.
On the Raspberry Pi,
the `single` backend keeps only 0.76 of a @cpu busy,
so about a quarter of the wall time is spent waiting on the device,
as panel (b) of @CpuZigbee shows.
This is the case that a scheduler cannot improve,
and observing it separates the overhead a runtime imposes from the speedup it can provide.
The input is the supplied sample stream repeated 100 times,
which amounts to 17,400 input values and roughly 9.7 million output samples per run.

=== Measurement Procedure <MeasurementProcedure>

All timings were taken with `hyperfine` @Hyperfine.
Each measurement consists of ten runs,
preceded by one warm-up run whose time is discarded.
Every run executes the benchmark binary directly,
without an intervening shell,
and is aborted after 300 s.
Core counts are enforced with `taskset` over a contiguous @cpu set,
so a run restricted to $n$ @cpu:pl sees @cpu:pl $0$ to $n-1$.
On the Ryzen machine the first eight of these are distinct physical cores and the remaining eight are their @smt siblings,
which is why the figures label this axis @cpu:pl rather than cores;
the Raspberry Pi has no @smt and its four @cpu:pl are four cores.

@dcg is run without a mapping file and in its default mapping mode `all`,
in which every thread may execute every actor instance,
and an atomic flag per instance ensures that only one thread executes it at a time @DCG.
This is the architecture the `threads` backend mirrors (@ThreadsBackend).
The core count is passed at code generation time as `-c` and fixes the number of threads,
so every point of the core scaling sweep in @CoreScaling uses a @dcg binary generated and compiled for exactly the core count it is then restricted to.
@dcg also receives `--opt_sched`,
which reads the fill level of every channel of an actor once before its scheduling loop,
as the counters of `crt` do (@RateAnalysis).
A `crt` binary is built once per backend and adapts to the cores it is given,
so there `taskset` alone decides how many it uses.

Both generators are compiled at the highest optimisation level,
without options for a specific @cpu model.
The C++ code of @dcg is compiled with `g++ -O3 -std=c++11`,
and since it includes all actors into a single translation unit,
the compiler can inline across actors without link-time optimisation.
`crt` projects are built with `cargo build --release`,
whose profile uses optimisation level 3,
and the generated manifest adds thin link-time optimisation and `panic = "abort"` (@ProjectLayout).
The native C code is compiled with `gcc -O3` for @dcg,
and with `-O3` through the `cc` crate for `crt` (@NativeFunctions).
The two generators thus also differ in their compiler back end,
@gcc for @dcg and LLVM for `rustc`.
Part of any difference between them may stem from the back end rather than from the generated code,
which these measurements cannot separate.

Reported are the arithmetic mean over the runs of a measurement and its standard deviation,
both in milliseconds.
Error bars in all figures span one standard deviation in each direction.
Configurations that did not terminate within the timeout are marked as such in the tables and are absent from the figures rather than being drawn as zero.

The generated project is built in release mode in every case.
Unless a section states otherwise,
both the @fifo capacity and the firing budget are left at their default of 1024.
The capacity sweep of @CapScaling varies the former and the firing budget sweep of @BudgetScaling the latter,
and each holds the other at that default.

=== Correctness of the Measured Programs <Correctness>

A speedup only counts if the faster program computes the same result.
For `zigbee`,
the output of every configuration was compared with the reference output distributed with the network,
for a single pass over the supplied input.
@dcg and all configurations of `crt` reproduce it exactly,
except the two `tokio` configurations,
whose output matches the reference but ends 552 of 96,792 samples early,
in every repetition.
The cause is the timing-dependent action selection described in @CalActionSelection.
The sink receives the samples and an end-of-packet flag on separate channels,
and calls `exit` on the flag of the last packet (@Termination).
Its priority lets samples go first only if they have already arrived when the flag is tested.
In the `tokio` backend,
the pulse shaper sends the flag before the samples produced in the same call of `schedule`,
and the sink takes one chunk at a time,
polling the flag channel first.
The flag of the last packet is therefore always handled before its final samples arrive.
Swapping both orders in the generated code makes the output match the reference.
Both outcomes are valid under the semantics of @cal,
since the network relies on an arrival order that the language does not guarantee.
With the input repeated 100 times for the measurements,
the missing samples amount to less than 0.01% of the work.

The generated networks produce no output that could be compared,
since their sinks only count tokens.
Their termination is a check in itself, however.
A sink ends the run only on receiving exactly its millionth token,
so every run that finished delivered a million tokens to at least one sink,
and a configuration that lost tokens on the way would have hit the timeout instead.

=== Representativeness of the Generated Networks <Representativeness>

The generated networks are random topologies,
and whether results obtained on them carry over to networks written for a purpose is not self-evident.
To check this,
the configurations of @Baseline were additionally measured on networks of two real origins.
The first are the digital filters of the @ORCC applications repository @OrcApps:
a @fir,
an @iir and a @lms filter,
`fir`,
`iir` and `lms`,
each as a single actor between its sources and a sink,
and the @lms filter also in its low-level form `lms_lowlevel` of 49 actors,
which contains feedback loops.
The second are four @fft networks that were written in MiniC and translated into dataflow networks with the Averest framework @Averest.
`fft_8` and `fft_16` transform 8 and 16 points,
`fft` and `fft_leveled` 64,
the latter with 885 additional copy actors.
At 74 to 2039 actors,
they are as large as the generated networks or larger,
and like those,
they are acyclic and perform no file access.
Finally,
`dynroute`,
an adaptive equaliser of eight actors that routes each burst of samples through one of two filter paths,
contains a feedback loop as well.

@RepresentativenessTable gives the time of each configuration relative to `threads` on the Ryzen machine,
next to the generated networks and `zigbee` from @BaselineRyzen.
These measurements were taken later with rustc 1.99.0.
Measured again with that version,
the ratios of the generated networks moved by at most 8%.

#figure(
  table(
    columns: 6,
    stroke: none,
    align: (left, right, right, right, right, right),
    column-gutter: 0.6em,
    table.hline(stroke: 0.6pt),
    table.header(
      [Network], [Actors], [`single`], [`rayon`], [`tokio`], [DCG],
    ),
    table.hline(stroke: 0.4pt),
    `balanced`, [100], [4.80], [1.84], [2.16], [1.22],
    `wide`, [154], [4.74], [1.66], [1.47], [1.14],
    `pipeline`, [100], [5.68], [2.28], [2.13], [1.43],
    table.hline(stroke: 0.4pt),
    `fft_8`, [74], [3.26], [1.62], [2.20], [1.39],
    `fft_16`, [194], [3.54], [1.33], [1.16], [0.98],
    `fft`, [1154], [3.57], [2.07], [1.57], [0.89],
    `fft_leveled`, [2039], [3.89], [1.57], [2.05], [1.23],
    table.hline(stroke: 0.4pt),
    `fir`, [3], [0.38], [0.90], [0.87], [0.91],
    `iir`, [3], [0.40], [0.92], [1.13], [0.92],
    `lms`, [4], [0.38], [0.81], [0.59], [0.81],
    `zigbee`, [7], [0.39], [0.90], [0.57], [0.82],
    table.hline(stroke: 0.4pt),
    `lms_lowlevel`, [49], [0.06], [8.51], [0.57], [1.05],
    `dynroute`, [8], [0.08], [17.58], [1.24], [1.50],
    table.hline(stroke: 0.6pt),
  ),
  caption: [Wall time relative to the `threads` backend on the Ryzen machine,
    at the default FIFO capacity and firing budget on all sixteen CPUs.
    Values above 1 are slower than `threads`.],
) <RepresentativenessTable>

On the @fft networks,
the configurations rank as they do on the generated networks.
`threads` is the fastest backend of `crt` on all four,
`single` takes 3.3 to 3.9 times as long,
against 4.7 to 5.7 times on the generated networks,
and `rayon` and `tokio` lie in between.
@dcg is slower than `threads` on `fft_8` and `fft_leveled`,
level with it on `fft_16`,
and 11% faster on `fft`.
The generated networks therefore stand in for large acyclic networks that do not wait on file access,
and the conclusions drawn from them in the following sections extend to that class.

The three monolithic filters behave like `zigbee`.
Each is a single actor between its sources and a sink that writes every sample to a file,
and `single` is the fastest configuration on all three,
2.1 to 2.4 times faster than @dcg,
against 2.1 times on `zigbee`.

Neither group covers networks with feedback loops,
and the two cyclic networks show that the results do not extend to them.
On `lms_lowlevel` and `dynroute`,
`single` is at least nine times faster than any other configuration,
and `rayon` is 140 and 210 times slower than `single`.
The cause lies in the structure of these networks rather than in the backends.
Each of their feedback loops holds a single token.
In `lms_lowlevel`,
the filter coefficients for the next sample depend on the error of the current one,
and in `dynroute`,
the gain correction does.
A loop therefore processes one sample at a time,
and the next sample can only enter once the previous one has gone round the whole loop.
This leaves almost no work to run in parallel,
and the parallel backends only add the cost of passing each token between threads.
The results of this chapter therefore apply to acyclic networks.
Cyclic networks whose loops hold several tokens at once were not measured.

== Baseline Comparison <Baseline>

@BaselineRyzen and @BaselineRpi give the wall time of every configuration on every network,
on the Ryzen machine and on the Raspberry Pi.
The sweeps in the sections that follow vary one constraint at a time,
in order to isolate how each backend behaves under it.
Three results stand out already here.

#figure(
  res.baseline-table(res.run("baseline", "ryzen")),
  caption: [Wall time in milliseconds at the default FIFO capacity and firing
    budget, on all 16 CPUs of the Ryzen machine.],
) <BaselineRyzen>

#figure(
  res.baseline-table(res.run("baseline", "rpi")),
  caption: [Wall time in milliseconds at the default FIFO capacity and firing
    budget, on all four cores of the Raspberry Pi.],
) <BaselineRpi>

The first is that on every one of the three large generated networks,
the `threads` backend of `crt` is faster than @dcg,
and it is faster on both machines.
On the Ryzen it needs 242 ms against 296 ms on `balanced`,
226 against 257 on `wide` and 139 against 199 on `pipeline`,
a margin of 1.14 to 1.43 times.
On the Raspberry Pi the margin is wider throughout,
1.41 to 1.70 times:
3958 ms against 5955 on `balanced`,
3884 against 5470 on `wide` and 1794 against 3041 on `pipeline`.
This is the central result of the comparison.
The safety guarantees and the abstractions that Rust provides are not paid for in throughput here:
on the networks large enough for the runtime to matter,
and on both an x86 desktop and an ARM embedded board,
the generated Rust program outperforms the generated C++ one.

Profiles of the `threads` configuration and of @dcg on `balanced`,
shown as flame graphs in @FlameDcg and @FlameCrt,
locate the difference.
Both programs spend most of their time in their channels,
and in absolute terms about the same:
the samples falling into channel code differ by less than 1%.
The difference lies in the scheduling loop and in the actors.
@dcg spends about 60% more samples in its scheduling loop,
most of them on acquiring the lock of an actor.
Its locks are one-byte flags declared next to each other,
so all 100 of them share two cache lines,
and every attempt of any worker to take any lock invalidates those lines for all other workers.
In `crt`,
each actor's `Mutex` lies next to the actor itself.
The actor code of @dcg outside its channels takes about 1.6 times as many samples as that of `crt`.
Both check their firing conditions against counters read once per call (@MeasurementProcedure),
so the difference lies in the code that fires the actions.
`crt` emits every action inline in the scheduling loop,
whereas @dcg calls a member function per action,
but the profiles alone do not attribute the difference to this or any other single cause.

#figure(
  image("../assets/figures/flamegraph-dcg-balanced.svg", width: 100%),
  caption: [Flame graph of DCG on `balanced`,
    with the frames of all actors merged into `Actor_*`.],
) <FlameDcg>

#figure(
  image("../assets/figures/flamegraph-crt-balanced.svg", width: 100%),
  caption: [Flame graph of the `threads` backend of `crt` on `balanced`,
    with the frames of all actors merged into `actor_*`.
    The channel operations are inlined into the actors and appear as inlined frames.],
) <FlameCrt>

The second is that `zigbee` inverts the ordering completely.
There the `single` backend,
which uses only one thread,
is the fastest configuration on both machines,
at 427 ms on the Ryzen against 620 ms for the next best and 898 ms for @dcg,
and at 3194 ms on the Pi against 4146 ms for the next best.
Every configuration that spreads the network over several threads is slower than the one that runs it on a single thread.
This follows from what the network is.
A chain of six actors offers little to run in parallel,
and the run is dominated by the formatted file access in its source and sink,
which admits no parallelism at all.
What the parallel backends contribute is therefore not overlap but contention,
and they contribute it in proportion to how hard they work at scheduling:
`rayon` on the Pi takes 9794 ms,
three times the `single` backend,
and `threads` on the Ryzen takes 1097 ms,
two and a half times.

The third concerns the typestate encoding, and it is that the encoding is free.
Of the 32 pairs of a backend with and without `--typestate`,
across both machines and all four networks,
none differs by more than 6.4% in either direction,
and 23 of them fall within one standard deviation of each other.
On the three generated networks the spread is narrower still:
every pair but one lies between 1.1% faster and 1.6% slower with the encoding.
The exception is `threads` on `wide` on the Pi, 6.4% faster with it,
where the plain measurement carries a standard deviation of 14% of its own mean and the difference is not separable from noise.
The one systematic effect is small and runs in the encoding's favour.
The `single` backend is faster with typestate on all six combinations of generated network and machine,
by 0.04% to 1.1%,
and in five of the six that margin is larger than the standard deviations involved,
since `single` is the most reproducible configuration measured.
Encoding the @fsm state of an actor in the type of its view therefore costs nothing in throughput,
which is what the encoding needs in order to be worth its compile-time guarantees,
narrow as they are (@Typestate).

== Core Scaling <CoreScaling>

The figures in this section vary the number of @cpu:pl a configuration is given while holding the @fifo capacity and the firing budget at their defaults.
Every one of them pairs the Ryzen machine in panel (a) with the Raspberry Pi in panel (b).
The section first discusses the wall time of the three generated networks,
then the speedup of every configuration over its own single-CPU time,
which hides how fast a configuration is and shows only how well it uses what it is given.
Where the two do not explain a result,
the @cpu time a run consumed and the number of @cpu:pl it kept busy are given as well,
both taken from the user and system time that `hyperfine` records alongside every measurement.
`zigbee` follows at the end of the section,
since it behaves differently from the other three networks.

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "balanced",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`balanced`: wall time over CPU count.],
) <CoresBalanced>

@CoresBalanced shows the wall time of `balanced`,
the default network of this chapter.
On the Ryzen,
`single` is flat at about 1170 ms,
since it uses only one @cpu however many it is given.
Every parallel configuration starts above it on one @cpu,
and all but `tokio` drop below it from two @cpu:pl on.
From there,
`threads` is the fastest configuration at every core count,
and on 16 @cpu:pl it needs 245 ms,
4.8 times less than `single`,
against 300 ms for @dcg,
451 ms for `rayon` and 531 ms for `tokio`.
Most of this gain is reached by eight @cpu:pl,
beyond which all curves flatten,
for reasons discussed below.
The Raspberry Pi shows the same picture on a slower scale.
`threads` again leads from two cores on and finishes at 4018 ms on four,
followed by `rayon` and @dcg at 5811 ms and 5994 ms,
while `tokio` remains slower than `single` even on all four cores.

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "wide",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`wide`: wall time over CPU count.],
) <CoresWide>

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "pipeline",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`pipeline`: wall time over CPU count.],
) <CoresPipeline>

@CoresWide and @CoresPipeline show the same measurement for `wide` and `pipeline`.
On the three generated networks the picture is largely consistent across networks and across machines.
Every parallel configuration falls behind `single` when it is restricted to one @cpu,
by 11% to 254% depending on the backend and the machine,
which is what it costs to start workers and hand firings to them.
`threads` has recovered that cost at two @cpu:pl in all six combinations of generated network and machine,
and `rayon` in five of the six,
the exception being `balanced` on the Pi,
where it needs three.
`tokio` is the outlier.
It needs four @cpu:pl to overtake `single` on `balanced` and `wide` on the Ryzen and on `pipeline` on the Pi,
and on `balanced` and `wide` on the Pi it never does,
finishing at 10442 ms against 8536 and at 8612 ms against 7949 on all four cores.
The `single` backend itself is flat,
between 0.99 and 1.01 times its own single-CPU time at every point of both axes,
which is what it should be,
since it never creates a worker and cannot use a second @cpu.
It therefore serves as a control:
its flatness is evidence that `taskset` is not perturbing the measurement and that the machines are not drifting over a sweep.

`threads` holds the lowest wall time of any configuration at full core count on all three networks and both machines.
Comparing it against @dcg shows the two machines pulling in opposite directions.
On the Ryzen the advantage is smallest at the ends of the axis and largest in the middle,
where @dcg needs 1.46 times as long on `balanced` at eight @cpu:pl,
narrowing to 1.22 times by 16.
On the Pi it runs the other way,
from 1.97 times at one core down to 1.49 at four on the same network.
The `pipeline` network is the one case where @dcg is ahead at all,
and only at the bottom of the axis,
where panel (a) of @CoresPipeline has the two curves on top of each other.
The lead is real but small:
858 ms against 880 ms at one @cpu and 430 ms against 457 ms at two,
separations of 2.5% and 6.4% across which the two sets of runs do not overlap.
It disappears by four @cpu:pl and is reversed to 1.46 times by eight.

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "balanced",
    metric: "speedup",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`balanced`: speedup over each configuration's own single-CPU time.],
) <CoresBalancedSpeedup>

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "wide",
    metric: "speedup",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`wide`: speedup over each configuration's own single-CPU time.],
) <CoresWideSpeedup>

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "pipeline",
    metric: "speedup",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`pipeline`: speedup over each configuration's own single-CPU time.],
) <CoresPipelineSpeedup>

The speedup of every configuration over its own single-CPU time is given in @CoresBalancedSpeedup,
@CoresWideSpeedup and @CoresPipelineSpeedup.
`threads` scales best of the four backends on five of the six combinations of network and machine,
the exception being `wide` on the Ryzen,
where `tokio` reaches 6.25 against its 5.56.
@dcg,
however,
scales better than `threads` on the Pi on all three networks,
up to a near-linear 3.89 on four cores for `balanced`,
although there it is slower in wall time at every core count.

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "balanced",
    metric: "work",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`balanced`: total CPU time,
    as a multiple of what the `single` backend spends on one CPU.],
) <WorkBalanced>

Those two shapes have the same cause,
which the speedup figures obscure.
@WorkBalanced gives the @cpu time each configuration spent on `balanced`,
as a multiple of what `single` spends on one @cpu.
Both runtimes keep every @cpu they are given busy,
so the gap between them widens where the @cpu time of @dcg grows faster than that of `threads`,
and narrows where it grows more slowly.
On the Ryzen,
the @cpu time of @dcg rises from 1.35 to 2.65 times the serial @cpu time over the first eight @cpu:pl,
that of `threads` only from 1.24 to 1.79,
and the gap widens.
On the @smt siblings beyond,
`threads` adds more @cpu time than @dcg,
and the gap narrows again.
On the Pi,
the line of @dcg is flat:
it spends 2.8 times the serial @cpu time at every core count from one to four,
and converts almost all of the added cores into wall time,
which is where its near-linear 3.89 comes from.
`threads` rises instead,
from 1.4 to 1.8 across the same four cores,
so it gives back part of each core it is handed.
@dcg scales better on that machine because it starts from a far worse serial time,
not because it ends at a better parallel one;
panel (b) of @CoresBalanced has it behind at every core count.
A speedup curve rewards a slow baseline,
and the two views have to be read against each other for this reason.

Simultaneous multithreading contributes little on the Ryzen,
which is the flattening that every curve in the left-hand panels shows beyond the middle of the axis.
The first eight @cpu:pl there are distinct physical cores and the second eight are their @smt siblings,
and going from 8 to 16 buys `threads` between 1.06 and 1.17 across the three networks,
against the 4.77 to 5.93 that the first eight cores buy.
`rayon` is slower with the siblings than without them on two of the three networks,
which is the downturn at the right of @CoresWide and @CoresPipeline.
@dcg makes the most of them,
1.29 on `balanced`,
which is part of why its deficit narrows at the right-hand end of that axis.
The upper half of the ideal line in the speedup figures was therefore never reachable,
and the gap to it there should not be read as headroom.

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "zigbee",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`zigbee`: wall time over CPU count.],
) <CoresZigbee>

`zigbee` behaves the opposite way.
@CoresZigbee shows that no configuration gets meaningfully faster with more @cpu:pl,
and on the Ryzen,
every parallel configuration gets slower.
`single` needs about 430 ms at every point,
while `threads` rises from 480 ms on one @cpu to 1090 ms on 16,
`rayon` from 530 ms to 990 ms
and @dcg from 423 ms to 897 ms.
`tokio` rises least,
to 626 ms.
The two runtimes also fail differently in shape,
which panel (a) makes plain.
@dcg steps:
it doubles between one @cpu and two and is then flat to the end of the axis,
so what it pays is the cost of having distributed the actors over more than one thread at all,
not the cost of the threads it adds afterwards.
`crt` ramps instead,
`threads` climbing steadily to 2.3 times its single-CPU time by 16,
in proportion to the number of workers competing.

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "zigbee",
    metric: "speedup",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`zigbee`: speedup over each configuration's own single-CPU time.],
) <CoresZigbeeSpeedup>

The Raspberry Pi is milder about the same network,
as panel (b) of @CoresZigbee shows.
`threads` and `tokio` stay flat across its four cores and only `rayon` collapses,
to 2.27 times its own single-core time.
A slower core reaches the end of a firing later,
so the queues it polls are less often empty,
and the contention that dominates the Ryzen has less opportunity to develop.
@CoresZigbeeSpeedup summarises both machines:
apart from `threads` on the Pi,
which stays between 1.02 and 1.04,
no parallel configuration reaches a speedup above 1 on any number of @cpu:pl beyond one.

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "zigbee",
    metric: "cpu",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`zigbee`: CPUs kept busy,
    from user plus system time over wall time.
    `threads` and DCG lie on the reference line,
    which marks every given CPU being busy for the whole run.],
) <CpuZigbee>

#figure(
  kind: image,
  placement: auto,
  res.pair-plot(
    "core-scaling",
    network: "zigbee",
    metric: "work",
    ticks: (ryzen: (1, 4, 8, 12, 16)),
  ),
  caption: [`zigbee`: total CPU time,
    as a multiple of what the `single` backend spends on one CPU.],
) <WorkZigbee>

The @cpu time explains why.
In @CpuZigbee the `threads` and @dcg curves sit on the reference line:
whatever number of @cpu:pl they are given,
they keep all of them busy for the whole run,
up to 15.8 of the 16 on the Ryzen.
@WorkZigbee turns that into the @cpu time it costs,
and the vertical scale is the finding:
at 16 @cpu:pl the two spend 41 and 34 times the @cpu time of `single`,
and @CoresZigbee has already shown that they take longer in wall time for it.
That work is not overlap,
because there is none to be had in a chain of six actors,
and it is not blocking either,
since a blocked thread would not accumulate the time.
It is scheduler polling:
the workers hold their @cpu:pl while they look for firings that the network cannot supply.
This holds for `threads` as well,
although its workers yield after a round without firings (@ThreadsBackend),
because a yield returns at once when no other thread is ready to run.
`tokio` is the exception and the reason is architectural.
Its curve in @CpuZigbee leaves the reference line after four @cpu:pl and flattens at about 5.4 however many it is given,
because its workers park rather than spin,
and it is correspondingly the least bad of the parallel configurations in @CoresZigbee.

One caveat applies to reading the middle of the Ryzen axis.
`tokio` is the noisiest configuration there:
its `wide` measurement at 12 @cpu:pl is 453 ms with a standard deviation of 108 ms, 23.8% of the mean,
and it stays between 6% and 8% at 8, 10 and 14 @cpu:pl while sitting below 2% at either end of the axis.
The local maxima visible in its curves there are within that spread and should not be read as structure.
Noise of that size is rare elsewhere.
Of the 1562 measurements in this chapter, 25 have a standard deviation above 9% of their mean,
and 16 of those are on the Raspberry Pi,
most of them on `zigbee`, where the file access makes every configuration noisy,
from 4.1% to 10.6% across its core sweep.


== FIFO Capacity Scaling <CapScaling>

The figures in this section vary the capacity of every channel from 64 to 8192 tokens at full core count,
with the firing budget at its default.
@dcg receives the same capacity through its option `-s`.

On the Ryzen,
larger channels help every configuration,
but by very different amounts.
From 64 to 8192 tokens,
`single` and `threads` become 1.2 to 4.9 times faster across the three generated networks,
@dcg 1.9 to 8.2 times,
`tokio` 2.9 to 6.9 times
and `rayon` 11 to 18 times.
The capacity acts as a second firing budget,
since an actor stops firing once its outputs are full,
however large its budget (@RateAnalysis).
In `rayon`,
a superstep can therefore advance an actor by at most one channel's worth of tokens,
and with small channels the barrier dominates as it does with a small budget:
`balanced` needs 6263 ms at 64 tokens and 348 ms at 8192.
In `tokio`,
the capacity bounds the size of the chunks,
so small channels mean many small sends.
`threads` stays ahead of @dcg at every capacity,
by 1.02 to 2.02 times,
and reaches its best time between 1024 and 4096 tokens,
while @dcg still improves slightly up to 8192.

The Raspberry Pi behaves differently.
There,
@dcg hardly depends on the capacity and is fastest at 256 or 512 tokens.
At the smallest capacities,
it beats every configuration of `crt`:
at 64 tokens,
it needs 6515 ms on `balanced` against 8006 ms for `threads`,
and 5809 ms on `wide` against 11000 ms.
The channels of `crt` need more room because they publish their indices once per call of `schedule` rather than after every token (@BatchedCommit).
A producer whose channel is full has to wait until the consumer has run and committed,
so with small channels,
actors wait for each other more often,
which the four slower cores of the Pi absorb less well than the Ryzen.
From 512 or 1024 tokens on,
`threads` is ahead again,
by up to 1.64 times on `balanced`.
Beyond 1024 to 2048 tokens,
both generators slow down again on the Pi,
most clearly `threads` on `pipeline`,
with 1625 ms at 512 tokens and 2678 ms at 8192,
presumably because the channels no longer fit into the caches.
`crt` is affected more,
since its tokens are 64-bit integers where @dcg uses 32-bit ones (@TypeTable),
so the same capacity occupies twice the memory.
On `zigbee`,
the capacity matters little for any configuration but `rayon`,
for the reasons discussed in @CoreScaling.

#figure(
  kind: image,
  res.pair-plot("cap-scaling", network: "balanced", yscale: "log"),
  caption: [`balanced`: wall time over FIFO capacity at full core count.
    Note the logarithmic time axis.],
) <CapBalanced>

#figure(
  kind: image,
  res.pair-plot("cap-scaling", network: "wide", yscale: "log"),
  caption: [`wide`: wall time over FIFO capacity at full core count.
    Note the logarithmic time axis.],
) <CapWide>

#figure(
  kind: image,
  res.pair-plot("cap-scaling", network: "pipeline", yscale: "log"),
  caption: [`pipeline`: wall time over FIFO capacity at full core count.
    Note the logarithmic time axis.],
) <CapPipeline>

#figure(
  kind: image,
  res.pair-plot("cap-scaling", network: "zigbee", yscale: "log"),
  caption: [`zigbee`: wall time over FIFO capacity at full core count.
    Note the logarithmic time axis.],
) <CapZigbee>

== Firing Budget Scaling <BudgetScaling>

The figures in this section vary the firing budget of @FiringLoop from 1 to 4096 at full core count,
with the capacity at its default.
@dcg has no firing budget and is not part of this sweep;
its baseline times from @Baseline serve as the reference.

Every configuration becomes faster as the budget grows,
up to about 256 to 1024 firings,
and none gains from going beyond the default:
at 4096,
every configuration lies within 2% of its time at 1024,
except `tokio` on `pipeline` on the Pi,
which is 9% slower.
Small budgets are expensive everywhere.
At a budget of 1,
`threads` is 7.5 to 64 times slower than at the default across the generated networks and both machines,
`tokio` 7.2 to 15 times,
and `rayon` 20 to 467 times,
which on `wide` on the Pi did not even finish within the timeout.
Even `single` slows down 3.9 to 12 times,
since every call of `schedule` repeats the setup of the counters while firing only once.
`tokio` is the least sensitive of the parallel backends,
because its tasks call `schedule` in a loop until nothing fires (@TokioListing),
so the budget only bounds the size of a chunk,
not how long a task keeps its thread.
`rayon` is the most sensitive,
because every superstep ends at the barrier,
as discussed in @ExecutionBackends.

`threads` overtakes @dcg from a budget of 256 on the Ryzen,
and from 64 on the Pi,
except on `wide`,
where it needs the default of 1024.
A budget below the default is better in a few cases,
all of them on `zigbee` or on the Pi:
`rayon` on `zigbee` on the Pi needs 5171 ms at 256 and 9707 ms at 1024,
and `threads` on `zigbee` on the Ryzen 990 ms against 1099 ms.
In a chain like `zigbee`,
a large budget lets the one busy actor run long while the others wait,
at the barrier in `rayon` and for its tokens in `threads`.
The default of 1024 is therefore a good choice for throughput on the generated networks,
but not a universal optimum.

#figure(
  kind: image,
  res.pair-plot("budget-scaling", network: "balanced", yscale: "log"),
  caption: [`balanced`: wall time over the firing budget at full core count.
    Note the logarithmic time axis.],
) <BudgetBalanced>

#figure(
  kind: image,
  res.pair-plot("budget-scaling", network: "wide", yscale: "log"),
  caption: [`wide`: wall time over the firing budget at full core count.
    Note the logarithmic time axis.],
) <BudgetWide>

#figure(
  kind: image,
  res.pair-plot("budget-scaling", network: "pipeline", yscale: "log"),
  caption: [`pipeline`: wall time over the firing budget at full core count.
    Note the logarithmic time axis.],
) <BudgetPipeline>

#figure(
  kind: image,
  res.pair-plot("budget-scaling", network: "zigbee", yscale: "log"),
  caption: [`zigbee`: wall time over the firing budget at full core count.
    Note the logarithmic time axis.],
) <BudgetZigbee>

== Discussion <Discussion>

The central question of this thesis is whether the guarantees of Rust have to be paid for in performance when it is used as the target of dataflow code generation.
The measurements answer it in the negative.
The `threads` backend,
which reproduces the scheduling of @dcg,
is faster than @dcg on all three generated networks on both machines,
by 1.14 to 1.43 times on the Ryzen and 1.41 to 1.70 times on the Raspberry Pi,
while its generated code contains no `unsafe` outside the native interface and is free of data races by construction.
The difference does not come from Rust being faster than C++ as such.
The channels of both generators cost about the same,
and the advantage of `crt` lies in a scheduler whose locks do not share cache lines and in actors that do less work per firing.
What Rust adds is that the first version of @dcg's channels,
which lost tokens through a data race,
could not have been expressed in safe code.
The typestate encoding,
which moves the @fsm state of an actor into its type,
costs nothing measurable once the actor is no longer moved on every firing (@Typestate).

No backend is best everywhere.
`threads` is the fastest configuration on every generated network at full core count,
but it keeps every @cpu busy whether or not there is work,
and on a narrow network such as `zigbee` it is slower than running on a single thread.
`single` is the most efficient in @cpu time and the fastest on `zigbee`,
which makes it the natural choice for small networks and for embedded systems where energy matters more than latency.
`tokio` uses idle @cpu:pl least,
since its tasks wait instead of polling,
and it scales best on `wide` on the Ryzen,
but on the Raspberry Pi it is the slowest configuration on `balanced` and `wide`,
slower even than `single`.
`rayon` gains the guarantee that no actor is ever locked from the borrow checker,
but pays for it with a barrier per superstep,
which makes it the most sensitive configuration to both the channel capacity and the firing budget.
Because all four backends share the same actor code and port interface,
choosing between them is a matter of a command line option,
and the choice can follow the shape of the network and the target machine.
