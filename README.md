# Efficient Rust Code Synthesis from Dataflow Models

Master's thesis by Max Erdelmeier, RPTU Kaiserslautern-Landau.

Dataflow models such as RVC-CAL describe a program as a network of independent actors that communicate only through token channels.
Hardware that executes such models natively is rare, so running them on ordinary von Neumann processors means compiling them.
Since writing and maintaining compilers is hard, transpilation to a language with an existing compiler is the typical route taken.
Existing generators for this - [Orcc](https://github.com/orcc/orcc) and [Dataflow_Code_Generator](https://github.com/Graukolos/Dataflow_Code_Generator) mainly target C and C++.

This thesis adds Rust as a target. The goal is not just to emit working code, but to emit
code that keeps what makes Rust worth targeting: memory safety, the
network's inherent parallelism expressed through real multithreading, without data racese, and a generated project that drops into Cargo like any other
dependency. Several execution strategies are implemented and compared against each other
and against the existing C and C++ backends, in code generation performance, runtime and
memory footprint of the generated code, and generated code and binary size.

## Contents

- [topic.pdf](topic.pdf) — the initial topic description that started the thesis
- [crt](crt) — the implementation: `crt`, the RVC-CAL to Rust compiler
  (submodule, [Graukolos/crt](https://github.com/Graukolos/crt))
- [thesis.pdf](thesis.pdf) — the thesis itself

Build and usage instructions for `crt` are in [crt/README.md](crt/README.md).
