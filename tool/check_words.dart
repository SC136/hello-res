import 'package:hello_res/lyric_sheet.dart';

void main() {
  final sheet = parseLyrics(
    '[offset:100]\n[00:01.00]<00:01.00>Hello <00:01.50>there<00:02.00>\n[00:03]Next line',
  )!;
  final first = sheet.lines.first;
  assert(first.text == 'Hello there');
  assert(first.words.length == 2);
  assert(first.words[0] == (const Duration(milliseconds: 900), 'Hello '));
  assert(first.words[1] == (const Duration(milliseconds: 1400), 'there'));
  assert(sheet.lines.last.words.isEmpty);
  assert(parseLyrics('Offline')!.lines.single.words.isEmpty);
}
