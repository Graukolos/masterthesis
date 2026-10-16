#import "@preview/lilaq:0.5.0" as lq

#let index = json("../results/index.json")

#let is-fixture = index.at("fixture", default: false)

#let configs = index.configs

#let backends = ("single", "threads", "rayon", "tokio")

#let config-style = (
  "crt-single": (color: rgb("#2a78d6"), mark: "o", dash: "solid"),
  "crt-threads": (color: rgb("#eb6834"), mark: "s", dash: "dashed"),
  "crt-rayon": (color: rgb("#1baf7a"), mark: "^", dash: "dash-dotted"),
  "crt-tokio": (color: rgb("#4a3aa7"), mark: "d", dash: "densely-dashed"),
  "dcg": (color: rgb("#e34948"), mark: "x", dash: "dotted"),
)

#let config-label = (
  "crt-single": [`single`],
  "crt-threads": [`threads`],
  "crt-rayon": [`rayon`],
  "crt-tokio": [`tokio`],
  "crt-ts-single": [`single` + typestate],
  "crt-ts-threads": [`threads` + typestate],
  "crt-ts-rayon": [`rayon` + typestate],
  "crt-ts-tokio": [`tokio` + typestate],
  "dcg": [DCG],
)

#let axis-label = (
  cores: [CPUs],
  cap: [FIFO capacity (tokens)],
  fire_budget: [Firing budget],
)

#let style-of(config) = config-style.at(
  config.replace("crt-ts-", "crt-"),
  default: (color: luma(120), mark: ".", dash: "solid"),
)

#let run(experiment, machine) = {
  let hits = index.runs.filter(r => (
    r.experiment == experiment and r.machine == machine
  ))
  if hits.len() == 0 {
    panic("no run for experiment '" + experiment + "' on machine '" + machine + "'")
  }
  hits.first()
}

#let _measure(m) = {
  json("../results/" + m.file).results.at(m.at("result", default: 0))
}

#let series(rn, network: none, config: none, axis: auto, value: "mean") = {
  let key = if axis == auto { rn.axis } else { axis }
  let picked = rn.measurements.filter(m => (
    m.network == network and m.config == config and key in m
  ))
  if picked.len() == 0 {
    panic("no measurements for " + network + "/" + config + " over '" + key + "'")
  }
  let ok = picked
    .filter(m => m.at("status", default: "ok") == "ok")
    .sorted(key: m => m.at(key))
  (
    x: ok.map(m => m.at(key)),
    y: ok.map(m => _measure(m).at(value) * 1000),
    err: ok.map(m => _measure(m).at("stddev", default: 0) * 1000),
    cpu: ok.map(m => {
      let r = _measure(m)
      (r.user + r.system) / r.mean
    }),
    cpusec: ok.map(m => {
      let r = _measure(m)
      (r.user + r.system) * 1000
    }),
    dropped: picked.filter(m => m.at("status", default: "ok") != "ok").len(),
  )
}

#let speedup(rn, network: none, config: none, axis: auto) = {
  let s = series(rn, network: network, config: config, axis: axis)
  let base = s.y.first()
  (x: s.x, y: s.y.map(t => base / t))
}

#let work(rn, network: none, config: none, axis: auto) = {
  let s = series(rn, network: network, config: config, axis: axis)
  let base = series(rn, network: network, config: "crt-single", axis: axis).cpusec.first()
  (x: s.x, y: s.cpusec.map(c => c / base))
}

#let fixture-note = if is-fixture {
  block(
    width: 100%,
    inset: 4pt,
    fill: rgb("#fff3cd"),
    stroke: 0.5pt + rgb("#eda100"),
    text(size: 0.8em, fill: rgb("#7a5200"), weight: "bold")[
      PLACEHOLDER DATA: synthetic numbers, not a measurement
    ],
  )
} else { none }

#let _ms(v) = {
  let ms = v * 1000
  if ms >= 1000 { calc.round(ms) } else { calc.round(ms, digits: 1) }
}

#let _cell(r) = box[#_ms(r.mean) #text(size: 0.85em, fill: luma(110))[±#_ms(r.at("stddev", default: 0))]]

#let _log-label(v) = {
  if v >= 1000 { str(calc.round(v / 1000)) + "k" } else { str(calc.round(v)) }
}

#let _log-ticks(lo, hi) = {
  let first = calc.floor(calc.log(lo, base: 10))
  let last = calc.floor(calc.log(hi, base: 10))
  let mantissas = if last == first {
    (1, 2, 5)
  } else if last - first <= 3 {
    (1, 3)
  } else {
    (1,)
  }
  let ticks = ()
  for e in range(first, last + 2) {
    for m in mantissas {
      let v = m * calc.pow(10, e)
      if v >= lo / 2 and v <= hi * 2 {
        ticks.push((v, [#_log-label(v)]))
      }
    }
  }
  ticks
}

#let scaling-plot(
  rn,
  network: none,
  configs: ("crt-single", "crt-threads", "crt-rayon", "crt-tokio", "dcg"),
  axis: auto,
  metric: "time",
  width: 11cm,
  height: 6.5cm,
  ticks: auto,
  yscale: "linear",
  legend: (position: top + right),
) = {
  let key = if axis == auto { rn.axis } else { axis }
  let configs = configs.filter(config => rn.measurements.any(m => (
    m.network == network and m.config == config and key in m
  )))
  if configs.len() == 0 {
    panic("no configurations with data for " + network + " over '" + key + "'")
  }
  let ticks = if ticks != auto { ticks } else {
    rn
      .measurements
      .filter(m => m.network == network and key in m)
      .map(m => m.at(key))
      .dedup()
      .sorted()
  }
  let plots = configs.map(config => {
    let st = style-of(config)
    if metric == "speedup" or metric == "work" or metric == "cpu" {
      let s = if metric == "speedup" {
        speedup(rn, network: network, config: config, axis: key)
      } else if metric == "work" {
        work(rn, network: network, config: config, axis: key)
      } else {
        let r = series(rn, network: network, config: config, axis: key)
        (x: r.x, y: r.cpu)
      }
      lq.plot(
        s.x,
        s.y,
        color: st.color,
        mark: st.mark,
        mark-size: 4pt,
        stroke: (paint: st.color, thickness: 1pt, dash: st.dash),
        label: config-label.at(config),
      )
    } else {
      let s = series(rn, network: network, config: config, axis: key)
      lq.plot(
        s.x,
        s.y,
        yerr: s.err,
        color: st.color,
        mark: st.mark,
        mark-size: 4pt,
        stroke: (paint: st.color, thickness: 1pt, dash: st.dash),
        label: config-label.at(config),
      )
    }
  })

  let ideal = if key == "cores" and (metric == "speedup" or metric == "cpu") {
    let xs = series(rn, network: network, config: configs.first(), axis: key).x
    (
      lq.plot(
        xs,
        if metric == "cpu" { xs } else { xs.map(n => n / xs.first()) },
        mark: none,
        stroke: (paint: luma(150), thickness: 0.6pt, dash: "loosely-dotted"),
        label: if metric == "cpu" { [all busy] } else { [ideal] },
      ),
    )
  } else { () }

  let yaxis = if yscale != "log" or metric != "time" { (:) } else {
    let ys = configs
      .map(config => series(rn, network: network, config: config, axis: key).y)
      .flatten()
    (ticks: _log-ticks(calc.min(..ys), calc.max(..ys)))
  }

  fixture-note
  lq.diagram(
    width: width,
    height: height,
    xlabel: axis-label.at(key),
    ylabel: if metric == "speedup" {
      [Speedup]
    } else if metric == "cpu" {
      [CPUs kept busy]
    } else if metric == "work" {
      [CPU time (serial = 1)]
    } else {
      [Wall time (ms)]
    },
    xscale: if key == "cores" { "linear" } else { lq.scale.log(base: 2) },
    yscale: if yscale == "log" { lq.scale.log(base: 10) } else { yscale },
    xaxis: if key == "cores" { (ticks: ticks) } else { (:) },
    yaxis: yaxis,
    legend: legend,
    grid: (stroke: (paint: luma(220), thickness: 0.4pt)),
    ..plots,
    ..ideal,
  )
}

#let plot-key(
  configs: ("crt-single", "crt-threads", "crt-rayon", "crt-tokio", "dcg"),
  reference: none,
) = {
  let entry(st, label) = box[
    #box(
      baseline: 0.1em,
      lq.diagram(
        width: 16pt,
        height: 5pt,
        margin: 0%,
        xaxis: (ticks: none, tip: none),
        yaxis: (ticks: none, tip: none),
        grid: none,
        fill: none,
        xlim: (0, 1),
        ylim: (-1, 1),
        lq.plot(
          (0, 0.5, 1),
          (0, 0, 0),
          mark: st.mark,
          mark-size: 3.6pt,
          color: st.color,
          stroke: (paint: st.color, thickness: 1pt, dash: st.dash),
        ),
      ),
    )
    #h(0.4em)
    #label
  ]
  let items = configs.map(c => entry(style-of(c), config-label.at(c)))
  if reference != none {
    items.push(entry((color: luma(150), mark: none, dash: "loosely-dotted"), reference))
  }
  set text(size: 0.82em)
  box(
    stroke: 0.4pt + luma(170),
    inset: (x: 0.7em, y: 0.5em),
    radius: 2pt,
    grid(
      columns: items.len() * (auto,),
      column-gutter: 1.1em,
      align: horizon,
      ..items,
    ),
  )
}

#let pair-plot(
  experiment,
  network: none,
  metric: "time",
  axis: auto,
  configs: ("crt-single", "crt-threads", "crt-rayon", "crt-tokio", "dcg"),
  width: 4.9cm,
  height: 3.9cm,
  ticks: (:),
  yscale: "linear",
) = block[
  #grid(
    columns: (1fr, 1fr),
    column-gutter: 0.4em,
    ..(
      ("ryzen", "a", [AMD Ryzen 7 5700G]),
      ("rpi", "b", [Raspberry Pi 4]),
    ).map(((machine, letter, name)) => [
      #scaling-plot(
        run(experiment, machine),
        network: network,
        configs: configs,
        axis: axis,
        metric: metric,
        width: width,
        height: height,
        ticks: ticks.at(machine, default: auto),
        yscale: yscale,
        legend: none,
      )
      #v(0.2em)
      #align(center, text(size: 0.9em, style: "italic", fill: luma(50))[(#letter) #name])
    ]),
  )
  #v(-0.2em)
  #align(
    center,
    plot-key(
      configs: configs.filter(config => ("ryzen", "rpi").any(machine => {
        let rn = run(experiment, machine)
        let key = if axis == auto { rn.axis } else { axis }
        rn.measurements.any(m => (
          m.network == network and m.config == config and key in m
        ))
      })),
      reference: if metric == "speedup" {
        [ideal]
      } else if metric == "cpu" {
        [all busy]
      } else {
        none
      },
    ),
  )
]

#let typestate-plot(
  rn,
  network: none,
  axis: auto,
  width: 11cm,
  height: 5cm,
  legend: (position: top + right),
) = {
  let key = if axis == auto { rn.axis } else { axis }
  let xs = rn
    .measurements
    .filter(m => m.network == network and key in m)
    .map(m => m.at(key))
    .dedup()
    .sorted()
  let slots = xs.enumerate().map(((i, _)) => i)
  let n = backends.len()

  let point-map(config) = {
    let s = series(rn, network: network, config: config, axis: key)
    let d = (:)
    for (x, y) in s.x.zip(s.y) {
      d.insert(str(x), y)
    }
    d
  }

  let data = backends.map(backend => {
    let plain = point-map("crt-" + backend)
    let ts = point-map("crt-ts-" + backend)
    let hits = xs.enumerate().filter(((i, x)) => str(x) in plain and str(x) in ts)
    (
      slots: hits.map(((i, _)) => i),
      gains: hits.map(((_, x)) => {
        let a = plain.at(str(x))
        (a - ts.at(str(x))) / a * 100
      }),
    )
  })
  let flat = data.map(d => d.gains).flatten()
  let lo = calc.min(0, ..flat)
  let hi = calc.max(0, ..flat)
  let span = calc.max(hi - lo, 1)

  let bars = backends.enumerate().map(((i, backend)) => {
    let st = style-of("crt-" + backend)
    lq.bar(
      data.at(i).slots,
      data.at(i).gains,
      width: 0.8 / n * 0.86,
      offset: (i - (n - 1) / 2) * 0.8 / n,
      fill: st.color,
      label: raw(backend),
    )
  })

  fixture-note
  lq.diagram(
    width: width,
    height: height,
    xlabel: axis-label.at(key),
    ylabel: [Typestate gain (%)],
    ylim: (lo - span * 0.06, hi + span * 0.45),
    xaxis: (ticks: slots.zip(xs).map(((i, x)) => (i, str(x)))),
    legend: legend,
    grid: (stroke: (paint: luma(220), thickness: 0.4pt)),
    ..bars,
  )
}

#let results-table(rn, network: none, axis: auto, configs: configs) = {
  let key = if axis == auto { rn.axis } else { axis }
  let xs = series(rn, network: network, config: configs.first(), axis: key).x
  let cell(config, x) = {
    let hit = rn.measurements.filter(m => (
      m.network == network and m.config == config and m.at(key, default: none) == x
    ))
    if hit.len() == 0 { return [n/a] }
    let m = hit.first()
    if m.at("status", default: "ok") != "ok" { return text(fill: luma(120))[#m.status] }
    _cell(_measure(m))
  }

  fixture-note
  table(
    columns: (auto,) + (1fr,) * xs.len(),
    align: (left,) + (right,) * xs.len(),
    stroke: none,
    table.hline(stroke: 0.6pt),
    table.header(
      [Configuration],
      ..xs.map(x => strong(str(x))),
    ),
    table.hline(stroke: 0.4pt),
    ..configs
      .map(config => (config-label.at(config),) + xs.map(x => cell(config, x)))
      .flatten(),
    table.hline(stroke: 0.6pt),
  )
}

#let baseline-table(rn, networks: ("balanced", "wide", "pipeline", "zigbee"), configs: configs) = {
  let cell(config, network) = {
    let hit = rn.measurements.filter(m => (
      m.network == network and m.config == config
    ))
    if hit.len() == 0 { return [n/a] }
    let m = hit.first()
    if m.at("status", default: "ok") != "ok" { return text(fill: luma(120))[#m.status] }
    _cell(_measure(m))
  }

  fixture-note
  table(
    columns: (auto,) + (1fr,) * networks.len(),
    align: (left,) + (right,) * networks.len(),
    stroke: none,
    table.hline(stroke: 0.6pt),
    table.header([Configuration], ..networks.map(n => strong(raw(n)))),
    table.hline(stroke: 0.4pt),
    ..configs
      .map(config => (config-label.at(config),) + networks.map(n => cell(config, n)))
      .flatten(),
    table.hline(stroke: 0.6pt),
  )
}
