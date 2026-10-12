#import "../assets/variables.typ": cleardoublepage

#cleardoublepage

#heading(outlined: false, numbering: none)[Abstract]

#v(2em)

#align(center)[
  #box(width: 70%)[
    #set align(left)
    Dataflow models describe programs as networks of actors that communicate only through FIFO channels,
    which makes their parallelism explicit.
    Existing toolchains usually make such networks executable by transpiling them to C or C++.
    This thesis investigates Rust as a target instead,
    aiming to gain its memory safety guarantees,
    data race freedom and modern build tooling without losing performance.
    It presents `crt`, a transpiler from RVC-CAL to Rust,
    and explores four execution backends:
    single-threaded and multi-threaded round robin scheduling,
    bulk-synchronous supersteps with Rayon,
    and one asynchronous task per actor with Tokio.
    These are complemented by four FIFO implementations,
    an optional typestate encoding of actor state machines and a compatibility interface with native C functions.

    The generated programs are compared against the C++ generator DCG on an embedded ARM board and an x86 desktop.
    The main result is that the safety guarantees of Rust need not be paid for in throughput:
    on the three large test networks, the multi-threaded backend is 14% to 70% faster than DCG.
    The optional typestate encoding costs no measurable throughput either,
    so its compile-time guarantees come for free.
    On an IO-bound network with little parallelism, however,
    the single-threaded backend outperforms all others by a wide margin.
  ]
]

#v(1fr)

#pagebreak()

#heading(outlined: false, numbering: none)[Zusammenfassung]

#v(2em)

#align(center)[
  #box(width: 70%)[
    #set align(left)
    #set text(lang: "de")
    #show regex("Backends?|Scheduling|Robin|Threads?|Threaded"): set text(hyphenate: false)
    Datenflussmodelle beschreiben Programme als Netzwerke von Aktoren,
    die ausschließlich über FIFO-Kanäle kommunizieren,
    wodurch ihre Parallelität explizit wird.
    Bestehende Werkzeuge machen solche Netzwerke meist ausführbar,
    indem sie sie nach C oder C++ übersetzen.
    Diese Arbeit untersucht stattdessen Rust als Zielsprache,
    mit dem Ziel, Memory Safety, Freiheit von Data Races und moderne Build-Werkzeuge zu gewinnen,
    ohne Leistung einzubüßen.
    Sie stellt `crt` vor, einen Transpiler von RVC-CAL nach Rust,
    und erprobt vier Execution-Backends:
    Round-Robin-Scheduling mit einem oder mehreren Threads,
    Bulk-Synchronous-Supersteps mit Rayon
    sowie einen asynchronen Task pro Aktor mit Tokio.
    Ergänzt werden diese durch vier FIFO-Implementierungen,
    eine optionale Typestate-Kodierung der Zustandsautomaten der Aktoren und eine Kompatibilitätsschnittstelle zu nativen C-Funktionen.

    Die erzeugten Programme werden auf einem eingebetteten ARM-Board und einem x86-Desktop mit dem C++-Generator DCG verglichen.
    Das zentrale Ergebnis ist, dass die Sicherheitsgarantien von Rust nicht mit Durchsatz bezahlt werden müssen:
    Auf den drei großen Testnetzwerken ist das Multi-Threaded-Backend um 14~% bis 70~% schneller als DCG.
    Auch die optionale Typestate-Kodierung kostet keinen messbaren Durchsatz,
    ihre Garantien zur Übersetzungszeit sind also kostenlos zu haben.
    Auf einem IO-lastigen Netzwerk mit wenig Parallelität übertrifft jedoch das Single-Threaded-Backend alle anderen deutlich.
  ]
]

#v(1fr)
