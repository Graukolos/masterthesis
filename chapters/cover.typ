#set page(margin: 1in, footer: none)

#set align(center)

#image("../latex/BachelorMasterThesis/RPTU-Logo-RGB.pdf", width: 7cm)
#v(1fr)

#text(size: 20pt, context [#document.title])
#v(1cm)

*Masters's Thesis*
#v(1cm)

by
#v(1cm)

#text(size: 18pt)[_Max Erdelmeier_]
#v(1cm)

#datetime.today().display("[month repr:long] [day], [year]")
#v(1fr)

RPTU University Kaiserslautern-Landau \
Department of Computer Science \
67663 Kaiserslautern \
Germany \
#v(1fr)

#table(
  columns: (auto, auto),
  align: (right, left),
  stroke: none,
  "Examiner:", "Prof. Dr. Klaus Schneider",
  "", "Florian Krebs",
)
