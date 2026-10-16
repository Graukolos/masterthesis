#let title = "Efficient Rust Code Synthesis from Dataflow Models"
#let author = "Max Erdelmeier"
#let thesis-type = "Master"
#let examiner-a = "Florian Krebs"
#let examiner-b = "Prof. Dr. Klaus Schneider"
#let thesis-date = datetime.today()

// Helper to clear footer and header on empty pages
#let _is-blank-page(p) = query(<_cleardoublepage>).any(m => {
  let q = m.location().page()
  calc.odd(q) and q + 1 == p
})

// Implement open right
#let cleardoublepage = {
  [#metadata(none)<_cleardoublepage>]
  pagebreak(to: "odd", weak: true)
}
