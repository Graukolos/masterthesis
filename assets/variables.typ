#let title = "Efficient Rust Code Synthesis from Dataflow Models"
#let author = "Max Erdelmeier"
#let thesis-type = "Master"
#let examiner-a = "Florian Krebs"
#let examiner-b = "Prof. Dr. Klaus Schneider"
#let thesis-date = datetime.today()

// Helper to clear footer and header on empty pages
#let _blank-pages = state("_blank-pages", ())

// Implement open right
#let cleardoublepage = {
  context {
    let p = here().page()
    if calc.odd(p) {
      _blank-pages.update(arr => if arr.contains(p + 1) { arr } else {
        arr + (p + 1,)
      })
    }
  }
  pagebreak(to: "odd", weak: true)
}
