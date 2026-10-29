#let title = "Efficient Rust Code Synthesis from Dataflow Models"
#let author = "Max Erdelmeier"
#let thesis-type = "Master"
#let examiner-a = "Prof. Dr. Klaus Schneider"
#let examiner-b = "M.Sc. Florian Krebs"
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
