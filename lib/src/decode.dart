import 'package:html/dom.dart';
import 'package:html/parser.dart' as parser;

import 'utils.dart';

/// Converts HTML to a Quill Delta. See `DeltaToHTML.decodeHtml`.
List<Map<String, dynamic>> decoder(String html, {bool argbColors = true}) {
  final _Decoder decoder = _Decoder(argbColors);
  decoder.children(parser.parse(html).body!, const {}, const _Block({}));
  return decoder.finish();
}

/// Block attributes inherited from the enclosing elements.
class _Block {
  const _Block(this.attributes, {this.listDepth = -1, this.itemStart});

  final Map<String, dynamic> attributes;

  /// Indent of the enclosing list, or -1 outside lists.
  final int listDepth;

  /// Number of lines written before the enclosing list item.
  final int? itemStart;
}

class _Decoder {
  _Decoder(this.argbColors);

  final bool argbColors;
  final List<Map<String, dynamic>> _ops = [];

  /// Content of the unfinished line.
  final List<Map<String, dynamic>> _line = [];
  int _lineCount = 0;

  /// The unfinished line ends with a rule, so other content starts a new line.
  bool _afterRule = false;

  static const Set<String> _ignored = {
    'script', 'style', 'head', 'title', 'meta', 'link', 'template', //
    'noscript', 'input', 'button', 'select', 'textarea', 'svg', 'object',
  };

  static const Set<String> _blocks = {
    'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'blockquote', 'ul', //
    'ol', 'li', 'table', 'tr', 'td', 'th', 'caption', 'section', 'article',
    'header', 'footer', 'main', 'aside', 'nav', 'figure', 'figcaption',
    'address', 'dl', 'dt', 'dd', 'form', 'fieldset', 'details', 'summary',
  };

  List<Map<String, dynamic>> finish() {
    if (_line.isNotEmpty) _newline(const {});
    //~ A Quill document always ends with a newline
    if (_ops.isEmpty) _newline(const {});
    return _ops;
  }

  void children(Node parent, Map<String, dynamic> inline, _Block block) {
    for (final node in parent.nodes) {
      if (node is Text) {
        final String? space =
            parent is Element ? _styles(parent)['white-space'] : null;
        _text(node.data, inline, block,
            keepSpaces: space != null && space.startsWith('pre'));
      } else if (node is Element) {
        _element(node, inline, block);
      }
    }
  }

  void _element(Element element, Map<String, dynamic> inline, _Block block) {
    final String tag = element.localName ?? '';
    if (_ignored.contains(tag) ||
        element.attributes.containsKey('data-unsupported-embed')) {
      return;
    }

    switch (tag) {
      case 'br':
        _newline(block.attributes);
        return;
      case 'hr':
        if (_line.isNotEmpty) _newline(block.attributes);
        _add({'divider': 'hr'}, const {}, block);
        _afterRule = true;
        return;
      case 'img':
        _image(element, block);
        return;
      case 'video':
      case 'iframe':
        final String? url = element.attributes['src'] ??
            element.querySelector('source')?.attributes['src'];
        if (url != null &&
            url.isNotEmpty &&
            isSafeUrl(url, dataType: 'video')) {
          _add({'video': url}, const {}, block);
        }
        return;
      case 'pre':
        _codeBlock(element, block);
        return;
    }
    //~ Quill 2's editor uses one div per code line
    if (element.classes.contains('ql-code-block')) {
      _codeBlock(element, block);
      return;
    }
    if (element.classes.contains('ql-formula')) {
      _add({'formula': element.attributes['data-value'] ?? element.text},
          const {}, block);
      return;
    }

    final Map<String, dynamic> format = _inlineFormat(element, tag, inline);
    if (!_blocks.contains(tag)) {
      children(element, format, block);
      return;
    }

    //! Block Elements
    if (_line.isNotEmpty) {
      _newline(block.attributes);
    } else if ((tag == 'ul' || tag == 'ol') && block.itemStart == _lineCount) {
      //~ An empty list item that contains a nested list
      _newline(block.attributes);
    }

    final int start = _lineCount;
    final _Block inner = _blockFormat(element, tag, block);
    children(element, format, inner);
    if (_line.isNotEmpty) {
      _newline(inner.attributes);
    } else if (_lineCount == start &&
        (tag == 'li' ||
            tag == 'blockquote' ||
            _headerLevel(tag) != null ||
            //~ Quill's getSemanticHTML writes empty lines as <p></p>
            (tag == 'p' && element.nodes.isEmpty))) {
      _newline(inner.attributes);
    }
  }

  //! Inline Formats
  Map<String, dynamic> _inlineFormat(
      Element element, String tag, Map<String, dynamic> parent) {
    final Map<String, dynamic> format = Map.of(parent);
    switch (tag) {
      case 'b':
      case 'strong':
        format['bold'] = true;
        break;
      case 'i':
      case 'em':
        format['italic'] = true;
        break;
      case 'u':
      case 'ins':
        format['underline'] = true;
        break;
      case 's':
      case 'strike':
      case 'del':
        format['strike'] = true;
        break;
      case 'sup':
        format['script'] = 'super';
        break;
      case 'sub':
        format['script'] = 'sub';
        break;
      case 'small':
        format['size'] = 'small';
        break;
      case 'big':
        format['size'] = 'large';
        break;
      case 'code':
        format['code'] = true;
        break;
      case 'a':
        final String? url = element.attributes['href'];
        if (url != null && url.isNotEmpty && isSafeUrl(url)) {
          format['link'] = url;
        }
        break;
    }

    for (final name in element.classes) {
      if (name.startsWith('ql-size-')) format['size'] = name.substring(8);
      if (name.startsWith('ql-font-')) format['font'] = name.substring(8);
    }

    //~ Its style is the look of code, not a format chosen by the user
    if (tag == 'code') return format;

    final Map<String, String> css = _styles(element);
    final String? color = _color(css['color']);
    if (color != null) format['color'] = color;
    final String? background =
        _color(css['background-color'] ?? css['background']);
    if (background != null) format['background'] = background;
    final String? size = _fontSize(css['font-size']);
    if (size != null) format['size'] = size;
    final String font = (css['font-family'] ?? '')
        .split(',')
        .first
        .replaceAll(RegExp('["\']'), '')
        .trim();
    if (font.isNotEmpty && font != 'inherit') format['font'] = font;

    final String? weight = css['font-weight'];
    if (weight != null) {
      final int? number = int.tryParse(weight);
      if (weight.startsWith('bold') || (number != null && number >= 600)) {
        format['bold'] = true;
      } else if (weight == 'normal' || number != null) {
        format.remove('bold');
      }
    }
    if (css['font-style'] == 'italic') format['italic'] = true;
    if (css['font-style'] == 'normal') format.remove('italic');
    final String decoration =
        '${css['text-decoration']} ${css['text-decoration-line']}';
    if (decoration.contains('underline')) format['underline'] = true;
    if (decoration.contains('line-through')) format['strike'] = true;
    return format;
  }

  //! Block Formats
  _Block _blockFormat(Element element, String tag, _Block parent) {
    final Map<String, dynamic> format = Map.of(parent.attributes);
    int depth = parent.listDepth;
    int? itemStart = parent.itemStart;
    final Map<String, String> css = _styles(element);

    int indent = 0;
    String? align = css['text-align'] ?? element.attributes['align'];
    for (final name in element.classes) {
      if (name.startsWith('ql-align-')) align = name.substring(9);
      if (name == 'ql-direction-rtl') format['direction'] = 'rtl';
      if (name.startsWith('ql-indent-')) {
        indent = int.tryParse(name.substring(10)) ?? 0;
      }
    }
    if (const ['left', 'center', 'right', 'justify'].contains(align)) {
      format['align'] = align;
    }
    //~ These defaults undo a format inherited from the parent
    if (align == 'start') format.remove('align');
    if (css['direction'] == 'ltr') format.remove('direction');
    if (css['line-height'] == 'normal') format.remove('line-height');
    if (css['direction'] == 'rtl' || element.attributes['dir'] == 'rtl') {
      format['direction'] = 'rtl';
    }
    final double? lineHeight = double.tryParse(css['line-height'] ?? '');
    if (lineHeight != null) format['line-height'] = lineHeight;

    if (tag == 'ul' || tag == 'ol') {
      if (indent == 0) indent = _indent(css['margin-left']);
      depth = depth < 0 ? indent : depth + 1 + indent;
      format['list'] = tag == 'ol' ? 'ordered' : 'bullet';
      //~ A line has one block type, so the innermost element wins
      format.remove('header');
      format.remove('blockquote');
      final String? checked = element.attributes['data-checked'];
      if (checked != null) {
        format['list'] = checked == 'true' ? 'checked' : 'unchecked';
      }
    } else if (tag == 'li') {
      itemStart = _lineCount;
      format.remove('blockquote');
      format['list'] = _itemType(element) ?? format['list'] ?? 'bullet';
      if (depth < 0) depth = 0;
      _setIndent(format, depth + indent);
    } else {
      if (indent == 0) {
        indent = _indent(css['padding-left'] ?? css['padding-right']);
      }
      if (indent > 0) _setIndent(format, indent);
    }

    final int? header = _headerLevel(tag);
    if (header != null) format['header'] = header;
    if (tag == 'blockquote') {
      format.remove('list');
      format['blockquote'] = true;
    }
    return _Block(format, listDepth: depth, itemStart: itemStart);
  }

  void _setIndent(Map<String, dynamic> format, int indent) {
    format.remove('indent');
    if (indent > 0) format['indent'] = indent;
  }

  int? _headerLevel(String tag) =>
      RegExp(r'^h[1-6]$').hasMatch(tag) ? int.parse(tag.substring(1)) : null;

  /// The list type set on the item itself: Quill 2's data-list or a checkbox.
  String? _itemType(Element item) {
    final String? type = item.attributes['data-list'];
    if (const ['ordered', 'bullet', 'checked', 'unchecked'].contains(type)) {
      return type;
    }
    for (final child in item.children) {
      final Iterable<Element> candidates =
          child.localName == 'label' || child.localName == 'p'
              ? child.children
              : [child];
      for (final input in candidates) {
        if (input.localName == 'input' &&
            input.attributes['type'] == 'checkbox') {
          return input.attributes.containsKey('checked')
              ? 'checked'
              : 'unchecked';
        }
      }
    }
    return null;
  }

  /// Reads the 3em steps written by the encoder.
  int _indent(String? css) {
    final RegExpMatch? match = RegExp(r'^(\d+)em$').firstMatch(css ?? '');
    return match == null ? 0 : (int.tryParse(match.group(1)!) ?? 0) ~/ 3;
  }

  //! Code Blocks
  void _codeBlock(Element pre, _Block block) {
    if (_line.isNotEmpty) _newline(block.attributes);
    final StringBuffer buffer = StringBuffer();
    void read(Node parent) {
      for (final node in parent.nodes) {
        if (node is Text) buffer.write(node.data);
        if (node is Element) {
          node.localName == 'br' ? buffer.write('\n') : read(node);
        }
      }
    }

    read(pre);

    String? language = pre.attributes['data-language'];
    if (language == 'plain') language = null;
    for (final element in [pre, ...pre.querySelectorAll('code')]) {
      for (final name in element.classes) {
        if (name.startsWith('language-')) language = name.substring(9);
      }
    }

    String code = buffer.toString().replaceAll('\r\n', '\n');
    //~ Browsers don't show a final line break
    if (code.endsWith('\n')) code = code.substring(0, code.length - 1);
    final Map<String, dynamic> format =
        Map.of(_blockFormat(pre, 'pre', block).attributes)
          ..remove('list')
          ..remove('blockquote')
          ..remove('header');
    format['code-block'] =
        language == null || language.isEmpty ? true : language;
    for (final line in code.split('\n')) {
      if (line.isNotEmpty) _line.add({'insert': line, 'pre': true});
      _newline(format);
    }
  }

  //! Images
  void _image(Element image, _Block block) {
    final String url = image.attributes['src'] ?? '';
    if (url.isEmpty || !isSafeUrl(url, dataType: 'image')) return;

    final Map<String, String> css = _styles(image);
    final List<String> style = [];
    for (final key in ['width', 'height']) {
      final String? value = _length(css[key] ?? image.attributes[key]);
      if (value != null) style.add('$key: $value');
    }
    final String? margin = _length(css['margin']);
    if (margin != null) style.add('margin: $margin');
    if (css['margin-left'] == 'auto') {
      style.add(
          'alignment: ${css['margin-right'] == 'auto' ? 'center' : 'centerRight'}');
    }

    final String? alt = image.attributes['alt'];
    _add({
      'image': url
    }, {
      if (style.isNotEmpty) 'style': style.join('; '),
      if (alt != null && alt.isNotEmpty) 'alt': alt,
    }, block);
  }

  /// A pixel length without its unit, or null for anything else.
  String? _length(String? css) =>
      RegExp(r'^(\d+(?:\.\d+)?)(?:px)?$').firstMatch(css ?? '')?.group(1);

  //! Writing
  void _text(String data, Map<String, dynamic> inline, _Block block,
      {bool keepSpaces = false}) {
    if (keepSpaces && !(_line.isEmpty && data.trim().isEmpty && data != '\t')) {
      _add(data.replaceAll(RegExp(r'\r?\n'), ' '), inline, block);
      _line.last['pre'] = true;
      return;
    }
    String text = data.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' ');
    //~ Whitespace collapses at the start of a line and after other whitespace
    final last = _line.isEmpty ? ' ' : _line.last['insert'];
    if (_afterRule ||
        (last is String &&
            last.endsWith(' ') &&
            (_line.isEmpty || _line.last['pre'] != true))) {
      text = text.replaceFirst(RegExp('^ '), '');
    }
    if (text.isNotEmpty) _add(text, inline, block);
  }

  void _add(Object insert, Map<String, dynamic> attributes, _Block block) {
    if (_afterRule) _newline(block.attributes);
    _line.add({'insert': insert, 'attributes': attributes});
  }

  void _newline(Map<String, dynamic> block) {
    _afterRule = false;
    while (_line.isNotEmpty && _line.last['pre'] != true) {
      final last = _line.last['insert'];
      if (last is! String || !last.endsWith(' ')) break;
      _line.last['insert'] = last.substring(0, last.length - 1);
      if (last.length > 1) break;
      _line.removeLast();
    }
    for (final part in _line) {
      final insert = part['insert'];
      //~ Like Quill: &nbsp; is mostly used to keep normal spaces visible
      final bool isText = insert is String && part['pre'] != true;
      _push(isText ? insert.replaceAll('\u00A0', ' ') : insert,
          part['attributes'] ?? const <String, dynamic>{});
    }
    _line.clear();
    _push('\n', block);
    _lineCount++;
  }

  /// Adds an operation, merging text that has the same attributes.
  void _push(Object insert, Map<String, dynamic> attributes) {
    if (_ops.isNotEmpty && insert is String) {
      final Map<String, dynamic> last = _ops.last;
      final Map previous = last['attributes'] ?? const {};
      if (last['insert'] is String &&
          previous.length == attributes.length &&
          attributes.keys.every((key) => previous[key] == attributes[key])) {
        last['insert'] = '${last['insert']}$insert';
        return;
      }
    }
    _ops.add({
      'insert': insert,
      if (attributes.isNotEmpty) 'attributes': Map.of(attributes),
    });
  }

  //! CSS
  Map<String, String> _styles(Element element) {
    final Map<String, String> styles = {};
    for (final part in (element.attributes['style'] ?? '').split(';')) {
      final int colon = part.indexOf(':');
      if (colon < 0) continue;
      styles[part.substring(0, colon).trim().toLowerCase()] = part
          .substring(colon + 1)
          .replaceAll(RegExp(r'\s*!important\s*$'), '')
          .trim();
    }
    return styles;
  }

  String? _fontSize(String? css) {
    if (css == null) return null;
    if (css == '150%') return 'huge';
    final RegExpMatch? match =
        RegExp(r'^(\d+(?:\.\d+)?)(px|pt)$').firstMatch(css);
    if (match == null) return null;
    double size = double.parse(match.group(1)!);
    if (match.group(2) == 'pt') size = size * 4 / 3;
    if (size > 1000) return null;
    return size.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  /// Converts a CSS color to hex. Others are dropped, because flutter_quill
  /// throws on colors that it can't read.
  String? _color(String? css) {
    if (css == null) return null;
    final String value = css.toLowerCase();
    final String? named = _colors[value];
    if (named != null) return named;

    String rgb;
    String alpha = 'FF';
    if (RegExp(r'^#(?:[0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$')
        .hasMatch(value)) {
      String hex = value.substring(1).toUpperCase();
      if (hex.length < 6) hex = hex.split('').map((c) => '$c$c').join();
      rgb = hex.substring(0, 6);
      if (hex.length == 8) alpha = hex.substring(6);
    } else {
      final RegExpMatch? match = RegExp(
              r'^rgba?\(\s*(\d+)[\s,]+(\d+)[\s,]+(\d+)(?:[\s,/]+(\d*\.?\d+)(%?))?\s*\)$')
          .firstMatch(value);
      if (match == null) return null;
      rgb = [1, 2, 3].map((i) => _hex(num.parse(match.group(i)!))).join();
      if (match.group(4) != null) {
        final double opacity =
            double.parse(match.group(4)!) / (match.group(5) == '%' ? 100 : 1);
        alpha = _hex(opacity * 255);
      }
    }
    if (alpha == 'FF') return '#$rgb';
    return argbColors ? '#$alpha$rgb' : '#$rgb$alpha';
  }

  String _hex(num value) => value
      .round()
      .clamp(0, 255)
      .toInt()
      .toRadixString(16)
      .padLeft(2, '0')
      .toUpperCase();

  static const Map<String, String> _colors = {
    'black': '#000000',
    'silver': '#C0C0C0',
    'gray': '#808080',
    'grey': '#808080',
    'white': '#FFFFFF',
    'maroon': '#800000',
    'red': '#FF0000',
    'purple': '#800080',
    'fuchsia': '#FF00FF',
    'magenta': '#FF00FF',
    'green': '#008000',
    'lime': '#00FF00',
    'olive': '#808000',
    'yellow': '#FFFF00',
    'navy': '#000080',
    'blue': '#0000FF',
    'teal': '#008080',
    'aqua': '#00FFFF',
    'cyan': '#00FFFF',
    'orange': '#FFA500',
    'pink': '#FFC0CB',
    'brown': '#A52A2A',
  };
}
