module.exports =
  pkg:
    name: 'tree', version: '0.0.1'
    # lite: 不帶 d3 的 base. 補間走 chart.anim, 可以逐格錄影 ( 見 @plotdb/chart utils/anim )
    extend: {name: "@makechart/base", version: "^0.2.2", path: "lite/index.html"}
    # stratify / tree / cluster 用 d3-hierarchy ( 不需要 d3 core )
    dependencies: [
    * name: \d3-hierarchy, version: "3.1.2", path: "dist/d3-hierarchy.min.js", async: false
    ]
    i18n:
      "zh-TW":
        # dimension
        "name": "名稱"
        "parent": "上層"
        "category": "分類"
        "value": "數值"
        "color": "顏色"
        # config: 區塊
        "layout": "版面"
        "link": "連線"
        "node": "節點"
        "box": "卡片"
        "label": "標籤"
        "click": "點擊"
        "collapse": "收合"
        # config: 項目
        "kind": "類型"
        "orientation": "方向"
        "sort": "排序"
        "rootName": "根節點名稱"
        "style": "樣式"
        "width": "粗細"
        "opacity": "不透明度"
        "shape": "形狀"
        "size": "大小"
        "sizeByValue": "依數值縮放"
        "maxSize": "最大尺寸"
        "colorBy": "上色依據"
        "fill": "填色"
        "stroke": "描邊顏色"
        "strokeWidth": "描邊粗細"
        "padding": "內距"
        "radius": "圓角"
        "fillOpacity": "填色不透明度"
        "maxWidth": "最大寬度"
        "stack": "末端疊放"
        "show": "顯示"
        "minSize": "最小字級"
        "halo": "文字外框"
        "action": "動作"
        "depth": "展開層數"
        # config: 選項
        "tree": "樹狀"
        "cluster": "系統樹 ( 葉節點對齊 )"
        "horizontal": "水平"
        "vertical": "垂直"
        "radial": "放射狀"
        "none": "無"
        "curve": "曲線"
        "elbow": "直角折線"
        "straight": "直線"
        "circle": "圓點"
        "hollow": "空心"
        "branch": "分支"
        "single": "單色"
        "all": "全部"
        "leaf": "只有末端"
        "filter": "篩選"
        # 其它
        "more": "個已收合"
  init: ({root, context, pubsub, t}) ->
    pubsub.fire \init, mod: mod {context, t}

svgns = "http://www.w3.org/2000/svg"
# 沒有分支色可用時 ( 根節點、混色的上層 ) 的顏色
NEUTRAL = \#8c96a3
# 標籤與節點之間的距離 ( px )
GAP = 4
# 虛擬根節點的 id. 用控制字元, 不會跟資料撞名
ROOT = "\u0000root"

num = (v) -> if typeof(v) == \number and isFinite(v) => v else if typeof(v) == \string and v.trim! and isFinite(+v) => +v else null
txt = (v) -> if v? => "#v".trim! else ''
clamp = (v, a, b) -> if v < a => a else if v > b => b else v
lerp = (a, b, t) -> a + (b - a) * t
# konfig 把 false / 0 的預設值丟掉 ( 見 @plotdb/chart 的 default-config ), 沒設定時要自己補
on-off = (v, def) -> if v? => !!v else def
# konfig 的 color widget 會用 ldcolor.web 轉預設值, `auto` 會變成 `transparent`, 兩者都算自動
is-auto = (c) -> !c or c in <[auto transparent]>
# 角度 0 在正上方, 順時針為正. 回傳以圓心為原點的 [x, y]
polar = (a, r) -> [r * Math.sin(a), -r * Math.cos(a)]

# 依語言取字串, 比對順序同 @plotdb/chart: 完整碼 -> `-` 前段 -> zh* 對 zh-TW / zh-CN -> en
i18n = (t, lng) ->
  if typeof(t) != \object => return t
  l = "#{lng or ''}"
  for k in [l, l.split('-').0, (if /^zh/i.test(l) => (if /cn|sg|hans/i.test(l) => \zh-CN else \zh-TW) else '')]
    if k and t[k]? => return t[k]
  t.en

# 字太長就從尾巴截掉, 補上刪節號. 以字元 ( 不是 UTF-16 code unit ) 為單位才不會切壞 emoji
ellipsis = (text, max, width) ->
  # 留一點誤差: 寬度剛好是文字寬度時, 浮點運算可能差一點點就被截掉
  if width(text) <= max + 0.5 => return text
  cs = Array.from text
  [lo, hi] = [0, cs.length]
  while lo < hi
    m = Math.ceil((lo + hi) / 2)
    if width(cs.slice(0, m).join('').trimEnd! + '…') <= max => lo = m else hi = m - 1
  if lo == 0 => '' else cs.slice(0, lo).join('').trimEnd! + '…'

# ---------------------------------------------------------------- 範例
# 每組的 raw 依語言給不同的名字. 第 0 組不帶 cfg ( 舊的 host 只會拿第 0 組且忽略 cfg )
L = (en, zh) -> {en, "zh-TW": zh}
org = [
  [L("CEO", "執行長"), null, 0]
  [L("CTO", "技術長"), L("CEO", "執行長"), 0]
  [L("Engineering", "工程部"), L("CTO", "技術長"), 0]
  [L("Frontend", "前端"), L("Engineering", "工程部"), 12]
  [L("Backend", "後端"), L("Engineering", "工程部"), 15]
  [L("Infrastructure", "基礎架構"), L("Engineering", "工程部"), 6]
  [L("Product", "產品部"), L("CTO", "技術長"), 0]
  [L("Design", "設計"), L("Product", "產品部"), 7]
  [L("Research", "使用者研究"), L("Product", "產品部"), 4]
  [L("CFO", "財務長"), L("CEO", "執行長"), 0]
  [L("Accounting", "會計"), L("CFO", "財務長"), 5]
  [L("Legal", "法務"), L("CFO", "財務長"), 3]
  [L("COO", "營運長"), L("CEO", "執行長"), 0]
  [L("Sales", "業務部"), L("COO", "營運長"), 0]
  [L("North", "北區"), L("Sales", "業務部"), 9]
  [L("South", "南區"), L("Sales", "業務部"), 8]
  [L("Support", "客服"), L("COO", "營運長"), 11]
  [L("CMO", "行銷長"), L("CEO", "執行長"), 0]
  [L("Brand", "品牌"), L("CMO", "行銷長"), 4]
  [L("Growth", "成長"), L("CMO", "行銷長"), 6]
]
files = [
  <[src components Button.js 4]>, <[src components Modal.js 9]>, <[src components Table.js 14]>
  <[src utils format.js 3]>, <[src utils fetch.js 5]>, ['src', '', 'index.js', 2]
  <[docs guide intro.md 6]>, <[docs guide setup.md 8]>, ['docs', '', 'api.md', 21]
  <[assets images logo.png 48]>, <[assets images hero.jpg 312]>, <[assets fonts inter.woff2 96]>
]
animals = [
  [L("Mammals", "哺乳類"), L("Carnivores", "食肉目"), <[Lion Wolf Otter Seal]>, <[獅子 狼 水獺 海豹]>]
  [L("Mammals", "哺乳類"), L("Primates", "靈長目"), <[Gorilla Lemur Gibbon]>, <[大猩猩 狐猴 長臂猿]>]
  [L("Mammals", "哺乳類"), L("Rodents", "囓齒目"), <[Beaver Squirrel Capybara]>, <[河狸 松鼠 水豚]>]
  [L("Birds", "鳥類"), L("Songbirds", "雀形目"), <[Sparrow Crow Robin]>, <[麻雀 烏鴉 知更鳥]>]
  [L("Birds", "鳥類"), L("Raptors", "鷹形目"), <[Eagle Hawk Kite]>, <[老鷹 鵟 鳶]>]
  [L("Birds", "鳥類"), L("Owls", "鴞形目"), ["Barn owl", "Snowy owl"], <[倉鴞 雪鴞]>]
  [L("Reptiles", "爬蟲類"), L("Lizards & snakes", "有鱗目"), <[Gecko Python Iguana]>, <[壁虎 蟒蛇 鬣蜥]>]
  [L("Reptiles", "爬蟲類"), L("Turtles", "龜鱉目"), ["Sea turtle", "Tortoise"], <[海龜 陸龜]>]
  [L("Reptiles", "爬蟲類"), L("Crocodilians", "鱷目"), <[Alligator Gharial]>, <[短吻鱷 長吻鱷]>]
]
sample-list =
  * name: \org, label: L("Organization", "公司組織")
    raw: (lng) -> org.map ([n, p, v]) -> {name: i18n(n, lng), parent: (if p => i18n(p, lng) else ''), headcount: (v or '')}
    binding: {name: {key: \name}, parent: {key: \parent}, value: {key: \headcount}}
  * name: \files, label: L("Project files", "專案檔案")
    raw: (lng) -> files.map ([a, b, n, v]) -> {folder: a, subfolder: b, file: n, size: v}
    binding:
      category: [{key: \folder}, {key: \subfolder}]
      name: {key: \file}
      value: {key: \size, unit: \KB}
    cfg: (lng) ->
      layout: {kind: \cluster, root-name: i18n(L("project", "專案"), lng)}
      link: {style: \elbow}
      node: {size-by-value: true}
      label: {value: true}
  * name: \animals, label: L("Animal groups ( radial )", "動物分類 ( 放射狀 )")
    raw: (lng) ->
      ret = []
      animals.map ([c, o, en, zh]) -> (if /^zh/i.test(lng or '') => zh else en).map (n) ->
        ret.push {class: i18n(c, lng), order: i18n(o, lng), animal: n}
      ret
    binding: {category: [{key: \class}, {key: \order}], name: {key: \animal}}
    cfg: (lng) -> layout: {orientation: \radial, root-name: i18n(L("Animals", "動物"), lng)}

mod = ({context, t}) ->
  {chart, d3} = context
  {format, anim: {join}} = chart.utils

  # 量字用的探針. 掛在標籤自己的 group 裡, 字型才會跟實際畫出來的一樣
  text-metric = (group) ->
    probe = document.createElementNS svgns, \text
    group.appendChild probe
    memo = new Map!
    {
      w: (s) ->
        if !memo.has(s) =>
          probe.textContent = s
          memo.set s, probe.getComputedTextLength!
        memo.get s
      done: -> if probe.parentNode => probe.parentNode.removeChild probe
    }

  # 一個軸向的留白: 每個項目是 {u ( 0 ~ 1 的相對位置 ), lo, hi ( 相對於節點的最小 / 最大偏移, px )}.
  # 位置 = a + u * span, span = size - a - b. 留白決定 span, span 又決定誰最靠邊, 反覆逼近幾次
  fit-axis = (items, size) ->
    [a, b] = [0, 0]
    for i from 0 til 6
      span = (size - a - b) >? 1
      na = 0
      nb = 0
      for it in items
        # 多留 2px, 最外側的字與節點不要貼著邊
        na >?= 2 - (it.lo + it.u * span)
        nb >?= it.hi + 2 - (1 - it.u) * span
      # 留白最多佔掉七成, 樹本身至少要有三成的空間
      if na + nb > size * 0.7 =>
        k = size * 0.7 / (na + nb)
        [na, nb] = [na * k, nb * k]
      [a, b] = [na, nb]
    {a, b, span: (size - a - b) >? 1}

  # 同一層 ( depth 相同 ) 相鄰節點在 breadth 方向的最小距離 ( 0 ~ 1 ). 只有一個節點的層不算
  min-gap = (list, by-depth = true) ->
    groups = {}
    list.map -> groups[if by-depth => it.depth else 0] = (groups[if by-depth => it.depth else 0] or []) ++ [it.b]
    ret = Infinity
    for k, bs of groups
      bs.sort (a, b) -> a - b
      for i from 1 til bs.length => if bs[i] - bs[i - 1] > 1e-9 => ret <?= bs[i] - bs[i - 1]
    if ret == Infinity => 1 else ret

  samples: (o = {}) -> sample-list.map -> {name: it.name, label: i18n(it.label, o.lng)}
  # 範例資料 ( 說明卡與樣式縮圖用第 0 組 ). o 可能沒傳 ( 舊 host ); 不可用 this ( 呼叫時可能是 mod 或 chart )
  sample: (o = {}) ->
    s = sample-list[o.idx] or sample-list.0
    ret = {raw: s.raw(o.lng), binding: JSON.parse(JSON.stringify s.binding)}
    if s.cfg => ret.cfg = s.cfg(o.lng)
    ret

  # 樣式預設集: 網站先把設定重設成預設值, 再深度合併 config. 所以只寫跟預設不同的部分
  styles:
    * id: \default, name: {en: "Default", "zh-TW": "預設"}, config: {}
    # 葉節點對齊在同一條線上, 直角折線從上層節點直接分出去, 是演化樹 / 階層分群常見的畫法
    * id: \dendrogram, name: {en: "Dendrogram", "zh-TW": "系統樹"}
      config:
        layout: {kind: \cluster}
        link: {style: \elbow, color: NEUTRAL, opacity: 0.9, width: 1.2}
        node: {size: 3}
    * id: \org, name: {en: "Org chart", "zh-TW": "組織圖"}
      config:
        layout: {orientation: \vertical}
        node: {shape: \box}
        link: {style: \elbow, color: NEUTRAL, opacity: 0.9}
    * id: \radial, name: {en: "Radial", "zh-TW": "放射狀"}
      config:
        layout: {orientation: \radial}
    * id: \radial-dendrogram, name: {en: "Radial dendrogram", "zh-TW": "放射系統樹"}
      config:
        layout: {orientation: \radial, kind: \cluster}
        link: {style: \elbow, opacity: 0.7}
        node: {size: 3}
    # 細直線加空心節點, 只有一種顏色, 適合當成說明文件裡的示意圖
    * id: \minimal, name: {en: "Minimal", "zh-TW": "極簡"}
      config:
        link: {style: \straight, color: \#999999, opacity: 0.8, width: 1}
        node: {style: \hollow, color-by: \single, size: 3.5}

  config: do ->
    c = chart.utils.config.from {preset: \default, legend: \legend, tip: \tip}
    auto = (def = \auto) -> {
      type: \color, default: def, presets: <[auto]>
      i18n: {en: {auto: "Auto"}, "zh-TW": {auto: "自動"}}
    }
    font = -> JSON.parse(JSON.stringify chart.utils.config.preset.font)
    # 圖例只在綁了顏色欄位時才有內容 ( 分支色的名字已經寫在節點旁, 不必再列一次 )
    c.legend.position.default = \bottom
    c.legend.sort.mode.default = \none
    c.tip.format.default = \.3~s
    # 預設配色: 核心的預設色盤有很淺的黃色, 細線與小圓點在白底上幾乎看不到, 換成都夠深的一組 ( preset 的物件共用, 複製一份再改 )
    c.palette = {} <<< c.palette <<< default:
      name: \tree
      colors: <[#3f7fd8 #e8760a #2a9d74 #d6455d #8a63d2 #b58900 #1f9bb4 #c2549d]>
    c <<<
      layout:
        kind: type: \choice, values: <[tree cluster]>, default: \tree, desc: {en: "tree places each level at its own depth; cluster ( a dendrogram ) lines all the end nodes up on one edge", "zh-TW": "tree 每一層依深度排列；cluster ( 系統樹 ) 讓所有末端節點對齊在同一邊"}
        orientation: type: \choice, values: <[horizontal vertical radial]>, default: \horizontal, desc: {en: "horizontal grows from left to right, vertical from top to bottom ( like an org chart ), radial outward from the center", "zh-TW": "horizontal 由左往右長，vertical 由上往下長 ( 像組織圖 )，radial 從中心往外長"}
        sort: type: \choice, values: <[none name value]>, default: \none, desc: {en: "order of the children under each node: none keeps the data order, name sorts by name, value puts the largest first", "zh-TW": "每個節點底下子節點的順序：none 照資料順序，name 依名稱，value 由大到小"}
        root-name: type: \text, default: '', desc: {en: "name of the top node added when the data has several top-level items ( always for category columns ); empty hides it and draws them as separate trees", "zh-TW": "資料有多個最上層項目時 ( 用分類欄位時一定如此 ) 補上的頂端節點名稱；空白則不畫它，各自畫成獨立的樹"}
      link:
        style: type: \choice, values: <[curve elbow straight]>, default: \curve, desc: {en: "shape of the lines between nodes: curve is a smooth bend, elbow uses right angles, straight draws a direct line", "zh-TW": "節點之間連線的形狀：curve 平滑曲線，elbow 直角折線，straight 直線"}
        width: type: \number, default: 1.5, min: 0.5, max: 10, step: 0.1, desc: {en: "thickness of the lines ( px )", "zh-TW": "連線的粗細 ( px )"}
        color: auto! <<< {desc: {en: "color of the lines; auto uses the color of the node each line leads to", "zh-TW": "連線的顏色；自動時使用連線所通往的節點的顏色"}}
        opacity: type: \number, default: 0.5, min: 0, max: 1, step: 0.05, desc: {en: "opacity of the lines ( 0 to 1 )", "zh-TW": "連線的不透明度 ( 0 到 1 )"}
      node:
        shape: type: \choice, values: <[circle box]>, default: \circle, desc: {en: "circle draws a dot with the name beside it; box draws a rounded card with the name inside, like an org chart ( radial layouts always use dots )", "zh-TW": "circle 畫圓點，名稱寫在旁邊；box 畫圓角卡片，名稱寫在裡面，像組織圖 ( 放射狀一律用圓點 )"}
        style: type: \choice, values: <[fill hollow]>, default: \fill, desc: {en: "fill draws solid dots, hollow draws rings", "zh-TW": "fill 畫實心圓點，hollow 畫空心圓圈"}
        size: type: \number, default: 4.5, min: 1, max: 30, step: 0.5, desc: {en: "radius of the dots, shrunk to fit when nodes are crowded ( px )", "zh-TW": "圓點的半徑，節點太擠時會自動縮小 ( px )"}
        size-by-value: type: \boolean, default: false, desc: {en: "scale the dots by value ( area ), from the size above up to the max size; needs the value column", "zh-TW": "依數值 ( 面積 ) 縮放圓點，從上面的大小到最大尺寸；需要綁定數值欄位"}
        max-size: type: \number, default: 14, min: 1, max: 60, step: 0.5, desc: {en: "radius of the dot with the largest value, when scaled by value ( px )", "zh-TW": "依數值縮放時，數值最大的圓點的半徑 ( px )"}
        color-by: type: \choice, values: <[branch depth single]>, default: \branch, desc: {en: "how nodes are colored when no color column is bound: branch gives each first-level branch its own color, depth colors by level, single uses the first palette color", "zh-TW": "沒有綁定顏色欄位時節點的配色：branch 每個第一層分支一個顏色，depth 依層級上色，single 全部用配色的第一色"}
        fill: auto! <<< {desc: {en: "color of all nodes; auto colors them by the color column or the color-by option", "zh-TW": "所有節點的顏色；自動時依顏色欄位或上色依據上色"}}
        stroke-width: type: \number, default: 1.5, min: 0, max: 10, step: 0.5, desc: {en: "thickness of the node outlines ( px )", "zh-TW": "節點外框的粗細 ( px )"}
      box:
        padding: type: \number, default: 0.5, min: 0, max: 3, step: 0.05, desc: {en: "space between the card edge and its text ( em )", "zh-TW": "卡片邊緣與文字之間的距離 ( em )"}
        radius: type: \number, default: 4, min: 0, max: 30, step: 0.5, desc: {en: "roundness of the card corners ( px )", "zh-TW": "卡片的圓角 ( px )"}
        fill-opacity: type: \number, default: 0.14, min: 0, max: 1, step: 0.01, desc: {en: "opacity of the card fill ( 0 to 1 ); the outline keeps the full color", "zh-TW": "卡片填色的不透明度 ( 0 到 1 )；外框維持原本的顏色"}
        max-width: type: \number, default: 9, min: 2, max: 40, step: 0.5, desc: {en: "widest a card may be ( em ); longer names are cut off with an ellipsis", "zh-TW": "卡片的最大寬度 ( em )；更長的名稱以刪節號截斷"}
        stack: type: \boolean, default: true, desc: {en: "in a vertical layout, stack the end cards under their parent in a column instead of spreading them in a row", "zh-TW": "垂直排列時，把末端的卡片在上層底下疊成一欄，而不是橫向排成一列"}
      label:
        show: type: \choice, values: <[all leaf none]>, default: \all, desc: {en: "which nodes get a name: all, only the end nodes ( leaf ), or none", "zh-TW": "哪些節點要寫名稱：all 全部，leaf 只有末端節點，none 都不寫"}
        font: (font! <<< size: (font!size <<< default: \.85em))
        max-width: type: \number, default: 12, min: 2, max: 60, step: 0.5, desc: {en: "longest a name may be before it is cut off with an ellipsis ( em )", "zh-TW": "名稱的最大長度，超過的以刪節號截斷 ( em )"}
        min-size: type: \number, default: 7, min: 4, max: 24, step: 0.5, desc: {en: "names shrink when the end nodes are crowded; below this size ( px ) the end names are hidden", "zh-TW": "末端節點太擠時名稱會縮小；小於這個字級 ( px ) 時就不顯示末端名稱"}
        value: type: \boolean, default: false, desc: {en: "write the value after each name ( sums for upper nodes ); needs the value column", "zh-TW": "在名稱後面寫上數值 ( 上層節點為加總 )；需要綁定數值欄位"}
        format: type: \format, default: \.3~s, desc: {en: "number format of the values, e.g. .3~s ( d3-format )", "zh-TW": "數值的格式，例如 .3~s ( d3-format )"}
        halo: auto! <<< {desc: {en: "outline drawn behind the names so lines don't cross them; auto uses the background color ( white when it is transparent )", "zh-TW": "名稱後方的外框，讓連線不會穿過文字；自動時用背景色 ( 背景透明時用白色 )"}}
      click:
        action: type: \choice, values: <[collapse filter none]>, default: \collapse, desc: {en: "what clicking a node does: collapse folds or unfolds its children, filter selects the data under it ( on a dashboard, filters the other charts ), none does nothing", "zh-TW": "點擊節點的作用：collapse 收合或展開它的子節點，filter 選取它底下的資料 ( 在儀表板上會篩選其他圖 )，none 沒有作用"}
      collapse:
        depth: type: \number, default: 0, min: 0, max: 20, step: 1, desc: {en: "how many levels below the top are unfolded at first; deeper nodes start collapsed. 0 unfolds everything", "zh-TW": "一開始展開到頂端以下第幾層，更深的節點先收合；0 表示全部展開"}
    c

  # 段落 ( tab ) 的說明, key 是段落的路徑. preset 的段落由 chart.utils.config.tabinfo 掛上來, 共用的 common 與 font 段落由核心補
  tabinfo: chart.utils.config.tabinfo({legend: \legend, tip: \tip}) <<<
    legend: desc: {en: "the list of values in the color column; shown when a color column is bound", "zh-TW": "顏色欄位裡的各個值；綁定顏色欄位時才顯示"}
    layout: desc: {en: "the kind of tree, which way it grows, and the order of the children", "zh-TW": "樹的類型、生長方向，以及子節點的順序"}
    link: desc: {en: "the lines connecting each node to its parent", "zh-TW": "連接每個節點與上層節點的線"}
    node: desc: {en: "shape, size and colors of the nodes", "zh-TW": "節點的形狀、大小與配色"}
    box: desc: {en: "look of the cards when the node shape is box", "zh-TW": "節點形狀為 box 時卡片的外觀"}
    label: desc: {en: "names and values written next to the nodes", "zh-TW": "寫在節點旁的名稱與數值"}
    click: desc: {en: "what happens when a node is clicked", "zh-TW": "點擊節點時的作用"}
    collapse: desc: {en: "which levels start folded", "zh-TW": "一開始收合哪些層級"}

  dimension:
    name: {type: \NCO, name: "name", priority: 10}
    # optional: 自動綁定找不到合適的欄位時不硬綁
    parent: {type: \NCO, name: "parent", priority: 15, optional: true}
    category: {type: \C, name: "category", priority: 20, multiple: true, optional: true}
    value: {type: \R, name: "value", priority: 30, optional: true}
    color: {type: \C, name: "color", priority: 40, optional: true}

  # 點擊只有在 filter 模式、而且綁了名稱時才會發 filter
  filter-dims: -> if @cfg and @cfg.click.action == \filter and @binding.name => <[name]> else []
  interactions: -> if @cfg and @cfg.click.action == \filter and @binding.name => {click: <[name]>} else {}

  init: ->
    self = @
    @tint = new chart.utils.tint!
    @g = view: @layout.get-group \view
    mk = (tag, cls) ~>
      n = document.createElementNS svgns, tag
      if cls => n.setAttribute \class, cls
      @g.view.appendChild n
    @g <<<
      root: mk \g, \tree
    @g.links = @g.root.appendChild document.createElementNS(svgns, \g)
    @g.nodes = @g.root.appendChild document.createElementNS(svgns, \g)
    @g.links.setAttribute \class, \links
    @g.nodes.setAttribute \class, \nodes
    @collapsed = new Set!
    @pos = new Map!
    @legend = new chart.utils.legend do
      layout: @layout
      name: \legend
      root: @root
      shape: (d) -> @setAttribute \fill, self.tint.get d.key
      cfg: selectable: true
    @legend.on \select, ~> @bind!; @resize!; @render!
    @tip = new chart.utils.tip {
      root: @root
      accessor: ({evt}) ~>
        n = evt.target and evt.target.closest and evt.target.closest \.node
        if !(n and d = n.__data__) => return null
        f = format.from(@cfg.tip.format or \.3~s)
        unit = (@binding.value or {}).unit or ''
        path = d.path.slice(0, -1).join ' / '
        more = if d.collapsed => "+#{d.hidden} #{t \more}" else ''
        return {
          group: path
          name: d.name or '-'
          value: if @binding.value and d.value? => "#{f d.value}#unit" else ''
          value-alt: more
        }
      range: ~> @layout.get-node \view .getBoundingClientRect!
    }
    @g.nodes.addEventListener \click, (e) ~>
      n = e.target and e.target.closest and e.target.closest \.node
      if !(n and d = n.__data__) => return
      @local.click d, e

  destroy: ->
    if @tip => @tip.destroy!
    if @legend => @legend.destroy!

  parse: ->
    items = if @binding.parent => @local.from-parent! else @local.from-category!
    # 換資料時才重設收合狀態 ( filter 也會走 parse, 那時不該重設 )
    sig = items.map((.id)).join \\u0001
    if sig != @sig =>
      @sig = sig
      @collapsed = new Set!
      @collapse-depth = null
    @items = items
    @full = null
    if !items.length => return
    try
      h = d3.stratify!id((.id)).parentId((.pid)) items
    catch e
      # 理論上 from-parent 已經處理過環與重名, 這裡只是保險
      console.warn "[@makechart/tree] #{e.message}"
      return
    h.sum (d) -> d.value or 0
    h.each-after (n) -> n.count = if n.children => n.children.reduce(((a, c) -> a + c.count), 0) else 1
    @full = h

  bind: ->
    if !@full => return @vis = null
    cfg = @cfg
    h = @full
    switch cfg.layout.sort
    | \name => h.sort (a, b) -> "#{a.data.name}".localeCompare("#{b.data.name}")
    | \value => h.sort (a, b) -> (b.value - a.value) or (a.data.idx - b.data.idx)
    | otherwise => h.sort (a, b) -> a.data.idx - b.data.idx
    # 起始的收合層數: 設定變了才重新套用, 之後使用者點開 / 收合的狀態保留
    depth = cfg.collapse.depth or 0
    hidden-root = @local.root-hidden!
    if @collapse-depth != depth =>
      @collapse-depth = depth
      @collapsed = new Set!
      if depth > 0 =>
        top = if hidden-root => 1 else 0
        h.each (n) ~> if n.children and n.depth >= top + depth => @collapsed.add n.id

    # 顏色的 key: 綁了顏色欄位就用它 ( 上層節點只有在底下全同色時才有顏色 ), 否則照 color-by
    by-color = !!@binding.color
    h.each-after (n) ->
      n.ckey = if !by-color => null
      else if !n.children => (if n.data.color? and n.data.color != '' => "#{n.data.color}" else null)
      else
        ks = Array.from(new Set(n.children.map (.ckey)))
        if ks.length == 1 => ks.0 else null
    if !by-color =>
      h.each (n) ->
        n.ckey = switch cfg.node.color-by
        | \depth => "depth:#{n.depth}"
        | \single => \single
        | otherwise =>
          # 第一層分支 ( depth 1 ) 一個顏色. 頂端節點本身沒有分支, 用中性色
          if n.depth == 0 => null else (n.ancestors![* - 2] or n).id
    # 先依資料順序取色, 之後畫的順序 ( 或圖例的順序 ) 不影響顏色
    @tint.set(cfg.palette or {})
    @tint.reset!
    if by-color =>
      keys = []
      h.leaves!map -> if it.ckey? and !(it.ckey in keys) => keys.push it.ckey
      keys.map ~> @tint.get it
      @legend.data keys.map -> {key: it, text: it}
    else
      h.each (n) ~> if n.ckey? => @tint.get n.ckey
      @legend.data []

    # 圖例關掉的 ( shrink ) 整支拿掉: 葉節點看自己的 key, 上層節點底下的葉節点全被拿掉時才拿掉
    gone = new Set!
    if by-color =>
      h.each-after (n) ~>
        if !n.children => (if n.ckey? and !@legend.is-visible(n.ckey) => gone.add n.id)
        else if n.children.every(-> gone.has it.id) => gone.add n.id
    # 實際要畫的樹: 從完整的樹抽出來, 收合與圖例關掉的子樹不畫. data 指回完整的節點
    collapsed = @collapsed
    vis = d3.hierarchy h, (n) ->
      if !n.children or collapsed.has(n.id) => return null
      n.children.filter -> !gone.has(it.id)
    @vis = vis

  resize: ->
    cfg = @cfg
    @tip.toggle(if cfg.tip.enabled? => cfg.tip.enabled else true)
    @legend.config({} <<< cfg.legend)
    @legend.update!
    lc = @root.querySelector('.pdl-layout').classList
    lc.toggle \legend-bottom, (cfg.legend.position == \bottom)
    lc.toggle \no-legend, !@legend.enabled!
    @layout.update false
    rbox = @root.getBoundingClientRect!
    lbox = @layout.get-box \legend
    ln = @layout.get-node(\view).parentNode
    gap = if @legend.enabled! => (parseFloat(getComputedStyle(ln).columnGap) or 0) else 0
    [w, h] = if cfg.legend.position == \bottom => [rbox.width, rbox.height - lbox.height - gap]
    else [rbox.width - lbox.width - gap, rbox.height]
    @layout.get-node \view .style <<< width: "#{w >? 0}px", height: "#{h >? 0}px"
    @layout.update false
    @geo = if @vis => @local.place(@layout.get-box \view) else null

  render: ->
    {cfg, geo, g, tint} = @
    tween = (n, attrs, opt = {}) ~> @anim.tween n, attrs, opt
    nodes = if geo => geo.nodes else []
    links = if geo => geo.links else []
    newpos = new Map(nodes.map -> [it.id, {x: it.x, y: it.y}])
    oldpos = @pos
    @pos = newpos
    # 新出現的從最近一個原本就在的祖先那裡長出來; 離開的縮回最近一個還在的祖先
    from-anc = (anc, map) -> for id in anc => if map.has(id) => return map.get(id)
    start-of = (d) -> oldpos.get(d.id) or from-anc(d.anc, oldpos) or from-anc(d.anc, newpos) or {x: d.x, y: d.y}
    end-of = (d) -> from-anc(d.anc, newpos) or {x: d.x, y: d.y}
    pt = (a, b, t) -> {x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t)}

    # 透明度: 被篩選排除的 ( 本身與底下都沒被選中 ) 用 common.subset.opacity, 圖例 dim 的用圖例的透明度
    dimmed = ((cfg.common or {}).subset or {}).opacity
    dimmed = if dimmed? => dimmed else 0.2
    f = ((@binding.name or {}).filter or {}).value
    opacity-of = (d) ~>
      o = 1
      if f and !d.names.some(-> it in f) => o = dimmed
      if d.ckey? and @binding.color and !@legend.is-selected(d.ckey) => o <?= @legend.opacity!
      o

    # ---- 連線
    lj = join root: g.links, tag: \path, cls: \link, data: links, key: (.id)
    lj.exit.map (n) ~>
      d = n.__data__
      from = n.__cur or {s: d.s, t: d.t}
      to = end-of d
      @anim.interrupt n
      tween n, {d: ((t) ~> geo.path(pt(from.s, to, t), pt(from.t, to, t), d)), opacity: 0}, {remove: true}
    lj.nodes.map (n) ~>
      d = n.__data__
      from = n.__cur or (s = start-of(d); {s, t: s})
      to = {s: newpos.get(d.pid), t: newpos.get(d.id)}
      n.setAttribute \fill, \none
      n.setAttribute \stroke-linejoin, \round
      if !n.__cur => n.setAttribute \opacity, 0
      tween n, do
        d: (t) ~>
          n.__cur = {s: pt(from.s, to.s, t), t: pt(from.t, to.t, t)}
          geo.path n.__cur.s, n.__cur.t, d
        stroke: d.lcolor
        "stroke-width": cfg.link.width ? 1.5
        "stroke-opacity": cfg.link.opacity ? 0.5
        opacity: opacity-of(d.child)

    # ---- 節點
    nj = join root: g.nodes, tag: \g, cls: \node, data: nodes, key: (.id)
    nj.exit.map (n) ~>
      d = n.__data__
      from = n.__cur or {x: d.x, y: d.y}
      to = end-of d
      tween n, {transform: ((t) -> p = pt(from, to, t); "translate(#{p.x},#{p.y})"), opacity: 0}, {remove: true}
    halo = if !is-auto(cfg.label.halo) => cfg.label.halo
    else if !is-auto(cfg.background) => cfg.background
    else \#fff
    clickable = cfg.click.action == \collapse or (cfg.click.action == \filter and !!@binding.name)
    nj.nodes.map (n) ~>
      d = n.__data__
      n.classList.toggle \clickable, (clickable and (cfg.click.action != \collapse or d.expandable))
      if !n.__cur => n.setAttribute \opacity, 0
      from = n.__cur or start-of(d)
      tween n, do
        transform: (t) -> n.__cur = p = pt(from, d, t); "translate(#{p.x},#{p.y})"
        opacity: opacity-of(d)
      sub = (tag, cls, want) ->
        j = join root: n, tag: tag, cls: cls, data: (if want => [d] else [])
        j.exit.map -> it.remove!
        j.nodes.0
      # 收合起來的節點外面多一圈, 表示底下還有東西
      if (m = sub \circle, \ring, (d.collapsed and !geo.box)) =>
        tween m, {r: d.r + 2.5, fill: \none, stroke: d.color, "stroke-width": 1, "stroke-opacity": 0.8}
      hollow = cfg.node.style == \hollow
      if (m = sub \circle, \dot, !geo.box) =>
        tween m, do
          r: d.r
          fill: if hollow => halo else d.color
          stroke: d.color
          "stroke-width": cfg.node.stroke-width ? 1.5
      if (m = sub \rect, \card, geo.box) =>
        tween m, do
          x: -d.bw / 2, y: -geo.bh / 2, width: d.bw, height: geo.bh
          rx: cfg.box.radius ? 4
          fill: d.color
          "fill-opacity": cfg.box.fill-opacity ? 0.14
          stroke: d.color
          # 收合的卡片外框加粗, 表示底下還有東西
          "stroke-width": (cfg.node.stroke-width ? 1.5) * (if d.collapsed => 2 else 1)
      # 標籤: 名稱, 加上數值 ( 小一點、淡一點 )
      if (m = sub \text, \label, !!d.label) =>
        l = d.label
        m.textContent = ''
        nm = m.appendChild document.createElementNS(svgns, \tspan)
        nm.textContent = l.text
        if l.value =>
          vs = m.appendChild document.createElementNS(svgns, \tspan)
          vs.textContent = l.value
          vs.setAttribute \fill-opacity, 0.65
          if geo.box =>
            vs.setAttribute \x, 0
            vs.setAttribute \dy, \1.2em
            vs.setAttribute \font-size, \.85em
          else vs.setAttribute \dx, \.35em
        m.setAttribute \x, l.x
        m.setAttribute \y, l.y
        m.setAttribute \text-anchor, l.anchor
        m.setAttribute \dy, l.dy
        if l.rotate => m.setAttribute \transform, "rotate(#{l.rotate})" else m.removeAttribute \transform
        m.setAttribute \fill, \currentColor
        m.setAttribute \pointer-events, \none
        if !geo.box and halo != \none =>
          m.setAttribute \stroke, halo
          m.setAttribute \stroke-width, 4
          m.setAttribute \stroke-linejoin, \round
          m.setAttribute \paint-order, \stroke
        else <[stroke stroke-width paint-order]>.map -> m.removeAttribute it
      # 感應區: 圓點太小時不好點, 多墊一個透明的圓
      if (m = sub \circle, \hit, !geo.box) =>
        m.setAttribute \r, (d.r + 4) >? 8
        m.setAttribute \fill, \transparent
    g.root.setAttribute \transform, "translate(#{geo and geo.ox or 0},#{geo and geo.oy or 0})"
    g.nodes.style.fontSize = if geo => "#{geo.fs}px" else ''
    g.nodes.setAttribute \class, "nodes #{(cfg.label.font.family or {}).className or ''}".trim!
    @legend.render!

  # 這張圖自己的工具方法. `local` 是核心保留給圖表的位置, 建構時會綁到實例上, 呼叫端寫 `@local.xxx()`
  local:
    # 有分類欄位時一定會補頂端節點; 父子關係的資料只在有多個最上層節點時補.
    # 補上的節點沒有名字 ( layout.root-name 空白 ) 時不畫, 各自成為獨立的樹
    root-hidden: -> !!(@full and @full.id == ROOT and !txt(@cfg.layout.root-name))

    # 父子關係: 每列一個節點, parent 對到別列的 name. 名字重複的補序號,
    # parent 指向第一個同名的; 對不到的 parent 與環都當成最上層
    from-parent: ->
      seen = new Map!
      items = []
      @data.map (d, i) ~>
        name = txt d.name
        if !name => return
        k = (seen.get(name) or 0) + 1
        id = if k > 1 => "#name\u0000#k" else name
        seen.set name, k
        items.push {id, name, pname: txt(d.parent), value: num(d.value), color: d.color, idx: i, rname: d.name, _raw: d._raw}
      ids = new Set(items.map (.id))
      items.map -> it.pid = if it.pname and ids.has(it.pname) and it.pname != it.id => it.pname else null
      # 環: 從每個節點往上走, 回到走過的節點就把這一條斷開
      byid = new Map(items.map -> [it.id, it])
      items.map (it) ->
        visited = new Set([it.id])
        n = it
        while n.pid
          if visited.has(n.pid) =>
            n.pid = null
            break
          visited.add n.pid
          n = byid.get n.pid
      roots = items.filter -> !it.pid
      if roots.length > 1 =>
        roots.map -> it.pid = ROOT
        items.unshift {id: ROOT, name: txt(@cfg.layout.root-name), pid: null, idx: -1, virtual: true}
      items

    # 分類路徑: 每一列沿著分類欄位一層層往下, 最後接上名稱 ( 有綁的話 ) 當末端節點.
    # 尾巴空白的分類格略過, 所以不同列的深度可以不同
    from-category: ->
      items = [{id: ROOT, name: txt(@cfg.layout.root-name), pid: null, idx: -1, virtual: true}]
      byid = new Map([[ROOT, items.0]])
      seen = new Map!
      has-name = !!@binding.name
      @data.map (d, i) ~>
        cats = [].concat(if d.category? => d.category else []).map txt
        while cats.length and !cats[* - 1] => cats.pop!
        # 中間的空格補成「-」, 不然路徑會斷在中間
        cats = cats.map -> it or '-'
        name = if has-name => txt(d.name) else ''
        if !cats.length and !name => return
        pid = ROOT
        cats.map (c, j) ->
          id = "#pid\u0001#c"
          if !byid.has(id) =>
            byid.set id, item = {id, name: c, pid, idx: i}
            items.push item
          pid := id
        v = num d.value
        if name =>
          base = "#pid\u0002#name"
          k = (seen.get(base) or 0) + 1
          seen.set base, k
          id = if k > 1 => "#base\u0000#k" else base
          items.push {id, name, pid, value: v, color: d.color, idx: i, rname: d.name, _raw: d._raw}
        else
          # 沒有名稱: 值加在最後一層分類上 ( 它就是末端節點 )
          last = byid.get pid
          if v? => last.value = (last.value or 0) + v
          if d.color? => last.color = d.color
          last._raw = d._raw
      # 只有一個最上層分類, 又沒有替頂端命名時, 直接拿它當頂端
      tops = items.filter -> it.pid == ROOT
      if tops.length == 1 and !txt(@cfg.layout.root-name) =>
        items.shift!
        tops.0.pid = null
      items

    # 這個節點 ( 含底下 ) 的資料列名稱, filter 用的是 name 那一欄的值
    names-of: (n) ->
      ret = []
      n.each-before (c) -> if c.data.rname? and c.data.rname != '' => ret.push c.data.rname
      ret

    click: (d, evt) ->
      act = @cfg.click.action
      if act == \collapse =>
        if !d.expandable => return
        if @collapsed.has(d.id) => @collapsed.delete d.id else @collapsed.add d.id
        @bind!; @resize!; @render!
      else if act == \filter and @binding.name =>
        ks = d.names
        if !ks.length => return
        vs = (((@binding.name or {}).filter or {}).value or []).slice!
        vs = if evt and evt.shiftKey =>
          if ks.every(-> it in vs) => vs.filter (-> !(it in ks)) else vs ++ ks.filter(-> !(it in vs))
        else if vs.length == ks.length and ks.every(-> it in vs) => []
        else ks
        @filter {name: (if vs.length => {type: \index, value: vs} else undefined)}, true

    # 版面: 跑 tree / cluster, 決定字級、節點大小、留白, 回傳每個節點的位置與畫連線的函式
    place: (box) ->
      cfg = @cfg
      [W, H] = [box.width, box.height]
      vis = @vis
      orient = cfg.layout.orientation or \horizontal
      radial = orient == \radial
      hz = orient == \horizontal
      box-mode = cfg.node.shape == \box and !radial
      cluster = cfg.layout.kind == \cluster
      hide-root = @local.root-hidden!
      lay = (if cluster => d3.cluster! else d3.tree!).size([1, 1])
      lay.separation (a, b) -> (if a.parent == b.parent => 1 else 2) / (if radial => (a.depth or 1) else 1)
      # 組織圖: 底下全是末端的上層, 末端改成直向疊在它下面 ( 不然一層幾十個末端只能擠成一排 ).
      # 版面先拿掉這些末端, 上層就成了末端, 位置排好後末端再沿用上層的位置
      stack = box-mode and !hz and on-off(cfg.box.stack, true)
      stackable = (n) -> stack and n.children and n.children.length and n.children.every(-> !it.children)
      base = if stack => d3.hierarchy(vis, (n) -> if stackable(n) => null else n.children) else vis
      lay base
      if stack =>
        base.each (ln) -> ln.data <<< x: ln.x, y: ln.y
        vis.each (n) -> if n.parent and stackable(n.parent) =>
          n <<< x: n.parent.x, y: n.parent.y, k: n.parent.children.indexOf(n) + 1
      all = vis.descendants!
      shown = if hide-root => all.filter(-> it.depth > 0) else all
      if !shown.length => return null

      # 深度方向: 拿掉不畫的頂端後重新攤到 0 ~ 1
      ys = shown.map (.y)
      [y0, y1] = [Math.min.apply(Math, ys), Math.max.apply(Math, ys)]
      bs = shown.map (.x)
      [b0, b1] = [Math.min.apply(Math, bs), Math.max.apply(Math, bs)]
      list = shown.map (n) ->
        # 放射狀不重新攤: 頂端不畫時第一層也要離開圓心
        u = if radial => (if y1 > 0 => n.y / y1 else 0)
        else if y1 > y0 => (n.y - y0) / (y1 - y0) else 0.5
        b = if b1 > b0 => (n.x - b0) / (b1 - b0) else 0.5
        n.__it = {n, u, b, depth: n.depth, leaf: !n.children, k: n.k or 0, stacked: !!n.k}
      leaves = list.filter (.leaf)

      # 同一層的左右鄰居有多遠 ( 0 ~ 1 ). 卡片的寬度、垂直時上層名稱的長度都受它限制
      groups = {}
      list.filter(-> !it.stacked).map -> (groups[it.depth] ?= []).push it
      for k, g of groups
        g.sort (a, b) -> a.b - b.b
        g.map (it, i) ->
          it.nl = if i > 0 => it.b - g[i - 1].b else Infinity
          it.nr = if i < g.length - 1 => g[i + 1].b - it.b else Infinity
      # 疊放的末端跟上層用同一欄
      list.filter((.stacked)).map -> it <<< it.n.parent.__it{nl, nr}

      group = @g.nodes
      group.style.fontSize = ''
      group.style.fontSize = "#{(cfg.label.font or {}).size or '.85em'}"
      base = parseFloat(getComputedStyle(group).fontSize) or 12
      min-size = cfg.label.min-size or 7
      show = cfg.label.show or \all
      gap-b = min-gap(if box-mode => list.filter(-> !it.stacked) else leaves, !hz or box-mode)
      breadth-len = if radial => Math.PI * (W <? H) * 0.6 else if hz => H else W
      gap-px = gap-b * breadth-len
      fmt = format.from(cfg.label.format or \.3~s)
      with-value = cfg.label.value and !!@binding.value

      # 標籤文字
      list.map (it) ->
        # it.n 是要畫的樹的節點, .data 是完整樹的節點, 再 .data 才是資料
        d = it.n.data.data
        want = d.name? and d.name != '' and (if it.leaf => show != \none else show == \all)
        it.text = if want => "#{d.name}" else ''
        it.vtext = if want and with-value and it.n.data.value? => fmt(it.n.data.value) else ''

      # 字級: 末端節點太擠時縮小, 小於 min-size 就不寫末端的名稱 ( 上層節點通常不擠, 維持原本的字級 ).
      # 垂直時末端名稱橫放在節點下方, 放不下才轉直, 轉直之後一樣看相鄰的距離
      fs = base
      if !box-mode =>
        crowded = hz or radial
        if !crowded =>
          m0 = text-metric group
          crowded = leaves.some -> it.text and m0.w(it.text) > gap-px * 0.92
          m0.done!
        if crowded =>
          fs = base <? (gap-px * 0.9)
          if fs < min-size =>
            leaves.map -> it.text = it.vtext = ''
            fs = base
      fs = fs >? min-size
      group.style.fontSize = "#{fs}px"
      m = text-metric group
      maxw = (cfg.label.max-width or 12) * fs

      # 節點大小: 依數值時用面積 ( 半徑開根號 )
      vmax = Math.max.apply(Math, [0] ++ list.map -> it.n.data.value or 0)
      r0 = cfg.node.size or 4.5
      r-cap = (gap-px * 0.42) >? 1.5
      by-value = cfg.node.size-by-value and !!@binding.value and vmax > 0
      list.map (it) ->
        r = r0
        if by-value => r = r0 + ((cfg.node.max-size or 14) - r0) * Math.sqrt((it.n.data.value or 0) / vmax)
        it.r = (r <? r-cap) >? 1.5

      # 卡片: 每張的寬度看自己的名稱, 但不超過 max-width, 也不超過與同一層鄰居的距離
      if box-mode =>
        pad = (cfg.box.padding ? 0.5) * fs
        lines = if with-value => 2 else 1
        bh = fs * 1.25 * lines + pad * 2
        bw-max = (cfg.box.max-width or 9) * fs + pad * 2
        if hz =>
          # 卡片沿深度排, 卡片之間要留給連線的空間
          levels = new Set(list.map (.u)).size
          bw-max <?= (W / (levels >? 1)) - 16
          bh <?= (gap-px * 0.8) >? (fs * 1.4)
        # 疊放的末端往右縮排, 連線從上層卡片的左側往下接
        indent = fs * 1.2
        list.map (it) ->
          tw = m.w(it.text) >? (if it.vtext => m.w(it.vtext) * 0.85 else 0)
          w = (tw + pad * 2) <? bw-max
          # 兩張相鄰的卡片各往對方伸一半, 所以寬度最多是到最近鄰居的距離 ( 留一點縫 )
          if !hz => w <?= (it.nl <? it.nr) * W * 0.9 - 6 - (if it.stacked => indent else 0)
          it.bw = w >? (fs * 1.5)
          it.text = ellipsis it.text, it.bw - pad * 2, m.w
          it.vtext = ellipsis it.vtext, (it.bw - pad * 2) / 0.85, m.w
          # dx: 卡片中心相對於這一欄 ( 上層的位置 ) 的偏移. ext 也是相對於這一欄
          it.dx = if it.stacked => -it.n.parent.__it.bw / 2 + indent + it.bw / 2 else 0
          it.ext = {x: [it.dx - it.bw / 2, it.dx + it.bw / 2], y: [-bh / 2, bh / 2]}

      # 圓點: 名稱放旁邊. 每個節點記下標籤相對節點的位置與外框 ( 決定留白用 )
      else
        cap = if radial => maxw <? ((W <? H) * 0.22) else if hz => maxw <? (W * 0.3) else maxw
        list.map (it) ->
          c = cap
          # 垂直時上層的名稱寫在節點右邊, 不要伸到右邊的鄰居那裡
          if !hz and !radial and !it.leaf => c <?= it.nr * W * 0.9 - it.r - GAP * 2
          it.text = ellipsis it.text, (c - (if it.vtext => m.w(it.vtext) + fs * 0.35 else 0)) >? (fs * 2), m.w
          it.tw = if it.text => m.w(it.text) + (if it.vtext => m.w(it.vtext) + fs * 0.35 else 0) else 0
        # 水平時同一層的上層名稱上下太近就會疊在一起, 由上往下, 跟前一個留著的太近就不寫
        # 名稱寫在節點的左上或左下 ( 見下面 ), 用它實際佔的上下範圍比
        if hz =>
          for k, g of groups
            last = -Infinity
            g.filter(-> !it.leaf and it.text).map (it) ->
              p = it.n.parent and it.n.parent.__it
              y = it.b * H * 0.92
              [t, b] = if p and it.b > p.b + 1e-9 => [y + it.r + 2, y + it.r + 2 + fs * 1.15]
              else [y - it.r - 2 - fs * 1.15, y - it.r - 2]
              if t < last + 1 => it.text = it.vtext = ''; it.tw = 0
              else last := b
        # 垂直時末端的名字放在下方, 相鄰節點太近就轉成直的
        rot = !hz and !radial and (leaves.some -> it.tw > gap-px * 0.92)
        list.map (it) ->
          {r, tw} = it
          d = r + GAP
          if !it.text => return it.ext = {x: [-r, r], y: [-r, r]}
          # 依數值放大的圓點可能比字還高, 外框要取兩者的大者
          hh = (fs / 2) >? r
          if hz =>
            # 上層的名字放在節點左邊偏上或偏下: 連進來的線接到節點中間, 寫在正左邊會被線從字中間穿過.
            # 線從上方斜進來 ( 節點在上層的下方 ) 就寫在左下, 否則寫在左上
            p = it.n.parent and it.n.parent.__it
            below = !!(p and it.b > p.b + 1e-9)
            it.lab = if it.leaf => {x: d, y: 0, anchor: \start, dy: \.35em}
            else {x: -(r * 0.7 + 2), y: (if below => r + 2 else -(r + 2)), anchor: \end, dy: (if below => \.95em else \-.25em)}
            it.ext = if it.leaf => {x: [-r, d + tw], y: [-hh, hh]}
            else if below => {x: [-(r * 0.7 + 2) - tw, r], y: [-r, r + 2 + fs * 1.1]}
            else {x: [-(r * 0.7 + 2) - tw, r], y: [-(r + 2 + fs * 1.1), r]}
          else if !radial =>
            if it.leaf =>
              it.lab = if rot => {x: d, y: 0, anchor: \start, dy: \.35em, rotate: 90} else {x: 0, y: d, anchor: \middle, dy: \.8em}
              it.ext = if rot => {x: [-hh, hh], y: [-r, d + tw]} else {x: [-(tw / 2 >? r), tw / 2 >? r], y: [-r, d + fs * 1.1]}
            else
              it.lab = {x: d, y: 0, anchor: \start, dy: \.35em}
              it.ext = {x: [-r, d + tw], y: [-hh, hh]}

      # 留白與位置
      geo = {fs, box: box-mode}
      if box-mode => geo <<< {bh, indent}
      pos = (it, ax, ay) ->
        if hz => [ax.a + it.u * ax.span, ay.a + it.b * ay.span]
        else [ax.a + it.b * ax.span, ay.a + it.u * ay.span]
      if radial =>
        # 角度頭尾留一格, 第一個與最後一個末端節點才不會疊在一起
        n = leaves.length >? 1
        sweep = Math.PI * 2 * (n - 1) / n
        list.map -> it.a = it.b * sweep
        # 標籤往外寫的話, 文字的尾端在半徑 rr + d + tw 的地方, 要算進外框
        bbox = (R) ->
          [x0, y0, x1, y1] = [Infinity, Infinity, -Infinity, -Infinity]
          add = ([x, y], e) ->
            x0 <?= x - e
            x1 >?= x + e
            y0 <?= y - e
            y1 >?= y + e
          list.map (it) ->
            rr = it.u * R
            add polar(it.a, rr), it.r + 1
            if it.text and it.out => add polar(it.a, rr + it.r + GAP + it.tw), fs / 2
            if it.text and it.center =>
              [x, y] = polar(it.a, rr)
              add [x, y + it.r + GAP + fs * 0.6], (it.tw / 2) >? (fs * 0.6)
          [x0, y0, x1, y1]
        fit = ->
          [lo, hi] = [1, (W >? H)]
          for i from 0 til 30
            mid = (lo + hi) / 2
            [x0, y0, x1, y1] = bbox mid
            if (x1 - x0) <= W and (y1 - y0) <= H => lo = mid else hi = mid
          lo
        # 末端往外寫, 上層往內寫 ( 跟連線重疊得少 ); 圓心那個橫寫在下方.
        # 靠近圓心的上層往內放不下時也橫寫在節點下方 - 往外寫會撞到下一層往內寫的名字
        list.map -> it.out = it.leaf; it.center = it.u == 0
        R = fit!
        list.map -> if !it.leaf and !it.center and (it.u * R - it.r - GAP - it.tw) < fs * 2 => it.center = true
        R = fit!
        [x0, y0, x1, y1] = bbox R
        list.map (it) ->
          it.rr = it.u * R
          [it.x, it.y] = polar it.a, it.rr
          if !it.text => return
          d = it.r + GAP
          if it.center => return it.lab = {x: 0, y: d, anchor: \middle, dy: \.75em}
          # 文字沿著半徑方向. 左半邊轉 180 度, 字才不會倒過來
          deg = it.a * 180 / Math.PI - 90
          left = it.a > Math.PI
          side = (if it.out => 1 else -1) * (if left => -1 else 1)
          # 往內寫的上層名稱會落在連進來的那條線上, 整行往旁邊挪開, 字寫在線的一側
          it.lab = if it.out => {x: side * d, y: 0, anchor: (if side > 0 => \start else \end), dy: \.35em, rotate: (if left => deg + 180 else deg)}
          else {x: side * d, y: -2, anchor: (if side > 0 => \start else \end), dy: \-.2em, rotate: (if left => deg + 180 else deg), raised: true}
        # 上層的名稱互相碰撞 ( 多半在圓心附近 ) 時, 較深的那個不寫. 末端的名字先放, 上層由淺到深.
        # 每個名稱沿著文字方向取幾個點, 兩個名稱有點靠得比字高還近就算撞到
        pts-of = (it) ->
          l = it.lab
          if l.rotate? =>
            t = l.rotate * Math.PI / 180
            [ux, uy, vx, vy] = [Math.cos(t), Math.sin(t), -Math.sin(t), Math.cos(t)]
            shift = if l.raised => -2 - fs * 0.5 else 0
            [sx, sy] = [it.x + ux * l.x + vx * shift, it.y + uy * l.x + vy * shift]
            [a, b] = if l.anchor == \start => [0, it.tw] else [-it.tw, 0]
          else
            [ux, uy] = [1, 0]
            [sx, sy] = [it.x, it.y + l.y + fs * 0.4]
            [a, b] = [-it.tw / 2, it.tw / 2]
          n = Math.ceil((b - a) / (fs * 0.4)) >? 1
          [0 to n].map (i) -> v = a + (b - a) * i / n; [sx + ux * v, sy + uy * v]
        kept = []
        hit = (ps) -> ps.some ([x, y]) -> kept.some ([p, q]) -> (x - p) ** 2 + (y - q) ** 2 < (fs * 0.75) ** 2
        list.filter(-> it.leaf and it.text).map -> kept ++= pts-of it
        list.filter(-> !it.leaf and it.text).sort((a, b) -> a.depth - b.depth).map (it) ->
          ps = pts-of it
          if hit(ps) => it.text = it.vtext = ''
          else kept ++= ps
        geo <<< ox: W / 2 - (x0 + x1) / 2, oy: H / 2 - (y0 + y1) / 2, R: R
      else
        xs = list.map (it) -> {u: (if hz => it.u else it.b), lo: it.ext.x.0, hi: it.ext.x.1}
        ys = list.map (it) -> {u: (if hz => it.b else it.u), lo: it.ext.y.0, hi: it.ext.y.1}
        ax = fit-axis xs, W
        ay = fit-axis ys, H
        list.map (it) ->
          [it.x, it.y] = pos it, ax, ay
          it.x += it.dx or 0
        # 有疊放時, 深度方向要留給疊起來的那幾列: 每一層的間距取讓最下面那張卡片還放得下的最大值
        if stack and list.some((.stacked)) =>
          S = bh + fs * 0.5
          avail = H - bh - 2
          span = Math.min.apply(Math, [avail] ++ list.filter(-> it.u > 0).map -> (avail - it.k * S) / it.u)
          span = span >? (bh * 1.5)
          list.map -> it.y = bh / 2 + 1 + it.u * span + it.k * S
        geo <<< ox: 0, oy: 0
      m.done!

      # 顏色與標籤內容
      tint = @tint
      color-of = (n) ~>
        if !is-auto(cfg.node.fill) => return cfg.node.fill
        if n.ckey? => tint.get n.ckey else NEUTRAL
      byid = new Map(list.map -> [it.n.data.id, it])
      geo.nodes = list.map (it) ~>
        full = it.n.data
        anc = full.ancestors!.slice(1).map (.id)
        names = @local.names-of full
        path = full.ancestors!.reverse!.filter(-> !(it.data.virtual and !it.data.name)).map (.data.name)
        lab = if !it.text => null
        else if box-mode => {x: 0, y: (if it.vtext => -fs * 0.6 else 0), anchor: \middle, dy: \.35em, text: it.text, value: it.vtext}
        else (it.lab or {}) <<< {text: it.text, value: it.vtext}
        {
          id: full.id, name: full.data.name, x: it.x, y: it.y, r: it.r, a: it.a, rr: it.rr, bw: it.bw, stacked: it.stacked
          color: color-of(full), ckey: full.ckey, value: (if @binding.value => full.value else null)
          leaf: it.leaf, expandable: !!full.children, collapsed: !!(full.children and !it.n.children)
          hidden: full.count, anc, names, path, label: lab, _raw: full.data._raw
        }
      nodes-by-id = new Map(geo.nodes.map -> [it.id, it])
      geo.links = geo.nodes
        .filter (d) -> d.anc.length and nodes-by-id.has(d.anc.0)
        .map (d) ->
          lc = if is-auto(cfg.link.color) => d.color else cfg.link.color
          {id: d.id, pid: d.anc.0, anc: d.anc, child: d, lcolor: lc, x: d.x, y: d.y, s: nodes-by-id.get(d.anc.0), t: d}

      # 連線: s / t 是兩端 ( 可能是補間中的位置 ). 卡片從邊緣接出去; 放射狀時換成極座標畫
      style = cfg.link.style or \curve
      geo.path = (s, t, d) ->
        if radial =>
          a0 = Math.atan2(s.x, -s.y)
          a1 = Math.atan2(t.x, -t.y)
          r0 = Math.hypot(s.x, s.y)
          r1 = Math.hypot(t.x, t.y)
          # 父節點在圓心時角度沒有意義, 用子節點的
          if r0 < 0.5 => a0 = a1
          da = a1 - a0
          while da > Math.PI => da -= Math.PI * 2
          while da < -Math.PI => da += Math.PI * 2
          a1 = a0 + da
          p = (a, r) -> polar(a, r).join(' ')
          switch style
          | \straight => "M#{s.x} #{s.y}L#{t.x} #{t.y}"
          | \elbow =>
            rc = if cluster => r0 else (r0 + r1) / 2
            "M#{s.x} #{s.y}L#{p a0, rc}A#rc #rc 0 0 #{if da > 0 => 1 else 0} #{p a1, rc}L#{t.x} #{t.y}"
          | otherwise =>
            rm = (r0 + r1) / 2
            "M#{s.x} #{s.y}C#{p a0, rm} #{p a1, rm} #{t.x} #{t.y}"
        else
          # 卡片: 從上層卡片的邊緣接到子卡片的邊緣
          [sx, sy, tx, ty] = [s.x, s.y, t.x, t.y]
          # 疊放的末端: 從上層卡片的左下沿著左側往下, 再橫著接到卡片的左邊
          if d.child.stacked =>
            lx = sx - d.s.bw / 2 + geo.indent / 2
            return "M#lx #{sy + bh / 2}V#{ty}H#{tx - d.child.bw / 2}"
          if box-mode =>
            if hz => sx += d.s.bw / 2; tx -= d.child.bw / 2
            else sy += bh / 2; ty -= bh / 2
          switch style
          | \straight => "M#sx #{sy}L#tx #ty"
          | \elbow =>
            # 系統樹 ( cluster ) 的轉折在上層節點, 其他在兩層之間
            # 卡片寬度不一, 轉折用兩個中心的中點, 同一層的轉折才會對齊
            if hz =>
              mx = if cluster and !box-mode => sx else (s.x + t.x) / 2
              "M#sx #{sy}H#{mx}V#{ty}H#tx"
            else
              my = if cluster and !box-mode => sy else (sy + ty) / 2
              "M#sx #{sy}V#{my}H#{tx}V#ty"
          | otherwise =>
            if hz => "M#sx #{sy}C#{(sx + tx) / 2} #sy #{(sx + tx) / 2} #ty #tx #ty"
            else "M#sx #{sy}C#sx #{(sy + ty) / 2} #tx #{(sy + ty) / 2} #tx #ty"
      geo
