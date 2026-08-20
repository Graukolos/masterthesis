#import "variables.typ": *

#set page(margin: 1in, header: none, footer: none, numbering: none)

#set align(center)

#image("../latex/BachelorMasterThesis/RPTU-Logo-RGB.pdf", width: 7cm)
#v(1fr)

#text(size: 20pt, smallcaps(title))
#v(1fr)

*#thesis-type's Thesis*
#v(1cm)

by
#v(1cm)

#text(size: 14pt)[_#author _]
#v(1cm)

#thesis-date.display("[month repr:long] [day], [year]")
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
  "Examiner:", examiner-a,
  "", examiner-b,
)
