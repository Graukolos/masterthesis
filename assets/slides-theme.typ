#let accent = rgb("#042C58")
#let muted = luma(110)
#let light = luma(235)

#let short-title-state = state("short-title", none)

#let _total-main() = {
  let appendix = query(<appendix>)
  if appendix.len() > 0 {
    counter(page).at(appendix.first().location()).first() - 1
  } else {
    counter(page).final().first()
  }
}

#let _header = context {
  let sections = query(heading.where(level: 1).before(here()))
  if sections.len() == 0 { return none }
  set text(size: 0.6em, fill: muted)
  sections.last().body
}

#let _footer = context {
  let n = counter(page).get().first()
  let total = _total-main()
  let in-appendix = n > total
  set text(size: 0.6em, fill: muted)
  stack(
    spacing: 0.5em,
    if not in-appendix {
      box(width: 100%, height: 2pt, fill: light, align(left, box(
        width: 100% * n / total,
        height: 2pt,
        fill: accent,
      )))
    },
    grid(
      columns: (1fr, auto, 1fr),
      align: (left, center, right),
      short-title-state.get(),
      none,
      if in-appendix [Appendix #(n - total)] else [#n / #total],
    ),
  )
}

#let slides(
  title: none,
  subtitle: none,
  short-title: none,
  author: none,
  supervisors: (),
  institute: none,
  date: datetime.today(),
  event: none,
  logo: none,
  body,
) = {
  set document(title: title, author: author)
  set page(
    paper: "presentation-16-9",
    margin: (x: 2cm, top: 1.6cm, bottom: 1.4cm),
    header: _header,
    header-ascent: 40%,
    footer: _footer,
    footer-descent: 30%,
  )
  set text(font: ("Noto Sans", "Open Sans"), size: 20pt, lang: "en")
  set par(justify: false, leading: 0.6em)
  set list(marker: (text(fill: accent)[•], text(fill: accent)[‣], [–]))
  set enum(numbering: n => text(fill: accent, [#n.]))
  set figure(gap: 0.6em, numbering: none)
  show figure.caption: set text(size: 0.7em, fill: muted)
  show "C++": box
  show cite: set text(size: 0.75em, fill: muted)

  set raw(
    tab-size: 4,
    theme: "codestyle.tmTheme",
    syntaxes: "cal.sublime-syntax",
  )
  show raw: set text(font: "JetBrainsMono NF", features: (calt: 0))
  show raw.where(block: true): set text(size: 0.75em)
  show raw.where(block: true): it => block(
    width: 100%,
    inset: 10pt,
    radius: 3pt,
    fill: luma(248),
    stroke: 0.5pt + luma(200),
    it,
  )

  show heading.where(level: 1): it => {
    pagebreak(weak: true)
    set page(header: none)
    align(horizon, block(width: 100%, {
      text(size: 1.6em, weight: "bold", fill: accent, it.body)
      v(-0.4em)
      line(length: 30%, stroke: 2pt + accent)
    }))
    pagebreak(weak: true)
  }

  show heading.where(level: 2): it => {
    pagebreak(weak: true)
    block(below: 1em, text(size: 1.3em, weight: "bold", fill: accent, it.body))
  }

  short-title-state.update(if short-title != none { short-title } else { title })

  {
    set page(header: none, footer: none, margin: 2cm)
    if logo != none { place(bottom + right, logo) }
    align(horizon, {
      text(size: 1.7em, weight: "bold", fill: accent, title)
      if subtitle != none {
        v(0.2em)
        text(size: 1.1em, subtitle)
      }
      v(0.6em)
      line(length: 100%, stroke: 1.5pt + accent)
      v(0.6em)
      text(weight: "bold", author)
      if supervisors.len() > 0 {
        linebreak()
        text(size: 0.8em, fill: muted, supervisors.join(", "))
      }
      v(0.8em)
      set text(size: 0.75em, fill: muted)
      if event != none [#event \ ]
      if institute != none [#institute \ ]
      date.display("[month repr:long] [day], [year]")
    })
  }
  pagebreak()
  counter(page).update(1)

  body
}

#let appendix(title: [Appendix]) = {
  pagebreak(weak: true)
  [#metadata(none)<appendix>]
  heading(level: 1, title)
}

#let references(bib, title: [References]) = {
  pagebreak(weak: true)
  set page(
    margin: (x: 2cm, top: 2.8cm, bottom: 1.4cm),
    header: align(bottom, block(below: 0pt, text(size: 1.3em, weight: "bold", fill: accent, title))),
    header-ascent: 25%,
  )
  set bibliography(title: none, style: "ieee")
  text(size: 0.5em, columns(2, gutter: 1.5em, bib))
}

#let focus(body) = {
  pagebreak(weak: true)
  set page(fill: accent, header: none, footer: none)
  set text(fill: white, size: 1.4em, weight: "bold")
  align(center + horizon, body)
  pagebreak(weak: true)
}

#let highlight-box(title: none, body) = block(
  width: 100%,
  inset: 12pt,
  radius: 3pt,
  fill: accent.lighten(92%),
  stroke: (left: 3pt + accent),
  {
    if title != none {
      text(weight: "bold", fill: accent, title)
      parbreak()
    }
    body
  },
)

#let cols(columns: (1fr, 1fr), gutter: 1.5em, ..bodies) = grid(
  columns: columns,
  column-gutter: gutter,
  ..bodies,
)
