## 1.0.0
The generated HTML has changed in this version. Check any code that depends on the exact output.
- Text is now HTML-escaped, and script URLs (`javascript:` etc.) are removed.
- Fixed text between two blocks being placed inside the second block.
- Fixed combined block attributes (e.g. header + align) overwriting each other.
- Consecutive list items, code lines and quote lines now share one element. Indented list items are nested.
- Fixed ordered lists restarting when an item contains formatted text.
- Fixed empty block lines being dropped.
- Fixed crashes on empty/null attributes and unmodifiable lists. The input list is no longer modified.
- Fixed malformed image attributes.
- Videos use `<video>`, or an `<iframe>` player for YouTube and Vimeo.
- Indent uses CSS padding instead of `&emsp;`.
- Add Support of `Superscript/Subscript`, `Formula`, `Divider`, `Line Height` Elements.
- Fixed colors saved by flutter_quill (`#AARRGGBB`) showing as the wrong color.
- Repeated spaces, leading spaces and tabs stay visible.
- `encodeJson` now has a `String` return type.
- Add `HtmlOptions`: CSS classes, paragraph tag, code styles, link target, color order and custom embed builders.
- Add Support of `CustomBlockEmbed`, code block language, image `alt` and the `small` format.
- Add `decodeHtml` to convert HTML to Delta. This adds a dependency on the `html` package.

## 0.2.2
- Fixed order list sequence problem.

## 0.2.1
- Add Support of `Line` Elements.
- Fixed Bugs.

## 0.2.0
- Stable Version.

## 0.1.7
- Remove unwanted dependency.

## 0.1.6
- Add Support of `Text Direction` Elements.

## 0.1.5
- Add Support of `Header`, `List`, `Blockquote`, `Code Block`, `Text Alignment`, `Indent` Elements.

## 0.1.4-dev
- Add Support of `Color`, `BackgroundColor`, `Underline`, `Font Family`, `Font Size`, `Strikethrough`, `Video`, `Inline Code` Elements
- Remove Temporary Support of `Header`, `List`, `Blockquote`, `Code Block`, `Horizontal Rule` Elements. These all block elements which create new line thats way we currently remove these all but don't worry. We add these support with high performance as soon as possible

## 0.1.2
- Update dependencies.
- Fixed bugs

## 0.0.3
- Change <p> tag to <span>

## 0.0.2
- Improve Code

## 0.0.1
- Beta version 
