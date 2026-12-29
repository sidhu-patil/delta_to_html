import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:delta_to_html/delta_to_html.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> op(Object insert, [Map<String, dynamic>? attributes]) => {
      'insert': insert,
      if (attributes != null) 'attributes': attributes,
    };

/// A line of [text] ended by a newline carrying block [attributes].
List line(String text, Map<String, dynamic> attributes) => [
      op(text),
      op('\n', attributes),
    ];

String encode(List delta) => DeltaToHTML.encodeJson(delta);

void main() {
  group('text', () {
    test('plain lines', () {
      expect(encode([op('a\nb\n')]), 'a<br>b<br>');
      expect(encode([op('no newline')]), 'no newline');
      expect(encode([]), '');
    });

    test('inline formats', () {
      expect(
        encode([
          op('x', {'bold': true, 'italic': true}),
        ]),
        '<i><b>x</b></i>',
      );
      expect(
        encode([
          op('x', {'script': 'super'}),
        ]),
        '<sup>x</sup>',
      );
      expect(
        encode([
          op('x', {'script': 'sub'}),
        ]),
        '<sub>x</sub>',
      );
      expect(
        encode([
          op('x', {'bold': false, 'color': null}),
        ]),
        'x',
      );
    });

    test('size accepts numbers and units', () {
      for (final size in [18, '18', '18px']) {
        expect(
          encode([
            op('x', {'size': size}),
          ]),
          "<span style='font-size:18px'>x</span>",
        );
      }
    });

    test('empty and null attributes', () {
      expect(encode([op('x', {})]), 'x');
      expect(
        encode([
          {'insert': 'x', 'attributes': null},
        ]),
        'x',
      );
    });

    test('text containing the old internal marker is kept', () {
      expect(encode([op('a\\Þb')]), 'a\\Þb');
    });

    test('does not modify the input', () {
      final delta = List.unmodifiable([op('x\n')]);
      expect(encode(delta), 'x<br>');
      expect(encode(delta), 'x<br>');
    });
  });

  group('escaping', () {
    test('text', () {
      expect(
        encode([op('<script>a && b</script>')]),
        '&lt;script&gt;a &amp;&amp; b&lt;/script&gt;',
      );
    });

    test('link attribute', () {
      expect(
        encode([
          op('x', {'link': "https://e.com/' onclick='alert(1)"}),
        ]),
        "<a href='https://e.com/&#39; onclick=&#39;alert(1)'>x</a>",
      );
    });

    test('script urls are dropped', () {
      for (final url in [
        'javascript:alert(1)',
        ' JavaScript:alert(1)',
        'java\tscript:alert(1)',
        'data:text/html,x',
      ]) {
        expect(
          encode([
            op('x', {'link': url}),
          ]),
          'x',
        );
        expect(
          encode([
            op({'image': url}),
          ]),
          '',
        );
        expect(
          encode([
            op({'video': url}),
          ]),
          '',
        );
      }
    });

    test('style values cannot add declarations', () {
      expect(
        encode([
          op('x', {'color': 'red;position:fixed'}),
        ]),
        'x',
      );
      expect(
        encode([
          op('x', {'background': 'url(//e.com)'}),
        ]),
        'x',
      );
    });
  });

  group('blocks', () {
    test('text between blocks stays outside them', () {
      expect(
        encode([
          ...line('Title', {'header': 1}),
          op('one\ntwo\nQuote'),
          op('\n', {'blockquote': true}),
        ]),
        '<h1>Title</h1>one<br>two<br><blockquote>Quote</blockquote>',
      );
    });

    test('attributes combine', () {
      expect(
        encode(line('T', {'header': 1, 'align': 'center'})),
        "<h1 style='text-align:center'>T</h1>",
      );
      expect(
        encode(line('T', {'align': 'right', 'direction': 'rtl'})),
        "<p style='text-align:right;direction:rtl'>T</p>",
      );
      expect(
        encode(line('T', {'line-height': 1.5, 'header': 1})),
        "<h1 style='line-height:1.5'>T</h1>",
      );
      expect(
        encode(line('T', {'indent': 1})),
        "<p style='padding-left:3em'>T</p>",
      );
    });

    test('consecutive code lines share one block and keep empty lines', () {
      final html = encode([
        op('a'),
        op('\n\n', {'code-block': true}),
        ...line('b', {'code-block': true}),
      ]);
      expect('<pre>'.allMatches(html).length, 1);
      expect(html, contains('>a\n\nb</code></pre>'));
    });

    test('empty block lines are kept', () {
      expect(
        encode([
          op('A'),
          op('\n\n', {'header': 1}),
        ]),
        '<h1>A</h1><h1><br></h1>',
      );
      expect(
        encode([
          op('A'),
          op('\n\n', {'blockquote': true}),
        ]),
        '<blockquote>A<br><br></blockquote>',
      );
    });
  });

  group('lists', () {
    test('bullets share one list', () {
      expect(
        encode([
          ...line('a', {'list': 'bullet'}),
          ...line('b', {'list': 'bullet'}),
        ]),
        '<ul><li>a</li><li>b</li></ul>',
      );
    });

    test('formatted text does not split an ordered list', () {
      expect(
        encode([
          ...line('a', {'list': 'ordered'}),
          op('b '),
          op('bold', {'bold': true}),
          op('\n', {'list': 'ordered'}),
          ...line('c', {'list': 'ordered'}),
        ]),
        '<ol><li>a</li><li>b <b>bold</b></li><li>c</li></ol>',
      );
    });

    test('a paragraph separates two lists', () {
      expect(
        encode([
          ...line('a', {'list': 'ordered'}),
          op('mid\nb'),
          op('\n', {'list': 'ordered'}),
        ]),
        '<ol><li>a</li></ol>mid<br><ol><li>b</li></ol>',
      );
    });

    test('nesting', () {
      expect(
        encode([
          ...line('a', {'list': 'ordered'}),
          ...line('b', {'list': 'bullet', 'indent': 1}),
          ...line('c', {'list': 'ordered'}),
        ]),
        '<ol><li>a<ul><li>b</li></ul></li><li>c</li></ol>',
      );
    });

    test('irregular nesting stays balanced', () {
      expect(
        encode([
          for (final indent in [0, 3, 1, 2, 0])
            ...line('$indent', {'list': 'bullet', 'indent': indent}),
        ]),
        '<ul><li>0'
        "<ul style='margin-left:6em'><li>3</li></ul>"
        '<ul><li>1<ul><li>2</li></ul></li></ul></li><li>0</li></ul>',
      );
      expect(
        encode([
          ...line('a', {'list': 'bullet', 'indent': 2}),
          ...line('b', {'list': 'bullet'}),
        ]),
        "<ul style='margin-left:6em'><li>a</li></ul><ul><li>b</li></ul>",
      );
    });

    test('checklist', () {
      expect(
        encode([
          ...line('a', {'list': 'checked'}),
          ...line('b', {'list': 'unchecked'}),
        ]),
        "<ul style='list-style-type:none'>"
        "<li data-list='checked'><input type='checkbox' checked><label>a</label></li>"
        "<li data-list='unchecked'><input type='checkbox'><label>b</label></li></ul>",
      );
    });
  });

  group('embeds', () {
    test('image', () {
      expect(
        encode([
          op({'image': 'a.png'}),
        ]),
        "<img src='a.png'>",
      );
      expect(
        encode([
          op({'image': 'a.png'}, {'width': '100'}),
        ]),
        "<img src='a.png' width='100'>",
      );
      expect(
        encode([
          op({'image': 'data:image/png;base64,AA=='}),
        ]),
        "<img src='data:image/png;base64,AA=='>",
      );
      expect(
        encode([
          op(
            {'image': 'a.png'},
            {
              'style':
                  'mobileWidth: 100; mobileHeight: 50; mobileMargin: 5; mobileAlignment: topCenter',
            },
          ),
        ]),
        "<img src='a.png' width='100' height='50' "
        "style='margin:5px;display:block;margin-left:auto;margin-right:auto'>",
      );
    });

    test('untyped map', () {
      expect(
        encode([
          {
            'insert': <dynamic, dynamic>{'image': 'b.png'},
          },
        ]),
        "<img src='b.png'>",
      );
    });

    test('video', () {
      expect(
        encode([
          op({'video': 'a.mp4'}),
        ]),
        "<video src='a.mp4' controls></video>",
      );
      for (final url in [
        'https://www.youtube.com/watch?v=abc-123',
        'https://www.youtube.com/watch?t=1&v=abc-123',
        'https://youtu.be/abc-123?t=5',
        'https://www.youtube.com/embed/abc-123',
      ]) {
        expect(
          encode([
            op({'video': url}),
          ]),
          "<iframe src='https://www.youtube.com/embed/abc-123' frameborder='0' allowfullscreen></iframe>",
        );
      }
      expect(
        encode([
          op({'video': 'https://vimeo.com/42'}),
        ]),
        contains('https://player.vimeo.com/video/42'),
      );
    });

    test('line, divider, formula and unknown', () {
      expect(
        encode([
          op({'line': true}),
        ]),
        '<hr>',
      );
      expect(
        encode([
          op({'divider': 'hr'}),
        ]),
        '<hr>',
      );
      expect(
        encode([
          op({'formula': 'a<b'}),
        ]),
        "<span class='ql-formula' data-value='a&lt;b'>a&lt;b</span>",
      );
      expect(
        encode([
          op({'poll': 1}),
        ]),
        "<span data-unsupported-embed='poll'></span>",
      );
    });
  });

  group('options', () {
    String withOptions(List delta, HtmlOptions options) =>
        DeltaToHTML.encodeJson(delta, options: options);

    test('css classes', () {
      const options = HtmlOptions(useCssClasses: true);
      expect(
          withOptions(
              line('T', {'align': 'center', 'direction': 'rtl', 'indent': 2}),
              options),
          "<p class='ql-align-center ql-direction-rtl ql-indent-2'>T</p>");
      expect(
          withOptions([
            op('x', {'size': 'huge'})
          ], options),
          "<span class='ql-size-huge'>x</span>");
      expect(
          withOptions([
            op('x', {'font': 'serif'})
          ], options),
          "<span class='ql-font-serif'>x</span>");
      expect(
          withOptions([
            op('x', {'font': 'Open Sans'})
          ], options),
          "<span style='font-family:Open Sans'>x</span>");
      expect(
          withOptions([
            op('x', {'code': true})
          ], options),
          '<code>x</code>');
      expect(withOptions(line('x', {'align': "a' onclick='b"}), options),
          isNot(contains("' onclick='")));
    });

    test('paragraph tag', () {
      const options = HtmlOptions(paragraphTag: 'p');
      expect(withOptions([op('a\n\nb\n')], options),
          '<p>a</p><p><br></p><p>b</p>');
      expect(
          withOptions([
            op({'divider': 'hr'}),
            op('\n')
          ], options),
          '<hr>');
    });

    test('code styles', () {
      const options = HtmlOptions(codeBlockStyle: '', inlineCodeStyle: 'a:b');
      expect(withOptions(line('x', {'code-block': true}), options),
          '<pre><code>x</code></pre>');
      expect(
          withOptions([
            op('x', {'code': true})
          ], options),
          "<code style='a:b'>x</code>");
    });

    test('link target', () {
      expect(
          withOptions([
            op('x', {'link': 'https://a.b'})
          ], const HtmlOptions(linkTarget: '_blank')),
          "<a href='https://a.b' target='_blank' rel='noopener'>x</a>");
    });

    test('embed builders', () {
      final options = HtmlOptions(embedBuilders: {
        'mention': (value, attributes) => '@$value',
        'image': (value, attributes) => '[$value ${attributes['alt']}]',
      });
      expect(
          withOptions([
            op({'mention': 'ann'})
          ], options),
          '@ann');
      expect(
          withOptions([
            op({'custom': '{"mention":"ann"}'})
          ], options),
          '@ann');
      expect(
          withOptions([
            op({'image': 'a.png'}, {'alt': 'A'})
          ], options),
          '[a.png A]');
    });

    test('invalid custom embed', () {
      expect(
          encode([
            op({'custom': 'not json'})
          ]),
          "<span data-unsupported-embed='custom'></span>");
    });

    test('colors', () {
      String color(String value, {bool argb = true}) => withOptions([
            op('x', {'color': value})
          ], HtmlOptions(argbColors: argb));
      expect(color('#FFE53935'), "<span style='color:#E53935'>x</span>");
      expect(color('#80E53935'), "<span style='color:#E5393580'>x</span>");
      expect(color('#E53935'), "<span style='color:#E53935'>x</span>");
      expect(color('#E5393580', argb: false),
          "<span style='color:#E5393580'>x</span>");
    });
  });

  test('code block language', () {
    final html = encode([
      ...line('a', {'code-block': 'dart'}),
      ...line('b', {'code-block': 'dart'}),
      ...line('c', {'code-block': 'css'}),
    ]);
    expect('<pre '.allMatches(html).length, 2);
    expect(
        html,
        contains(
            "<pre data-language='dart'><code class='language-dart' style="));
  });

  test('image alt', () {
    expect(
        encode([
          op({'image': 'a.png'}, {'alt': "it's"})
        ]),
        "<img src='a.png' alt='it&#39;s'>");
  });

  group('decodeHtml', () {
    List decode(String html) => DeltaToHTML.decodeHtml(html);

    test('empty and plain', () {
      expect(decode(''), [op('\n')]);
      expect(decode('a &lt;b&gt;'), [op('a <b>\n')]);
      expect(decode('a<br>b<br>'), [op('a\nb\n')]);
      expect(decode('<p>a</p><p><br></p><p>b</p>'), [op('a\n\nb\n')]);
    });

    test('whitespace collapses like in a browser', () {
      expect(
          decode('\n<div>\n  <p>a\n  b </p>\n  <p>c <b> d</b></p>\n</div>\n'), [
        op('a b\nc '),
        op('d', {'bold': true}),
        op('\n')
      ]);
    });

    test('inline formats', () {
      expect(decode('<strong>a<em>b</em></strong>'), [
        op('a', {'bold': true}),
        op('b', {'bold': true, 'italic': true}),
        op('\n'),
      ]);
      expect(
          decode(
              '<b style="font-weight:normal"><span style="color:rgb(255, 0, 0);'
              'font-size:12pt;font-family:\'Open Sans\', serif">a</span></b>'),
          [
            op('a', {'color': '#FF0000', 'size': '16', 'font': 'Open Sans'}),
            op('\n'),
          ]);
    });

    test('colors', () {
      Object? color(String css, {bool argb = true}) =>
          (DeltaToHTML.decodeHtml("<span style='color:$css'>x</span>",
                  argbColors: argb)
              .first['attributes'] as Map?)?['color'];
      expect(color('#f00'), '#FF0000');
      expect(color('#ff000080'), '#80FF0000');
      expect(color('#ff000080', argb: false), '#FF000080');
      expect(color('rgba(255,0,0,0.5)'), '#80FF0000');
      expect(color('red'), '#FF0000');
      expect(color('var(--x)'), null);
    });

    test('unsafe content is dropped', () {
      expect(
          decode('<script>x</script><a href="javascript:x">a</a>'
              '<img src="javascript:x">'),
          [op('a\n')]);
    });

    test('lists', () {
      final expected = [
        ...line('a', {'list': 'ordered'}),
        ...line('b', {'list': 'bullet', 'indent': 1}),
        ...line('c', {'list': 'ordered'}),
      ];
      expect(
          decode(
              '<ol>\n<li><p>a</p>\n<ul><li>b</li></ul></li>\n<li>c</li></ol>'),
          expected);
      //~ Quill 2 writes every list flat as <ol>
      expect(
          decode('<ol><li data-list="ordered">a</li>'
              '<li data-list="bullet" class="ql-indent-1">b</li>'
              '<li data-list="ordered">c</li></ol>'),
          expected);
    });

    test('code from markdown tools', () {
      expect(
          decode(
              '<pre><code class="language-dart">a\n  <i>b</i>\n</code></pre>'),
          [
            ...line('a', {'code-block': 'dart'}),
            ...line('  b', {'code-block': 'dart'}),
          ]);
    });
  });

  group('round trip', () {
    void check(List delta, List expected) {
      for (final options in const [
        HtmlOptions(),
        HtmlOptions(useCssClasses: true, paragraphTag: 'p'),
      ]) {
        expect(
            DeltaToHTML.decodeHtml(
                DeltaToHTML.encodeJson(delta, options: options)),
            expected);
      }
    }

    test('empty lines and rules', () {
      for (final attributes in [
        {'code-block': true},
        {'blockquote': true},
        {'list': 'bullet'},
        {'header': 2},
      ]) {
        final delta = [op('a'), op('\n\n', attributes), op('b\n')];
        check(delta, delta);
      }
      final rule = [
        op('a\n'),
        op({'divider': 'hr'}),
        op('\nb\n')
      ];
      check(rule, rule);
      final nested = [
        op('\n', {'list': 'bullet'}),
        ...line('x', {'list': 'bullet', 'indent': 1}),
      ];
      check(nested, nested);
    });

    //~ Exported from a flutter_quill 11.6.0 document
    test('real flutter_quill document', () {
      final String json =
          File('test/fixtures/flutter_quill_11_6.json').readAsStringSync();
      final List delta = jsonDecode(json);
      final List expected = jsonDecode(json
          //~ Known differences: equal formats written another way, and the
          //~ custom embed, which has no builder here
          .replaceFirst('"small": true', '"size": "small"')
          .replaceFirst('#FFFFFF00', '#FFFF00')
          .replaceFirst('youtu.be/abc', 'www.youtube.com/embed/abc'));
      expected.removeRange(expected.length - 3, expected.length);
      final html = DeltaToHTML.encodeJson(delta);
      final decoded = DeltaToHTML.decodeHtml(html);
      expect(decoded.sublist(0, decoded.length - 1), expected);
      expect(html, contains('color:#FF000080'));
      expect(html, contains("data-unsupported-embed='mention'"));
    });
  });

  group('spaces', () {
    test('stay visible', () {
      expect(encode([op('  a   b\n c\n')]), '&nbsp; a &nbsp; b<br>&nbsp;c<br>');
      expect(
          encode([
            op('a '),
            op(' b', {'bold': true})
          ]),
          'a <b>&nbsp;b</b>');
      expect(encode([op('a\tb')]), "a<span style='white-space:pre'>\t</span>b");
    });

    test('are unchanged in code blocks', () {
      expect(encode(line('  a  b\t', {'code-block': true})),
          contains('>  a  b\t</code>'));
    });

    test('round trip', () {
      final delta = [
        op('  a   b\n\tc\t d\n '),
        op('\n', {'header': 1})
      ];
      expect(DeltaToHTML.decodeHtml(encode(delta)), delta);
    });
  });

  group('edge cases', () {
    test('header lines inside a quote add no blank line', () {
      expect(
          encode([
            ...line('a', {'blockquote': true, 'header': 2}),
            ...line('b', {'blockquote': true}),
            ...line('c', {'blockquote': true}),
          ]),
          '<blockquote><h2>a</h2>b<br>c</blockquote>');
    });

    test('nested items do not inherit direction and alignment', () {
      final delta = [
        ...line('a', {'list': 'bullet', 'align': 'right', 'direction': 'rtl'}),
        ...line('b', {'list': 'bullet', 'indent': 1}),
      ];
      final html = encode(delta);
      expect(html, contains("<li style='text-align:start;direction:ltr'>b"));
      expect(DeltaToHTML.decodeHtml(html), delta);
    });

    test('unusual attribute values', () {
      expect(encode(line('x', {'header': '2'})), '<h2>x</h2>');
      expect(encode(line('x', {'header': 2.0})), '<h2>x</h2>');
      for (final header in [0, 7, 'x', null, false, double.infinity]) {
        expect(encode(line('x', {'header': header})), 'x<br>');
      }
      expect(encode(line('x', {'list': 'unknown'})), 'x<br>');
      expect(encode(line('x', {'indent': -1})), 'x<br>');
    });

    test('operations without an insert are skipped', () {
      expect(
          encode([
            {'retain': 3},
            op('x'),
            {'delete': 1}
          ]),
          'x');
    });

    test('unicode', () {
      const text = 'é 😀 👨‍👩‍👧 漢字 नमस्ते مرحبا\n';
      expect(encode([op(text)]), text.replaceAll('\n', '<br>'));
      expect(DeltaToHTML.decodeHtml(encode([op(text)])), [op(text)]);
    });

    test('decodeHtml survives broken and extreme html', () {
      for (final html in [
        '<p',
        '</div></p>',
        '<li>x',
        '<ul><b>x</ul>',
        '<!-- x',
        '&#0;&bogus;',
        '<p style="padding-left:99999999999999999999999em">x</p>',
        '<p class="ql-indent-99999999999999999999999 ql-align-">x</p>',
        '<b style="font-size:99999999999999999999999px;color:rgb(9e9)">x</b>',
        '<div>' * 5000,
      ]) {
        final delta = DeltaToHTML.decodeHtml(html);
        expect(delta.last['insert'], endsWith('\n'));
      }
    });
  });

  group('Quill 2 for the web', () {
    test('html copied from the editor', () {
      expect(
          DeltaToHTML.decodeHtml('<div class="ql-code-block-container">'
              '<div class="ql-code-block" data-language="dart">a</div>'
              '<div class="ql-code-block" data-language="dart"><br></div></div>'
              '<ol><li data-list="unchecked" class="ql-align-right">'
              '<span class="ql-ui" contenteditable="false"></span>x</li></ol>'),
          [
            op('a'),
            op('\n\n', {'code-block': 'dart'}),
            ...line('x', {'list': 'unchecked', 'align': 'right'}),
          ]);
    });

    test('getSemanticHTML writes empty lines as <p></p>', () {
      expect(
          DeltaToHTML.decodeHtml('<p>a</p><p></p><p>b</p>'), [op('a\n\nb\n')]);
    });

    test('getSemanticHTML uses &nbsp; for every space', () {
      expect(DeltaToHTML.decodeHtml('<p>a&nbsp;b&nbsp;&nbsp;c</p>'),
          [op('a b  c\n')]);
    });
  });

  //~ Random documents. The seed is fixed, so a failure can be repeated.
  test('random documents', () {
    final Random random = Random(1);
    T pick<T>(List<T> values) => values[random.nextInt(values.length)];
    bool chance(int n) => random.nextInt(n) == 0;

    for (int i = 0; i < 2000; i++) {
      final List delta = [];
      for (int l = random.nextInt(8) + 1; l > 0; l--) {
        for (int t = random.nextInt(4); t > 0; t--) {
          delta.add(op(
              pick(
                  ['a', 'two words', '<b>&"\'', '  x  y', '😀漢', '</p>', '\t']),
              {
                if (chance(3)) 'bold': true,
                if (chance(5)) 'italic': true,
                if (chance(6))
                  'color': pick(['#FF112233', '#80112233', '#112233']),
                if (chance(6)) 'size': pick(['small', 'huge', '18']),
                if (chance(8)) 'link': 'https://a.b/?x=1&y=2',
                if (chance(8)) 'code': true,
              }));
        }
        delta.add(op('\n', {
          ...pick(<Map<String, dynamic>>[
            {},
            {'header': random.nextInt(6) + 1},
            {
              'list': pick(['ordered', 'bullet', 'checked', 'unchecked'])
            },
            {'blockquote': true},
            {
              'code-block': pick([true, 'dart'])
            },
          ]),
          if (chance(4)) 'align': pick(['center', 'right']),
          if (chance(6)) 'direction': 'rtl',
          if (chance(3)) 'indent': random.nextInt(4) + 1,
        }));
      }
      final String text = delta.map((o) => o['insert']).join();
      final String source = jsonEncode(delta);

      for (final options in const [
        HtmlOptions(),
        HtmlOptions(useCssClasses: true, paragraphTag: 'p'),
      ]) {
        final html = DeltaToHTML.encodeJson(delta, options: options);
        expect(jsonEncode(delta), source, reason: 'input was modified');

        //~ Every tag is closed in the right order
        final List<String> open = [];
        for (final tag in RegExp(r"<(/?)([a-z][a-z0-9]*)(?:'[^']*'|[^'>])*>")
            .allMatches(html)) {
          if (const ['br', 'input'].contains(tag.group(2))) continue;
          if (tag.group(1) == '') {
            open.add(tag.group(2)!);
          } else {
            expect(open.removeLast(), tag.group(2), reason: html);
          }
        }
        expect(open, isEmpty, reason: html);

        //~ Text and lines survive, and a second round trip changes nothing
        final decoded = DeltaToHTML.decodeHtml(html);
        String trimmed(String s) =>
            s.split('\n').map((line) => line.trimRight()).join('\n');
        expect(trimmed(decoded.map((o) => o['insert']).join()), trimmed(text),
            reason: html);
        expect(
            DeltaToHTML.decodeHtml(
                DeltaToHTML.encodeJson(decoded, options: options)),
            decoded,
            reason: html);
      }
    }
  });
}
