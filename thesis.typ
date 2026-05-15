#set page(
  margin: (top: 35mm, bottom: 40mm, x: 40mm),
  footer: context [
    #set align(right)
    #counter(page).display("1")
  ],
)

#set par(
  leading: 0.55em,
  spacing: 0.55em,
  first-line-indent: 1.8em,
  justify: true,
)

#show heading: set block(above: 1.4em, below: 1em)

#set document(
  title: "Efficient Rust Code Synthesis from Dataflow Models",
  author: ("Max Erdelmeier", "Florian Krebs", "Prof. Dr. Klaus Schneider"),
)

#include "chapters/cover.typ"
#include "chapters/eigenständigkeitserklärung.typ"
#include "chapters/abstract.typ"

#pagebreak(to: "odd", weak: true)
#outline()

#set heading(numbering: "1.1")

#include "chapters/introduction.typ"
#include "chapters/background.typ"
#include "chapters/related_work.typ"
#include "chapters/implementation.typ"
#include "chapters/evaluation.typ"
#include "chapters/conclusion.typ"

#pagebreak()
#show outline: set heading(numbering: "1.1", outlined: true)
#outline(target: figure, title: "List of Figures")

#pagebreak()
= Appendix

#pagebreak()
#show bibliography: set heading(numbering: "1.1")
#bibliography("references.bib")
