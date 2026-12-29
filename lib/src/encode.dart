import 'dart:convert';

import 'options.dart';
import 'utils.dart';

/// Converts a Quill Delta (a list of insert operations) to HTML.
///
/// In a Delta, block formats (header, list, ...) are attached to the newline
/// that *ends* a line. So the Delta is first split into lines, and then each
/// line is rendered with its own block attributes. [delta] is never modified.
String encoder(List delta, [HtmlOptions options = const HtmlOptions()]) {
  final StringBuffer html = StringBuffer();
  final List<_Line> lines = _splitLines(delta, options);

  int i = 0;
  while (i < lines.length) {
    final _Line line = lines[i];

    if (_has(line.attributes, 'code-block') ||
        _has(line.attributes, 'blockquote')) {
      //~ Consecutive lines of the same block share one element
      final bool isCode = _has(line.attributes, 'code-block');
      final String key = isCode ? 'code-block' : 'blockquote';
      final String attrs = _blockAttrs(line.attributes, options);
      final String? language = isCode ? _language(line.attributes) : null;
      final StringBuffer body = StringBuffer();
      bool sameBlock(int j) =>
          j < lines.length &&
          _has(lines[j].attributes, key) &&
          (isCode || !_has(lines[j].attributes, 'code-block')) &&
          (!isCode || _language(lines[j].attributes) == language) &&
          _blockAttrs(lines[j].attributes, options) == attrs;
      do {
        final _Line current = lines[i++];
        body.write(isCode ? current.html : _withHeader(current));
        //~ Browsers hide a final empty line unless it has its own line break,
        //~ and a header already ends its line
        final bool needsBreak = isCode || _header(current.attributes) == null;
        if (needsBreak && (sameBlock(i) || current.html.isEmpty)) {
          body.write(isCode ? '\n' : '<br>');
        }
      } while (sameBlock(i));
      if (isCode) {
        final String codeAttrs = _attrs(
            language == null ? const [] : ['language-$language'],
            options.useCssClasses ? '' : options.codeBlockStyle);
        //~ Quill for the web reads data-language
        final String data =
            language == null ? '' : " data-language='$language'";
        html.write('<pre$data$attrs><code$codeAttrs>$body</code></pre>');
      } else {
        html.write('<blockquote$attrs>$body</blockquote>');
      }
    } else if (_listTag(line.attributes) != null) {
      final int start = i;
      while (i < lines.length &&
          _listTag(lines[i].attributes) != null &&
          !_has(lines[i].attributes, 'code-block') &&
          !_has(lines[i].attributes, 'blockquote')) {
        i++;
      }
      _writeList(html, lines.sublist(start, i), options);
    } else {
      final String attrs = _blockAttrs(line.attributes, options);
      final String content = line.html.isEmpty ? '<br>' : line.html;
      final int? header = _header(line.attributes);
      if (header != null) {
        html.write('<h$header$attrs>$content</h$header>');
      } else if (attrs.isNotEmpty || options.paragraphTag != null) {
        //~ A paragraph can't contain block elements such as <hr>
        final bool hasBlock = _blockElement.hasMatch(content);
        if (hasBlock && attrs.isEmpty) {
          html.write(content);
        } else {
          final String tag = hasBlock ? 'div' : options.paragraphTag ?? 'p';
          html.write('<$tag$attrs>$content</$tag>');
        }
      } else {
        html.write(line.html);
        if (line.terminated) html.write('<br>');
      }
      i++;
    }
  }

  return html.toString();
}

final RegExp _blockElement = RegExp(
    r'<(?:hr|div|p|h[1-6]|ul|ol|table|pre|blockquote|figure|section|article|details|form)\b',
    caseSensitive: false);

/// One line of the document: rendered inline content plus block attributes.
class _Line {
  _Line(this.html, this.attributes, {this.terminated = true});

  final String html;
  final Map attributes;

  /// False only for trailing content that has no closing newline.
  final bool terminated;
}

//! Line Splitting
List<_Line> _splitLines(List delta, HtmlOptions options) {
  final List<_Line> lines = [];
  List<_Part> current = [];

  for (final element in delta) {
    final insert = element['insert'];
    if (insert == null) continue;
    final rawAttributes = element['attributes'];
    final Map attributes = rawAttributes is Map ? rawAttributes : const {};

    if (insert is Map) {
      current.add(_Part(insert, attributes));
      continue;
    }

    final List<String> parts = insert.toString().split('\n');
    for (int i = 0; i < parts.length; i++) {
      if (parts[i].isNotEmpty) current.add(_Part(parts[i], attributes));
      if (i < parts.length - 1) {
        final bool isCode = _has(attributes, 'code-block');
        lines.add(_Line(_lineHtml(current, options, isCode), attributes));
        current = [];
      }
    }
  }

  if (current.isNotEmpty) {
    lines.add(
        _Line(_lineHtml(current, options, false), const {}, terminated: false));
  }
  return lines;
}

/// A piece of text (String) or an embed (Map) with its attributes.
class _Part {
  _Part(this.insert, this.attributes);

  final Object insert;
  final Map attributes;
}

String _lineHtml(List<_Part> parts, HtmlOptions options, bool isCode) {
  final StringBuffer html = StringBuffer();
  //~ Browsers hide spaces at the start of a line and after another space
  bool hidesSpace = !isCode;
  for (final part in parts) {
    final Object insert = part.insert;
    if (insert is Map) {
      html.write(_embed(insert, part.attributes, options));
      hidesSpace = false;
      continue;
    }
    String text = insert as String;
    if (!isCode) {
      if (hidesSpace && text.startsWith(' ')) {
        text = '\u00A0${text.substring(1)}';
      }
      text = text.replaceAll('  ', ' \u00A0');
      hidesSpace = text.endsWith(' ');
    }
    html.write(_inline(text, part.attributes, options, isCode: isCode));
  }
  return html.toString();
}

//! Inline Text Implementation
String _inline(String text, Map attributes, HtmlOptions options,
    {bool isCode = false}) {
  String html = _escapeText(text);
  if (!isCode) {
    html = html.replaceAll('\t', "<span style='white-space:pre'>\t</span>");
  }

  attributes.forEach((key, value) {
    if (value == null || value == false) return;
    switch (key.toString()) {
      case 'color':
        html = _span('color', _color(value, options), html);
        break;
      case 'background':
        html = _span('background-color', _color(value, options), html);
        break;
      case 'font':
        html = options.useCssClasses && _isClassName(value)
            ? "<span class='ql-font-$value'>$html</span>"
            : _span('font-family', value, html);
        break;
      case 'bold':
        html = '<b>$html</b>';
        break;
      case 'italic':
        html = '<i>$html</i>';
        break;
      case 'underline':
        html = '<u>$html</u>';
        break;
      case 'strike':
        html = '<s>$html</s>';
        break;
      case 'script':
        if (value == 'super') html = '<sup>$html</sup>';
        if (value == 'sub') html = '<sub>$html</sub>';
        break;
      case 'small':
        html = '<small>$html</small>';
        break;
      case 'size':
        if (options.useCssClasses &&
            const ['small', 'large', 'huge'].contains(value)) {
          html = "<span class='ql-size-$value'>$html</span>";
        } else if (value == 'small') {
          html = '<small>$html</small>';
        } else if (value == 'large') {
          html = '<big>$html</big>';
        } else if (value == 'huge') {
          html = _span('font-size', '150%', html);
        } else {
          html = _span('font-size', _pixels(value), html);
        }
        break;
      case 'link':
        final String url = value.toString();
        if (isSafeUrl(url)) {
          final String target = options.linkTarget == null
              ? ''
              : " target='${_escapeAttr(options.linkTarget!)}' rel='noopener'";
          html = "<a href='${_escapeAttr(url)}'$target>$html</a>";
        }
        break;
      case 'code':
        final String attrs = _attrs(
            const [], options.useCssClasses ? '' : options.inlineCodeStyle);
        html = '<code$attrs>$html</code>';
        break;
    }
  });
  return html;
}

String _span(String property, Object value, String html) {
  final String? css = _cssValue(value);
  return css == null ? html : "<span style='$property:$css'>$html</span>";
}

//! Embedded Implementation
String _embed(Map embed, Map attributes, HtmlOptions options) {
  for (final type in embed.keys) {
    final EmbedBuilder? builder = options.embedBuilders[type];
    if (builder != null) return builder(embed[type], attributes);
  }
  //~ flutter_quill stores a CustomBlockEmbed as {"custom": "{\"type\":data}"}
  final custom = embed['custom'];
  if (custom is String) {
    try {
      final inner = jsonDecode(custom);
      if (inner is Map && !inner.containsKey('custom')) {
        return _embed(inner, attributes, options);
      }
    } on FormatException {
      //~ Not JSON: reported as an unsupported embed below
    }
  }
  if (embed.containsKey('image')) {
    return _image(embed['image'].toString(), attributes);
  }
  if (embed.containsKey('video')) return _video(embed['video'].toString());
  if (embed.containsKey('line') || embed.containsKey('divider')) return '<hr>';
  if (embed.containsKey('formula')) {
    final String formula = embed['formula'].toString();
    return "<span class='ql-formula' data-value='${_escapeAttr(formula)}'>${_escapeText(formula)}</span>";
  }
  //~ Leave a visible trace in the markup instead of dropping it silently
  final String type = embed.isEmpty ? '' : embed.keys.first.toString();
  return "<span data-unsupported-embed='${_escapeAttr(type)}'></span>";
}

String _image(String url, Map attributes) {
  if (!isSafeUrl(url, dataType: 'image')) return '';

  //~ flutter_quill stores e.g. "mobileWidth: 100; mobileAlignment: topLeft"
  final Map<String, String> options = {};
  for (final key in ['width', 'height']) {
    if (attributes[key] != null) options[key] = attributes[key].toString();
  }
  for (final part in (attributes['style'] ?? '').toString().split(';')) {
    final int colon = part.indexOf(':');
    if (colon < 0) continue;
    final String key = part
        .substring(0, colon)
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp('^mobile'), '');
    final String value = part.substring(colon + 1).trim();
    if (value.isNotEmpty) options[key] = value;
  }

  final StringBuffer tag = StringBuffer("<img src='${_escapeAttr(url)}'");
  for (final key in ['width', 'height']) {
    if (options.containsKey(key)) {
      tag.write(" $key='${_escapeAttr(options[key]!)}'");
    }
  }

  final List<String> css = [];
  if (options.containsKey('margin')) {
    final String? margin = _cssValue(_pixels(options['margin']!));
    if (margin != null) css.add('margin:$margin');
  }
  final String alignment = (options['alignment'] ?? '').toLowerCase();
  if (alignment.endsWith('center')) {
    css.addAll(['display:block', 'margin-left:auto', 'margin-right:auto']);
  } else if (alignment.endsWith('right')) {
    css.addAll(['display:block', 'margin-left:auto']);
  }
  if (css.isNotEmpty) tag.write(" style='${css.join(';')}'");
  final alt = attributes['alt'];
  if (alt != null) tag.write(" alt='${_escapeAttr(alt.toString())}'");
  tag.write('>');
  return tag.toString();
}

String _video(String url) {
  if (!isSafeUrl(url, dataType: 'video')) return '';

  final RegExpMatch? youtube = RegExp(
    r'^(?:https?:)?(?://)?(?:(?:www|m)\.)?(?:youtu\.be/|youtube(?:-nocookie)?\.com/(?:watch\?(?:[^#]*&)?v=|embed/|shorts/|live/))([\w-]+)',
    caseSensitive: false,
  ).firstMatch(url);
  final RegExpMatch? vimeo = RegExp(
    r'^(?:https?:)?(?://)?(?:www\.|player\.)?vimeo\.com/(?:video/)?(\d+)',
    caseSensitive: false,
  ).firstMatch(url);

  String? player;
  if (youtube != null) {
    player = 'https://www.youtube.com/embed/${youtube.group(1)}';
  } else if (vimeo != null) {
    player = 'https://player.vimeo.com/video/${vimeo.group(1)}';
  }
  return player != null
      ? "<iframe src='$player' frameborder='0' allowfullscreen></iframe>"
      : "<video src='${_escapeAttr(url)}' controls></video>";
}

//! Block Helpers
bool _has(Map attributes, String key) =>
    attributes[key] != null && attributes[key] != false;

int? _int(Object? value) => value is num
    ? (value.isFinite ? value.toInt() : null)
    : int.tryParse('$value');

int? _header(Map attributes) {
  final int? level = _int(attributes['header']);
  return level != null && level >= 1 && level <= 6 ? level : null;
}

/// Content of a list item or quote line, which may also be a header.
String _withHeader(_Line line) {
  final int? header = _header(line.attributes);
  if (header == null) return line.html;
  return '<h$header>${line.html.isEmpty ? '<br>' : line.html}</h$header>';
}

int _indent(Map attributes) {
  final int indent = _int(attributes['indent']) ?? 0;
  return indent < 0 ? 0 : indent;
}

const Map<String, String> _cssDefaults = {
  'align': 'start',
  'direction': 'ltr',
  'line-height': 'normal',
};

/// The class and style attributes (with a leading space) of a block, or ''.
///
/// Formats that are only in [inherited] are reset to their default.
String _blockAttrs(Map attributes, HtmlOptions options,
    {bool withIndent = true, Map inherited = const {}}) {
  final List<String> classes = [];
  final List<String> css = [];
  void add(String property, String key, {bool hasClass = true}) {
    if (!_has(attributes, key)) {
      if (_has(inherited, key)) css.add('$property:${_cssDefaults[key]}');
      return;
    }
    final value = attributes[key];
    if (options.useCssClasses && hasClass && _isClassName(value)) {
      classes.add('ql-$key-$value');
      return;
    }
    final String? safe = _cssValue(value);
    if (safe != null) css.add('$property:$safe');
  }

  add('text-align', 'align');
  add('direction', 'direction');
  add('line-height', 'line-height', hasClass: false);
  final int indent = _indent(attributes);
  if (withIndent && indent > 0) {
    if (options.useCssClasses) {
      classes.add('ql-indent-$indent');
    } else {
      final String side = attributes['direction'] == 'rtl' ? 'right' : 'left';
      css.add('padding-$side:${indent * 3}em');
    }
  }
  final String classAttr =
      classes.isEmpty ? '' : " class='${classes.join(' ')}'";
  return css.isEmpty ? classAttr : "$classAttr style='${css.join(';')}'";
}

/// Class and style attributes from trusted options.
String _attrs(List<String> classes, String style) => [
      if (classes.isNotEmpty) " class='${classes.join(' ')}'",
      if (style.isNotEmpty) " style='${_escapeAttr(style)}'",
    ].join();

bool _isClassName(Object value) =>
    RegExp(r'^[\w-]+$').hasMatch(value.toString());

/// The language of a code block. flutter_quill only stores `true`.
String? _language(Map attributes) {
  final value = attributes['code-block'];
  if (value is! String || value == 'true' || value == 'plain') return null;
  return RegExp(r'^[\w+#.-]+$').hasMatch(value) ? value : null;
}

//! List Implementation
String? _listTag(Map attributes) {
  switch (attributes['list']) {
    case 'ordered':
      return 'ol';
    case 'bullet':
    case 'checked':
    case 'unchecked':
      return 'ul';
  }
  return null;
}

bool _isCheck(Map attributes) =>
    attributes['list'] == 'checked' || attributes['list'] == 'unchecked';

class _OpenList {
  _OpenList(this.tag, this.isCheck, this.indent);

  final String tag;
  final bool isCheck;
  final int indent;

  /// Attributes of the open item, which nested items would inherit in CSS.
  Map itemAttributes = const {};
}

/// Writes consecutive list lines, nesting deeper indents inside the open item.
void _writeList(StringBuffer html, List<_Line> items, HtmlOptions options) {
  final List<_OpenList> open = [];
  void close() => html.write('</li></${open.removeLast().tag}>');

  for (final item in items) {
    final int indent = _indent(item.attributes);
    final String tag = _listTag(item.attributes)!;
    final bool isCheck = _isCheck(item.attributes);

    while (open.isNotEmpty && open.last.indent > indent) {
      close();
    }
    if (open.isNotEmpty &&
        open.last.indent == indent &&
        (open.last.tag != tag || open.last.isCheck != isCheck)) {
      close();
    }

    if (open.isNotEmpty && open.last.indent == indent) {
      html.write('</li>');
    } else {
      //~ Levels without an item of their own
      final int base = open.isEmpty ? indent : indent - open.last.indent - 1;
      final String attrs = options.useCssClasses
          ? _attrs([
              if (isCheck) 'ql-checklist',
              if (base > 0) 'ql-indent-$base',
            ], '')
          : _attrs(
              const [],
              [
                if (isCheck) 'list-style-type:none',
                if (base > 0) 'margin-left:${base * 3}em',
              ].join(';'));
      html.write('<$tag$attrs>');
      open.add(_OpenList(tag, isCheck, indent));
    }

    //~ Quill for the web recognizes checklists by data-list
    final String type =
        isCheck ? " data-list='${item.attributes['list']}'" : '';
    final Map inherited =
        open.length > 1 ? open[open.length - 2].itemAttributes : const {};
    final String attrs = _blockAttrs(item.attributes, options,
        withIndent: false, inherited: inherited);
    open.last.itemAttributes = item.attributes;
    html.write('<li$type$attrs>');
    final String content = _withHeader(item);
    if (isCheck) {
      final String checked =
          item.attributes['list'] == 'checked' ? ' checked' : '';
      html.write("<input type='checkbox'$checked><label>$content</label>");
    } else {
      html.write(content);
    }
  }
  while (open.isNotEmpty) {
    close();
  }
}

//! Escaping
const HtmlEscape _textEscape = HtmlEscape(HtmlEscapeMode.element);
const HtmlEscape _attrEscape = HtmlEscape(
  HtmlEscapeMode(escapeLtGt: true, escapeQuot: true, escapeApos: true),
);

String _escapeText(String value) =>
    _textEscape.convert(value).replaceAll('\u00A0', '&nbsp;');

String _escapeAttr(String value) => _attrEscape.convert(value);

/// Adds `px` to plain numbers, leaves other values (`2em`, `18px`) unchanged.
String _pixels(Object value) {
  final String text = value.toString().trim();
  return num.tryParse(text) == null ? text : '${text}px';
}

/// Converts `#AARRGGBB`, as saved by flutter_quill, to a CSS color.
Object _color(Object value, HtmlOptions options) {
  final RegExpMatch? argb =
      RegExp(r'^#([0-9a-f]{2})([0-9a-f]{6})$', caseSensitive: false)
          .firstMatch(value.toString().trim());
  if (argb == null || !options.argbColors) return value;
  final String alpha = argb.group(1)!;
  return '#${argb.group(2)}${alpha.toLowerCase() == 'ff' ? '' : alpha}';
}

/// Returns [value] escaped for a style attribute, or null if it could add
/// other declarations or load external resources.
String? _cssValue(Object value) {
  final String css = value.toString().trim();
  if (css.isEmpty ||
      RegExp(
        r'[;{}<>\\]|/\*|url\s*\(|expression\s*\(',
        caseSensitive: false,
      ).hasMatch(css)) {
    return null;
  }
  return _escapeAttr(css);
}
