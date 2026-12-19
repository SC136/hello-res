import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'listening.dart';
import 'recap_card.dart';
import 'recap_data.dart';
import 'track.dart';

class RecapPage extends StatefulWidget {
  const RecapPage({
    super.key,
    required this.log,
    required this.tracks,
    required this.start,
    required this.end,
    required this.monthly,
  });
  final ListeningLog log;
  final List<Track> tracks;
  final DateTime start, end;
  final bool monthly;
  @override
  State<RecapPage> createState() => _RecapPageState();
}

class _RecapPageState extends State<RecapPage> {
  late DateTime first = widget.start, last = widget.end;
  late String period = first == last
      ? 'Custom'
      : widget.monthly
      ? 'Month'
      : '7 days';
  RecapStyle style = RecapStyle.vinyl;
  RecapSize size = RecapSize.portrait;
  bool artist = true,
      tracks = true,
      time = true,
      album = true,
      chart = true,
      busy = false;
  late RecapData data;
  Future<Uint8List>? preview;
  @override
  void initState() {
    super.initState();
    _read();
  }

  void _read() {
    data = RecapData.fromLog(widget.log, widget.tracks, first, last);
    if (data.ranked.isEmpty) time = true;
    _refresh();
  }

  void _refresh() {
    preview = data.totalMs == 0
        ? null
        : RecapCard(
            data,
            style: style,
            size: size,
            showArtist: artist,
            showTracks: tracks,
            showTime: time,
            albumColor: album,
            showChart: chart,
          ).render();
  }

  void _edit(VoidCallback change) => setState(() {
    change();
    _refresh();
  });
  Future<void> _pick(String next) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final dates = widget.log.dates;
    final oldest = dates.isEmpty ? today : DateTime.parse(dates.last);
    if (next == 'Custom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: first.isBefore(oldest) ? first : oldest,
        lastDate: today,
        initialDateRange: DateTimeRange(
          start: first.isAfter(today) ? today : first,
          end: last.isAfter(today) ? today : last,
        ),
        helpText: 'Choose recap dates',
      );
      if (range == null || !mounted) return;
      first = range.start;
      last = range.end;
    } else {
      final anchor = last.isAfter(today) ? today : last;
      switch (next) {
        case '7 days':
          first = DateTime(anchor.year, anchor.month, anchor.day - 6);
          last = anchor;
        case 'Month':
          first = DateTime(anchor.year, anchor.month);
          last = DateTime(anchor.year, anchor.month + 1, 0);
        case 'Year':
          first = DateTime(anchor.year);
          last = DateTime(anchor.year, 12, 31);
      }
    }
    setState(() {
      period = next;
      _read();
    });
  }

  void notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _export(Uint8List bytes, bool share) async {
    setState(() => busy = true);
    try {
      if (share) {
        final root = await getTemporaryDirectory();
        final folder = await Directory(
          '${root.path}/recaps',
        ).create(recursive: true);
        final id = DateTime.now().millisecondsSinceEpoch;
        await for (final f in folder.list()) {
          if (f is File &&
              id - (await f.lastModified()).millisecondsSinceEpoch >
                  Duration.millisecondsPerDay) {
            await f.delete();
          }
        }
        await File('${folder.path}/$id.png').writeAsBytes(bytes, flush: true);
        if (mounted) {
          await const MethodChannel(
            'dev.swar.hello_res/recap',
          ).invokeMethod<void>('share', id);
        }
      } else {
        final path = await FilePicker.platform.saveFile(
          dialogTitle: 'Save recap',
          fileName:
              'Hello-Res-${ListeningLog.date(first)}-${ListeningLog.date(last)}.png',
          type: FileType.custom,
          allowedExtensions: ['png'],
          bytes: Platform.isAndroid ? bytes : null,
        );
        if (path == null) return;
        if (!Platform.isAndroid) {
          await File(path).writeAsBytes(bytes, flush: true);
        }
        notice('Recap saved');
      }
    } catch (_) {
      notice(
        share
            ? 'Could not open sharing. Try saving the PNG.'
            : 'Could not save the PNG. Try another folder.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget choices(List<String> labels, int selected, ValueChanged<int> choose) =>
      Wrap(
        spacing: 6,
        children: [
          for (final (i, label) in labels.indexed)
            ChoiceChip(
              label: Text(label),
              showCheckmark: false,
              selected: selected == i,
              onSelected: (_) => choose(i),
            ),
        ],
      );
  @override
  Widget build(BuildContext context) {
    final periods = ['7 days', 'Month', 'Year', 'Custom'];
    final hasTracks = data.ranked.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Recap'), centerTitle: true),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: FutureBuilder<Uint8List>(
            future: preview,
            builder: (context, snap) {
              final bytes = snap.connectionState == ConnectionState.done
                  ? snap.data
                  : null;
              final card = Padding(
                padding: const EdgeInsets.all(12),
                child: Center(
                  child: preview == null
                      ? const Text(
                          'No listening time in this period.\nChoose another date range.',
                          textAlign: TextAlign.center,
                        )
                      : snap.hasError
                      ? TextButton(
                          onPressed: () => setState(_refresh),
                          child: const Text('Retry preview'),
                        )
                      : bytes == null
                      ? const CircularProgressIndicator()
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.contain,
                            semanticLabel:
                                'Listening recap, ${recapRange(first, last)}',
                          ),
                        ),
                ),
              );
              final controls = Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        TextButton.icon(
                          onPressed: () => _pick('Custom'),
                          icon: const Icon(Icons.date_range_outlined),
                          label: Text(recapRange(first, last)),
                        ),
                        choices(
                          periods,
                          periods.indexOf(period),
                          (i) => _pick(periods[i]),
                        ),
                        const Divider(),
                        choices(
                          ['Portrait', 'Story', 'Square'],
                          size.index,
                          (i) => _edit(() => size = RecapSize.values[i]),
                        ),
                        if (hasTracks && tracks)
                          choices(
                            ['Vinyl', 'Type', 'Collage', 'Minimal'],
                            style.index,
                            (i) => _edit(() => style = RecapStyle.values[i]),
                          ),
                        const Divider(),
                        if (hasTracks) ...[
                          SwitchListTile(
                            title: const Text('Album colors'),
                            value: album,
                            onChanged: (v) => _edit(() => album = v),
                          ),
                          SwitchListTile(
                            title: const Text('Top tracks and covers'),
                            value: tracks,
                            onChanged: (v) => _edit(() {
                              tracks = v;
                              if (!v && !artist) time = true;
                            }),
                          ),
                          SwitchListTile(
                            title: const Text('Artist names'),
                            value: artist,
                            onChanged: (v) => _edit(() {
                              artist = v;
                              if (!v && !tracks) time = true;
                            }),
                          ),
                          SwitchListTile(
                            title: const Text('Listening time'),
                            value: time,
                            onChanged: tracks || artist
                                ? (v) => _edit(() => time = v)
                                : null,
                          ),
                        ],
                        if (time && size == RecapSize.story)
                          SwitchListTile(
                            title: const Text('Daily chart'),
                            value: chart,
                            onChanged: (v) => _edit(() => chart = v),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.download_rounded),
                            label: const Text('Save PNG'),
                            onPressed: bytes == null
                                ? null
                                : () => _export(bytes, false),
                          ),
                        ),
                        if (Platform.isAndroid) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              icon: const Icon(Icons.ios_share_rounded),
                              label: const Text('Share'),
                              onPressed: bytes == null
                                  ? null
                                  : () => _export(bytes, true),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
              return LayoutBuilder(
                builder: (_, box) => box.maxWidth > box.maxHeight
                    ? Row(
                        children: [
                          Expanded(child: card),
                          Expanded(child: controls),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(flex: 6, child: card),
                          Expanded(flex: 5, child: controls),
                        ],
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}
