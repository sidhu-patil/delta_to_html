# Delta_To_HTML

Converts Quill Delta, as used by [flutter_quill](https://pub.dev/packages/flutter_quill), to HTML and back.

## Usage

```dart
import 'package:delta_to_html/delta_to_html.dart';

// Delta to HTML
List delta = quillController.document.toDelta().toJson();
String html = DeltaToHTML.encodeJson(delta);

// HTML to Delta
quillController.document = Document.fromJson(DeltaToHTML.decodeHtml(html));
```

| Delta | HTML |
| --- | --- |
| `{"insert":"Hello","attributes":{"bold":true}}` | `<b>Hello</b>` |
| `{"insert":"Title"}, {"insert":"\n","attributes":{"header":1,"align":"center"}}` | `<h1 style='text-align:center'>Title</h1>` |
| `{"insert":"Item"}, {"insert":"\n","attributes":{"list":"bullet"}}` | `<ul><li>Item</li></ul>` |

## Options

```dart
DeltaToHTML.encodeJson(
  delta,
  options: HtmlOptions(
    useCssClasses: true,
    paragraphTag: 'p',
    linkTarget: '_blank',
    embedBuilders: {
      // The result is not escaped, so escape user content yourself
      'mention': (value, attributes) =>
          '<b>@${const HtmlEscape().convert('$value')}</b>', // from dart:convert
    },
  ),
);
```

| Option | Default | Effect |
| --- | --- | --- |
| `useCssClasses` | `false` | Writes Quill class names such as `ql-align-center` instead of inline styles. Needs Quill's stylesheet or your own. |
| `paragraphTag` | none | Wraps plain lines in this tag. By default they are written as `text<br>`. |
| `inlineCodeStyle`, `codeBlockStyle` | grey background | Inline CSS for code. Use `''` for none. |
| `linkTarget` | none | Sets `target` on links and adds `rel='noopener'`. |
| `argbColors` | `true` | Reads 8-digit colors as `#AARRGGBB`, as flutter_quill saves them. Use `false` for `#RRGGBBAA`. |
| `embedBuilders` | none | Your own HTML for embeds, by type. Also replaces built-in embeds. |

## Supported
  - Bold, Italic, Underline, Strike
  - Color, Background Color
  - Font, Size
  - Superscript/Subscript
  - Link, Inline Code
  - Header, Blockquote
  - Code Block, with language
  - Ordered, Bullet and Check Lists, with nesting
  - Text Alignment, Text Direction, Indent, Line Height
  - Image, with size, margin, alignment and `alt`
  - Video (YouTube and Vimeo use their player)
  - Line and Divider
  - Formula (the source is output in a `ql-formula` span; rendering it needs a library such as KaTeX)

Embeds without a builder are output as `<span data-unsupported-embed='type'></span>`. Unknown text formats are ignored and the text is kept.

## HTML to Delta
`decodeHtml` reads the HTML written by this package and common HTML from other sources. Some things can't be converted exactly:
  - Tables become one line per cell.
  - Formats that Quill doesn't have are dropped, and their text is kept.
  - `<hr>` becomes a `divider` embed. The editor needs an embed builder for it, as it does for images, videos and formulas.
  - Custom embeds, and images or videos inside code blocks, are not converted back.
  - Colors set directly on inline code are treated as its styling and dropped.
  - Spaces at the end of a line are dropped, as browsers do.

## Security
Text and attribute values are HTML-escaped, and `javascript:`, `vbscript:` and unsafe `data:` URLs are removed. The output of your own `embedBuilders` is not escaped. If you show content from untrusted users, still run the result through an HTML sanitizer.
