#import "assets/variables.typ": *
#import "assets/abbreviations.typ": abbreviations
#import "@preview/glossarium:0.5.10": make-glossary, print-glossary, register-glossary

#let chapter-word = state("chapter-word", "Chapter")

// PDF Metadata
#set document(title: title, author: author)

// language and size
#set text(lang: "en", size: 11pt)
#show "C++": box

// layout: a4, asymmetric with bindingoffset (equal to latex template)
#set page(
  paper: "a4",
  margin: (top: 35mm, bottom: 40mm, inside: 40mm, outside: 40mm),
  binding: left,
  numbering: "i",
  header: context {
    let p = here().page()
    // Empty pages inserted by cleardoublepage -> no header
    if _is-blank-page(p) { return none }
    // First page of chapter has no header
    let chapter-here = query(heading.where(level: 1)).filter(h => (
      h.location().page() == p
    ))
    if chapter-here.len() > 0 { return none }
    let chapters = query(heading.where(level: 1).before(here()))
    if chapters.len() == 0 { return }
    let chapter = chapters.last()
    if chapter.numbering == none { return }
    let chapter-nums = counter(heading).at(chapter.location())
    let word = chapter-word.at(chapter.location())
    // Show subchapter on odd pages, otherwise chapter
    let mark = if calc.odd(p) {
      let sections = query(heading.where(level: 2)).filter(s => {
        let loc = s.location()
        if loc.page() < chapter.location().page() { return false }
        if loc.page() < p { return true }
        // This is a bit approximative, 50mm is the margin on top (40mm) and one line for header(10mm)
        // used to detect whether the chapter starts at the top of the page and the new subchapter has to
        // be displayed on odd pages, otherwise it showed the previous subchapter.
        if loc.page() == p and loc.position().y < 50mm { return true }
        false
      })
      if sections.len() > 0 {
        let section = sections.last()
        let section-nums = counter(heading).at(section.location())
        [#numbering(section.numbering, ..section-nums) #section.body]
      } else {
        [#word #numbering(chapter.numbering, ..chapter-nums): #chapter.body]
      }
    } else {
      [#word #numbering(chapter.numbering, ..chapter-nums): #chapter.body]
    }
    stack(
      align(
        if calc.even(p) { left } else { right },
        text(size: 0.9em, mark),
      ),
      v(0.3em),
      line(length: 100%, stroke: 0.4pt),
    )
  },
  footer: context {
    let p = here().page()
    // Empty pages inserted by cleardoublepage -> no footer
    if _is-blank-page(p) { return none }
    let elems = query(heading.where(level: 1).before(here()))
    if elems.len() == 0 { return none }
    let h = elems.last()
    if h.numbering == none and h.location().page() != p { return none }
    let n = counter(page).display()
    stack(
      line(length: 100%, stroke: 0.4pt),
      v(0.3em),
      align(
        if calc.even(p) { left } else { right },
        text(size: 0.9em, n),
      ),
    )
  },
)

// paragraph layout
#set par(
  leading: 0.55em,
  spacing: 0.55em,
  first-line-indent: 1.8em,
  justify: true,
)

// Heading spacing
#show heading: set block(above: 1.4em, below: 1em)

// chapter style
#show heading.where(level: 1): it => context {
  counter(figure.where(kind: image)).update(0)
  counter(figure.where(kind: table)).update(0)
  counter(figure.where(kind: raw)).update(0)
  if it.numbering != none {
    let nums = counter(heading).at(it.location())
    let word = chapter-word.get()
    v(1.5em)
    block(spacing: 0pt, text(size: 1.7em, weight: "bold")[#word #numbering(
        it.numbering,
        ..nums,
      ) #h(0.6em) #it.body])
    v(1.2em)
  } else {
    v(0.8em)
    block(spacing: 0pt, text(size: 1.5em, weight: "bold")[#it.body])
    v(0.6em)
  }
}

// Captions in small letters, italic and label in bold (equal to Latex)
#show figure.caption: it => block[
  #set text(size: 0.9em, style: "italic", fill: luma(50))
  *#it.supplement #context it.counter.display(it.numbering):*
  #it.body
]

// Table caption at top
#show figure.where(kind: table): set figure.caption(position: top)

// Extend spacing around figures etc.
#show figure: set block(above: 1.8em, below: 1.8em)
#set figure(gap: 1em)

#show: make-glossary
#register-glossary(abbreviations)

// Code listings style:
// - tab=4
// - Keywords bold, comments in italic and blue defined in theme file
// - Additional CAL synthax file, as example for other not common languages
#set raw(
  tab-size: 4,
  theme: "assets/codestyle.tmTheme",
  syntaxes: "assets/cal.sublime-syntax",
)
#show raw: set text(
  font: ("JetBrainsMono NF", "JetBrains Mono"),
  features: (calt: 0),
)
#show raw.where(block: true): it => align(left, block(
  width: 100%,
  breakable: false,
  inset: 8pt,
  stroke: 0.5pt + luma(180),
  fill: luma(248),
  text(size: 0.9em, it),
))
// Linenumbers in listings
#show raw.where(block: true): it => {
  show raw.line: l => {
    box(width: 2em, align(right, text(fill: luma(140), str(l.number))))
    h(0.8em)
    l.body
  }
  it
}

// Title page etc.
#include "assets/cover.typ"
#include "assets/eigenständigkeitserklärung.typ"
#include "chapters/abstract.typ"

// ToC: Chapter-level entries bold
#show outline.entry: set par(first-line-indent: 0pt)
#show outline.entry.where(level: 1): it => {
  if it.element.func() != heading { return it }
  v(0.8em, weak: true)
  let page-num = counter(page).at(it.element.location()).first()
  link(it.element.location(), strong({
    if it.element.numbering != none {
      let nums = counter(heading).at(it.element.location())
      [#numbering(it.element.numbering, ..nums).]
      h(0.8em)
    }
    it.element.body
    h(1fr)
    str(page-num)
  }))
}

#cleardoublepage
#outline(indent: auto, depth: 3, title: [Contents])

// Pagenumbers to arabic, chapter numbering enabled
#cleardoublepage
#set page(numbering: "1")
#counter(page).update(1)
#set heading(
  numbering: "1.1",
  supplement: it => if it.depth == 1 { [Chapter] } else { [Section] },
)
#set math.equation(numbering: "(1)")

// Figures/Tables/Listings numbered per chapter: 5.1, 5.2, ... and A.1 in the appendix
#let chapter-figures(body, pattern: "1.1") = context {
  let chapter = counter(heading).get().first() + 1
  set figure(numbering: n => numbering(pattern, chapter, n))
  body
}

#chapter-figures(include "chapters/introduction.typ")
#cleardoublepage
#chapter-figures(include "chapters/background.typ")
#cleardoublepage
#chapter-figures(include "chapters/related_work.typ")
#cleardoublepage
#chapter-figures(include "chapters/implementation.typ")
#cleardoublepage
#chapter-figures(include "chapters/evaluation.typ")
#cleardoublepage
#chapter-figures(include "chapters/conclusion.typ")

// List of Figures/Listings/Tables; only if they contain elements
#show outline: set heading(numbering: none, outlined: true)
#context if query(figure.where(kind: image)).len() > 0 {
  cleardoublepage
  outline(target: figure.where(kind: image), title: "List of Figures")
}
#context if query(figure.where(kind: raw)).len() > 0 {
  cleardoublepage
  outline(target: figure.where(kind: raw), title: "List of Listings")
}
#context if query(figure.where(kind: table)).len() > 0 {
  cleardoublepage
  outline(target: figure.where(kind: table), title: "List of Tables")
}

#cleardoublepage
#[
  #set heading(numbering: none)
  = List of Abbreviations
  #print-glossary(abbreviations, show-all: true, disable-back-references: true)
]

// Appendix
#cleardoublepage
#chapter-word.update("Appendix")
#counter(heading).update(0)
#set heading(
  numbering: "A.1",
  supplement: it => if it.depth == 1 { [Appendix] } else { [Section] },
)
#chapter-figures(include "chapters/appendix.typ", pattern: "A.1")

// Bibliography
#cleardoublepage
#show bibliography: set heading(numbering: none)
#bibliography("assets/references.bib", style: "ieee")
