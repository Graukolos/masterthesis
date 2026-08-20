= Implementation

== Overview

=== Performance Comparisons

=== Deliberate Limitations

== Scaffolding

=== Reusing the Lexer, Parser and Network Reader of DCG

=== Command line interface

=== Class Path Resolution and Imported Units

== Code Emission Infrastructure

=== Layout of the Generated Project

=== Emission, Parse-Back and Formatting

=== Identifier Mangling and Name Hygiene

=== Mapping CAL Types to Rust Types

=== Shared Declarations: Constants, Functions and Procedures from Units

== Translating Actors

=== Actor State: Parameters, Variables and Port Fields

=== Expressions

=== Statements and Control Flow

=== Actions: Input Patterns, Guards and Output Expressions

=== Static Rate Analysis and Firing Conditions

=== Peeking: Evaluating Guards Without Consuming

=== Action Selection Under Priorities

=== FSM Schedules as a State Field

=== Typestate FSMs: Lifting the State into the Type System

=== The Initialize Action

=== The Firing Loop and the Firing Budget

=== Native Functions and Procedures

=== The orcc Compatibility Layer

== Channels and Ports

=== The Port Interface Shared by All Backends

=== Single-Threaded Channels: Ring of Cells

=== Lock-Free SPSC Ring Buffers

=== The Slot Abstraction: Atomics and the Locking Fallback

=== Batched Transfers and Deferred Commit

=== Structural Restrictions: Fan-Out and Multiple Producers

== Execution Backends

=== Single-Threaded Round Robin

=== Multi-Threaded Round Robin

=== Bulk-Synchronous Supersteps with Rayon

=== One Asynchronous Task per Actor

=== Comparison of the Scheduling Models

== Properties of the Generated Code

=== Confinement of Unsafe Code to the Native Interface

=== Data-Race Freedom

=== Progress, Blocking and Termination
