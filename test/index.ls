# tree 的 test case ( @makechart/viewer 的 mctest )
rnd = mctest.random 7
# 父子關係: 公司組織
org = ->
  rows = [
    <[CEO _ 0]>, <[CTO CEO 0]>, <[Engineering CTO 0]>, <[Frontend Engineering 12]>, <[Backend Engineering 15]>
    <[Infrastructure Engineering 6]>, <[Product CTO 0]>, <[Design Product 7]>, <[Research Product 4]>
    <[CFO CEO 0]>, <[Accounting CFO 5]>, <[Legal CFO 3]>, <[COO CEO 0]>, <[Sales COO 0]>
    <[North Sales 9]>, <[South Sales 8]>, <[Support COO 11]>, <[CMO CEO 0]>, <[Brand CMO 4]>, <[Growth CMO 6]>
  ]
  raw: rows.map ([n, p, v]) -> {name: n, parent: (if p == \_ => '' else p), headcount: (if +v => +v else ''), unit: (if +v => \team else \lead)}
  binding: {name: {key: \name}, parent: {key: \parent}, value: {key: \headcount}}
# 兩個最上層節點 ( 沒有共同的頂端 )
forest = ->
  rows = [<[Asia _]>, <[Japan Asia]>, <[Korea Asia]>, <[Taiwan Asia]>, <[Europe _]>, <[France Europe]>, <[Spain Europe]>, <[Italy Europe]>, <[Rome Italy]>, <[Milan Italy]>]
  raw: rows.map ([n, p]) -> {name: n, parent: (if p == \_ => '' else p)}
  binding: {name: {key: \name}, parent: {key: \parent}}
# 分類路徑 + 數值 ( 檔案大小 )
files = ->
  rows = [
    <[src components Button.js 4]>, <[src components Modal.js 9]>, <[src components Table.js 14]>
    <[src utils format.js 3]>, <[src utils fetch.js 5]>, ['src', '', 'index.js', 2]
    <[docs guide intro.md 6]>, <[docs guide setup.md 8]>, ['docs', '', 'api.md', 21]
    <[assets images logo.png 48]>, <[assets images hero.jpg 312]>, <[assets fonts inter.woff2 96]>
  ]
  raw: rows.map ([a, b, n, v]) -> {folder: a, sub: b, file: n, size: v}
  binding: {category: [{key: \folder}, {key: \sub}], name: {key: \file}, value: {key: \size, unit: \KB}}
# 三層, 很多末端節點 ( 測擠的時候怎麼縮 )
big = (n = 64, seed = 3) ->
  r = mctest.random seed
  raw: [0 til n].map (i) ->
    {a: "Group #{1 + Math.floor(r! * 4)}", b: "Sub #{<[A B C]>[Math.floor(r! * 3)]}", name: "Item #{i + 1}", v: Math.round(r! * 100), kind: <[x y z]>[i % 3]}
  binding: {category: [{key: \a}, {key: \b}], name: {key: \name}, value: {key: \v}}
# 綁顏色欄位
colored = ->
  d = big 24, 5
  d.binding.color = {key: \kind}
  d

click = (sel, opt = {}) -> (c, ctx) ->
  n = ctx.root.querySelectorAll(sel)[opt.idx or 0]
  n.dispatchEvent new MouseEvent(\click, {bubbles: true, shift-key: !!opt.shift})
node-of = (name) -> (c, ctx) ->
  n = Array.from(ctx.root.querySelectorAll '.node').find -> it.__data__.name == name
  if !n => throw new Error("no node #name")
  n.querySelector(\circle) or n.querySelector(\rect)
click-name = (name) -> (c, ctx) ->
  node-of(name)(c, ctx).dispatchEvent new MouseEvent(\click, {bubbles: true})
name-filter-is = (exp) -> (c) ->
  f = ((c.binding.name or {}).filter or {}).value
  if JSON.stringify(f) != JSON.stringify(exp) => throw new Error("name filter: #{JSON.stringify f}, 應為 #{JSON.stringify exp}")
count-is = (sel, k) -> (c, ctx) ->
  m = ctx.root.querySelectorAll(sel).length
  if m != k => throw new Error("#sel: #m, 應為 #k")

mctest.suite do
  size: [560, 380]
  data: {org: org!, forest: forest!, files: files!, big: big!, colored: colored!}
  cases:
    * name: "org", data: \org
    * name: "org-vertical", data: \org, config: {layout: {orientation: \vertical}}
    * name: "org-radial", data: \org, config: {layout: {orientation: \radial}}
    * name: "org-box", data: \org, config: {layout: {orientation: \vertical}, node: {shape: \box}, link: {style: \elbow}}
    * name: "org-box-value", data: \org, config: {layout: {orientation: \vertical}, node: {shape: \box}, link: {style: \elbow}, label: {value: true}}
    * name: "org-box-horizontal", data: \org, config: {node: {shape: \box}, link: {style: \elbow}}
    * name: "org-cluster", data: \org, config: {layout: {kind: \cluster}}
    * name: "org-sort-value", data: \org, config: {layout: {sort: \value}, label: {value: true}}
    * name: "forest", data: \forest
    * name: "forest-root-name", data: \forest, config: {layout: {root-name: "World"}}
    * name: "forest-radial", data: \forest, config: {layout: {orientation: \radial}}
    * name: "files", data: \files
    * name: "files-root", data: \files, config: {layout: {root-name: "project", kind: \cluster}, link: {style: \elbow}}
    * name: "files-value", data: \files, config: {layout: {root-name: "project"}, node: {size-by-value: true}, label: {value: true}}
    * name: "big", data: \big
    * name: "big-vertical", data: \big, config: {layout: {orientation: \vertical}}
    * name: "big-radial", data: \big, config: {layout: {orientation: \radial, root-name: "All"}}
    * name: "big-radial-cluster", data: \big, config: {layout: {orientation: \radial, kind: \cluster, root-name: "All"}, link: {style: \elbow}}
    * name: "big-leaf-labels", data: \big, config: {layout: {kind: \cluster}, label: {show: \leaf}}
    * name: "link-straight", data: \org, config: {link: {style: \straight, width: 1, color: \#999, opacity: 1}}
    * name: "node-hollow", data: \org, config: {node: {style: \hollow, size: 6}}
    * name: "color-depth", data: \org, config: {node: {color-by: \depth}}
    * name: "color-single", data: \org, config: {node: {color-by: \single}}
    * name: "color-fill", data: \org, config: {node: {fill: \#333333}, link: {color: \#bbbbbb}}
    * name: "color-column", data: \colored
    * name: "label-none", data: \org, config: {label: {show: \none}}
    * name: "label-maxwidth", data: \org, config: {label: {max-width: 3}}
    * name: "collapse-depth", data: \org, config: {collapse: {depth: 1}}
      steps: [count-is '.node', 5]
    * name: "click-collapse", data: \org
      steps:
        * click-name \CTO
        * count-is '.node', 13
        * click-name \CTO
        * count-is '.node', 20
    * name: "click-filter", data: \org, config: {click: {action: \filter}}
      steps:
        * click-name \COO
        * name-filter-is <[COO Sales North South Support]>
    * name: "click-filter-category", data: \files, config: {click: {action: \filter}}
      steps:
        * click-name \docs
        * name-filter-is <[intro.md setup.md api.md]>
    * name: "picked", data: \org, steps: (c) -> c.filter {name: {type: \index, value: <[Design Legal]>}}
    * name: "update", data: \org
      steps: (c) -> d = forest!; c.set-raw d.raw, d.binding
    * name: "legend-dim", data: \colored, config: {legend: {subset: {mode: \dim}}}
      steps: (c) -> c.legend.select <[x z]>; c.bind!; c.resize!; c.render!
    * name: "legend-shrink", data: \colored
      steps: (c) -> c.legend.select <[x]>; c.bind!; c.resize!; c.render!

# 小尺寸
mctest.suite do
  size: [300, 220]
  data: {org: org!, big: big!}
  cases:
    * name: "small-org", data: \org
    * name: "small-org-box", data: \org, config: {layout: {orientation: \vertical}, node: {shape: \box}, link: {style: \elbow}}
    * name: "small-big", data: \big
    * name: "small-radial", data: \org, config: {layout: {orientation: \radial}}

# 收合的動畫, 推時鐘看中間格
mctest.suite do
  size: [480, 360]
  data: {org: org!}
  cases:
    * name: "anim-collapse-frames", data: \org
      steps: (c, ctx) ->
        node-of(\COO)(c, ctx).dispatchEvent new MouseEvent(\click, {bubbles: true})
        for i from 1 to 3
          c.anim.step 100
          ctx.capture "t#{i * 100}"

# 樣式預設集 ( mod.styles ): 直接拿 mod 裡的 config 套, 跟網站一樣只合併部分設定
style = (id) -> (c) ->
  c.config c.mod.styles.find(-> it.id == id).config
  c.resize!
  c.render!
settle = (c, ctx) -> for i from 0 til 40 => c.anim.step 16
mctest.suite do
  size: [480, 360]
  data: {org: org!, files: files!}
  cases: <[default dendrogram org radial radial-dendrogram minimal]>.map (id) ->
    name: "style-#id", data: \org, steps: [style(id), settle]
  .concat <[default dendrogram org radial radial-dendrogram minimal]>.map (id) ->
    name: "style-#{id}-files", data: \files, steps: [style(id), settle]

# 範例資料 ( mod.samples / mod.sample ): 中文版三組都畫一次, 帶 cfg 的照網站一樣套上
mctest.suite do
  size: [560, 380]
  data: {org: org!}
  cases: [0 1 2].map (i) ->
    name: "sample-#{i}-zh", data: \org
    steps:
      * (c) ->
          if c.mod.samples({lng: \zh-TW}).length != 3 => throw new Error("samples 應有 3 組")
          s = c.mod.sample {idx: i, lng: \zh-TW}
          if s.cfg => c.config s.cfg
          c.set-raw s.raw, s.binding
      * settle
