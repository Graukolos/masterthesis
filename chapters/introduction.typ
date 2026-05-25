#pagebreak(to: "odd", weak: true)
= Introduction
Modern software systems are expected to exploit the increasing amount of hardware parallelism while remaining portable, maintainable, and reusable across a wide range of target platforms. Achieving these goals simultaneously is challenging. Optimizations that maximize performance on a specific architecture, such as architecture-dependent SIMD instructions or specialized threading models, often reduce portability and increase implementation complexity.

The Dataflow Model of Computation (MoC) addresses these challenges by expressing programs as directed graphs that expose inherent parallelism explicitly. In a dataflow network, computational units called actors communicate exclusively through FIFO channels that transport data tokens between actors. Since actors only interact through these channels, independent actors can execute concurrently without requiring the programmer to manually coordinate synchronization or scheduling.

Besides enabling parallel execution, the dataflow paradigm provides additional structural advantages. The graphical representation improves comprehensibility and simplifies debugging and verification. Furthermore, actors and subnetworks naturally form modular components with clearly defined interfaces, encouraging reuse and scalable system design. Due to these properties, dataflow-based approaches are widely used in domains such as digital signal processing, multimedia processing, and embedded systems, where deterministic parallel execution and predictable communication behavior are particularly important.

Although dataflow networks can be executed using interpreters or virtual machines, compiled implementations generally provide significantly better runtime performance and lower overhead. Developing and maintaining dedicated compiler infrastructures, however, is costly and requires substantial engineering effort. In particular, supporting multiple hardware targets, such as general-purpose processors, GPUs, FPGAs, or ASICs, often demands several backend implementations.

To avoid these challenges, many existing projects use _transpilation_ instead of direct compilation. In this approach, dataflow descriptions are translated into established general-purpose programming languages whose mature compiler ecosystems can then be reused. Common target languages include C and C++, as well as High-Level Synthesis (HLS) languages for hardware generation.

The Rust programming language offers an attractive alternative target for dataflow code generation. Rust combines performance comparable to C and C++ with strong compile-time guarantees for memory safety and thread safety. Its ownership and borrowing model prevents common concurrency issues such as data races without introducing garbage collection overhead. Additionally, Rust provides modern abstractions for asynchronous and parallel programming while still allowing low-level control over memory layout and execution behavior.

This thesis investigates the synthesis of efficient Rust code from dataflow models. The objective is to explore how dataflow semantics can be mapped onto Rust’s concurrency and ownership model while preserving both performance and safety guarantees. The work focuses on the design and implementation of a transpilation-based approach that generates executable Rust programs from dataflow descriptions and evaluates different execution strategies and runtime environments.

== New Contributions
The primary contributions of this thesis are as follows:
#v(1em)
- The design of a transpilation framework for generating Rust code from dataflow models.
- The implementation of compile-time backends based on different Rust concurrency frameworks, including Rayon and Tokio.
- An investigation of portability and lightweight execution through support for no_std environments.
- An evaluation of the generated implementations with respect to performance, modularity, and scalability.
- A discussion of the language features that differentiate Rust from C and C++, their possible uses for transpilation of dataflow-based systems.

== Outline of the Thesis
