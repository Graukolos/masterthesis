#import "@preview/lilaq:0.5.0" as lq
#import "results.typ" as res

#let networks = ("balanced", "wide", "pipeline", "zigbee")

#let _time(rn, network, config) = {
  let hit = rn.measurements.filter(m => m.network == network and m.config == config)
  res._measure(hit.first()).mean
}

#let speedup-vs-dcg(machine, name, width: 11cm, height: 6.5cm, legend: true) = {
  let rn = res.run("baseline", machine)
  let n = res.backends.len()
  let bars = res.backends.enumerate().map(((i, backend)) => {
    let config = "crt-" + backend
    lq.bar(
      range(networks.len()),
      networks.map(net => _time(rn, net, "dcg") / _time(rn, net, config)),
      width: 0.8 / n * 0.9,
      offset: (i - (n - 1) / 2) * 0.8 / n,
      fill: res.style-of(config).color,
      label: raw(backend),
    )
  })
  lq.diagram(
    width: width,
    height: height,
    title: name,
    ylabel: [Speedup over DCG],
    xaxis: (ticks: networks.enumerate().map(((i, net)) => (i, raw(net)))),
    legend: if legend { (position: top + right) } else { none },
    grid: (stroke: (paint: luma(220), thickness: 0.4pt)),
    lq.hlines(1, stroke: (paint: res.config-style.dcg.color, thickness: 1pt, dash: "dashed")),
    ..bars,
  )
}

#let threads-vs-dcg-table() = {
  let row(machine, name) = {
    let rn = res.run("baseline", machine)
    (
      name,
      ..networks.slice(0, 3).map(net => {
        let s = calc.round(_time(rn, net, "dcg") / _time(rn, net, "crt-threads"), digits: 2)
        let (whole, frac) = (str(calc.trunc(s)), str(calc.round(calc.fract(s) * 100)))
        [#whole.#("0" * (2 - frac.len()))#frac×]
      }),
    )
  }
  table(
    columns: (auto, 1fr, 1fr, 1fr),
    align: (left, center, center, center),
    stroke: none,
    table.hline(stroke: 0.8pt),
    table.header([], ..networks.slice(0, 3).map(raw)),
    table.hline(stroke: 0.4pt),
    ..row("ryzen", [Ryzen 7 5700G]),
    ..row("rpi", [Raspberry Pi 4]),
    table.hline(stroke: 0.8pt),
  )
}
