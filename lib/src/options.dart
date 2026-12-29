/// Builds the HTML for one embed.
///
/// [value] is the embed's data and [attributes] its Delta attributes. The
/// result is written as is, so escape any user content in it.
typedef EmbedBuilder = String Function(dynamic value, Map attributes);

/// Controls the HTML written by `DeltaToHTML.encodeJson`.
class HtmlOptions {
  const HtmlOptions({
    this.useCssClasses = false,
    this.paragraphTag,
    this.inlineCodeStyle =
        'color:#e1103a; background-color:#f1f1f1; padding: 0px 4px;',
    this.codeBlockStyle =
        'color:#3F51B5; background-color:#f1f1f1; padding: 0px 4px;',
    this.linkTarget,
    this.argbColors = true,
    this.embedBuilders = const {},
  });

  /// Use Quill's class names (`ql-align-center`, `ql-indent-1`, ...) instead
  /// of inline styles where Quill has one. Needs Quill's stylesheet or your
  /// own. Colors, line height and custom sizes stay inline.
  final bool useCssClasses;

  /// Tag wrapped around plain lines, such as `p` or `div`.
  ///
  /// When null, plain lines are written as `text<br>`.
  final String? paragraphTag;

  /// Inline CSS for inline code. Empty for none; unused with [useCssClasses].
  final String inlineCodeStyle;

  /// Inline CSS for code blocks. Empty for none; unused with [useCssClasses].
  final String codeBlockStyle;

  /// The `target` of links, such as `_blank`. Also adds `rel='noopener'`.
  final String? linkTarget;

  /// Read 8-digit colors as `#AARRGGBB`, which is what flutter_quill saves.
  ///
  /// Set to false if your Delta already uses the CSS order, `#RRGGBBAA`.
  final bool argbColors;

  /// Custom HTML for embeds, by embed type. These replace built-in embeds of
  /// the same type. flutter_quill's `CustomBlockEmbed`s use their own type.
  final Map<String, EmbedBuilder> embedBuilders;
}
