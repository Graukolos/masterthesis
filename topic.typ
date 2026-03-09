#align(center)[= Topic Description]

== Problem Setting
Because hardware that can natively execute dataflow models isn't exactly common, we want to be able to execute them on standard von Neumann processors.
Since we essentially have the "source code" for a dataflow program, we could write a compiler toolchain from a dataflow model representation such as CAL to some intermediate representation or directly to machine instructions.
However, maintaining a complete compiler toolchain is a lot of work, so instead we want to make use of an existing toolchain.

== Previous Solutions
There are two existing transpilers that take CAL+XDF networks and produce code in a variety of languages:
1. #link("https://sourceforge.net/projects/orcc/", )[Orcc]
2. #link("https://github.com/Florian233/Dataflow_Code_Generator")[Dataflow_Code_Generator]

Orcc provides code backends for C, Jade, LLVM (I assume they mean LLVM-IR) in addition to some simulation and hardware description backends. Orcc is rather unmaintained, the last release was in 2014 and the last bug fix commits in 2018.

Dataflow_Code_Generator targets C and C++ and is itself written in C++ instead of Java like Orcc

== Task
The goal of the thesis to be able to generate Rust code from CAL+XDF networks.
Since the main selling points for Rust are memory safety, "fearless" concurrency, suitability to embedded environments and modern tooling for dependency management,
the generated code should actually provide these things:
- as little unsafe code as possible (ideally none at all)
- using the inherent parallelism of dataflow networks through multithreading
- be usable on no_std environments such as microcontrollers
- be easy to integrate with cargo to be included in larger projects

The result should be compared to the Orcc C backend and Dataflow_Code_Generator's C and C++ backends (at least) in the following areas:
- Code generation performance
- Performance and memory footprint of the generated code
- Size of the generated code and the resulting binary

== Methods and Tools
In order to focus on code generation, the easiest way to build this is likely to take Dataflow_Code_Generator and add an additional code generation backend.
This allows us to keep the optimization stages, but raises the question if the backend should be written in C++ or Rust.
C++ would be easier to integrate with the existing codebase, but since I have more experience working with Rust than with C++, I will likely take that route.

For multithreading there are several possible options, ideally I would implement them all and compare the results:
- Custom implementation that uses Rusts mpsc channels for message passing and actors just block on their inputs
    - scheduling would be handled by the OS, which may or may not be an advantage depending on the OS and scheduler in use
    - may struggle with high actor counts, as we would have to spawn one thread per actor
    - possibly bad performance because we have to perform a lot of context switches
- Custom implementation using stack based green threads with the same concept as above
    - scheduling would depend on the green thread runtime in use (async-std or tokio)
    - actor count would be limited by stack size, but even with default stack sizes on linux we're talking about \~65000 actors (8MB stack size / 128B register file size on x86)
    - very few context switches, which should lead to better performance than the naive implementation above
- Batch processing with rayon either iterating over all actors, or all available tokens
    - This would eliminate most blocking and synchronization, but would cost us some redundant operations for polling
    - Actor count would only be limited by heap size, so pretty much endless
    - Might be imperformant for highly sequential workloads, because we need to check every actor before applying state changes, but for parallel workloads I suspect this solution to be the best one

For the no_std backend, I suggest using async with the #link("https://embassy.dev/")[embassy] framework,
because that way we can still use multithreading and can target a wide range of microcontrollers.
(Also, I have a RP2040 and RP2035 that we can benchmark this with)

In general I would try to use one struct per Actor variant, with differences in ports or actions represented by generics where possible.
This could allow for smaller code size than the C++ backend.