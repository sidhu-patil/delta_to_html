// ignore_for_file: avoid_print
import 'package:delta_to_html/delta_to_html.dart';

void main() {
  // With flutter_quill: controller.document.toDelta().toJson()
  final List delta = [
    {'insert': 'Shopping'},
    {
      'insert': '\n',
      'attributes': {'header': 1, 'align': 'center'}
    },
    {'insert': 'Ask '},
    {
      'insert': {'mention': 'ann'}
    },
    {'insert': ' about:\nApples'},
    {
      'insert': '\n',
      'attributes': {'list': 'bullet'}
    },
    {
      'insert': 'Green',
      'attributes': {'bold': true}
    },
    {'insert': ' tea'},
    {
      'insert': '\n',
      'attributes': {'list': 'bullet'}
    },
  ];

  final String html = DeltaToHTML.encodeJson(
    delta,
    options: HtmlOptions(
      paragraphTag: 'p',
      embedBuilders: {'mention': (value, attributes) => '<i>@$value</i>'},
    ),
  );
  print(html);

  // With flutter_quill: Document.fromJson(...)
  print(DeltaToHTML.decodeHtml(html));
}
