# @makechart/tree

Tree chart for makechart: a tidy tree, a dendrogram ( cluster ), an org chart with cards, or a radial tree.


## Data

Two shapes, picked automatically by which dimensions are bound:

 - `name` + `parent`: one row per node, `parent` is another row's `name`. Rows with an empty or unknown parent are top-level nodes.
 - `category` ( multiple ) + `name`: each row is a path down the category columns, ending at `name`. Empty trailing cells are skipped.

When there are several top-level items, a top node is added; name it with `layout.rootName`, or leave it empty to draw separate trees.


## Dimensions

 - `name` ( NCO ): node name ( the end node in the category shape ). Filters use this column.
 - `parent` ( NCO, optional ): name of the parent node.
 - `category` ( C, multiple, optional ): category path, one column per level.
 - `value` ( R, optional ): summed up to upper nodes; used for dot sizes, value labels and the tooltip.
 - `color` ( C, optional ): colors the end nodes and shows a legend; upper nodes get a color only when everything under them shares it.


## Config

 - `layout`: `kind` ( tree / cluster ), `orientation` ( horizontal / vertical / radial ), `sort`, `rootName`
 - `link`: `style` ( curve / elbow / straight ), `width`, `color`, `opacity`
 - `node`: `shape` ( circle / box ), `style`, `size`, `sizeByValue`, `maxSize`, `colorBy` ( branch / depth / single ), `fill`, `strokeWidth`
 - `box`: card `padding`, `radius`, `fillOpacity`, `maxWidth`, `stack`
 - `label`: `show` ( all / leaf / none ), `font`, `maxWidth`, `minSize`, `value`, `format`, `halo`
 - `click`: `action` ( collapse / filter / none )
 - `collapse`: `depth`
 - plus the shared `legend`, `tip`, palette, font and background options


## Styles

`default`, `dendrogram`, `org`, `radial`, `radial-dendrogram`, `minimal`.


## Test

    npm run build
    npm test
