/// Converts Quill Deltas, as used by flutter_quill, to HTML and back.
library delta_to_html;

import 'src/decode.dart';
import 'src/encode.dart';
import 'src/options.dart';

export 'src/options.dart';

/// Converts between Quill Delta JSON and HTML.
class DeltaToHTML {
  /// Converts Delta JSON to HTML.
  ///
  /// With flutter_quill, pass `controller.document.toDelta().toJson()`.
  /// Use [options] to change the generated HTML.
  ///
  /// ```dart
  /// DeltaToHTML.encodeJson([
  ///   {'insert': 'Hello', 'attributes': {'bold': true}},
  ///   {'insert': '\n'},
  /// ]); // <b>Hello</b><br>
  /// ```
  static String encodeJson(List value,
      {HtmlOptions options = const HtmlOptions()}) {
    return encoder(value, options);
  }

  /// Converts HTML to Delta JSON.
  ///
  /// With flutter_quill, pass the result to `Document.fromJson`. Formats that
  /// Quill doesn't have are dropped and their text is kept; each table cell
  /// becomes a line. `<hr>` becomes a `divider` embed, which needs an embed
  /// builder in the editor.
  ///
  /// Transparent colors are written as `#AARRGGBB` for flutter_quill. Set
  /// [argbColors] to false to get the CSS order, `#RRGGBBAA`.
  static List<Map<String, dynamic>> decodeHtml(String html,
      {bool argbColors = true}) {
    return decoder(html, argbColors: argbColors);
  }
}
