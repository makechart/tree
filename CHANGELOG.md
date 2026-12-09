# Change Logs

## v0.0.1

 - init release: tree / dendrogram / org chart, built on the lite base ( `@makechart/base/lite` ) with `d3-hierarchy`
 - two data shapes, picked automatically:
   - `name` + `parent`: one row per node, parent pointing at another row's name. duplicated names get a counter, missing parents and cycles become top-level nodes
   - `category` ( multiple ) + optional `name`: a path of category columns per row, with `name` as the end node. empty trailing cells are skipped, so rows can have different depths
 - a top node is added when there are several top-level items; `layout.rootName` names it, or leave it empty to draw separate trees
 - optional `value` ( summed up to upper nodes ) for dot sizes, labels and tooltip, and optional `color` column with a legend
 - `layout`: `tree` or `cluster` ( dendrogram ), `horizontal` / `vertical` / `radial`, sibling sort by name or value
 - `link`: `curve`, `elbow` or `straight` lines, colored by branch or a fixed color
 - `node`: dots ( fill / hollow, optionally sized by value ) or `box` cards ( org chart ). in vertical box layouts, end cards are stacked in a column under their parent ( `box.stack` )
 - colors by first-level branch, depth or a single color, with a palette whose colors are all dark enough for thin lines
 - labels: crowded end names shrink and are hidden below `label.minSize`, long names are cut off with an ellipsis, a halo keeps lines from crossing them, radial labels follow the angle
 - upper-node names are placed beside the incoming line instead of on it ( above-left or below-left in horizontal trees, off to one side of the radius in radial trees ); upper-node names that would overlap are hidden, the deeper one first
 - click a node to collapse / expand its children ( `click.action: collapse`, with an animation ), or to filter by the names under it ( `click.action: filter` ); `collapse.depth` folds deeper levels at first
 - `samples`: organization ( parent column ), project files ( category columns with value ) and animal groups ( radial ), in en and zh-TW
 - `styles`: `default`, `dendrogram`, `org`, `radial`, `radial-dendrogram`, `minimal`
