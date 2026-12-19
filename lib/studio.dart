part of 'now_playing.dart';

class _Studio extends StatefulWidget {
  const _Studio(this.music);
  final Music music;
  @override
  State<_Studio> createState() => _StudioState();
}

class _StudioState extends State<_Studio> {
  late final draft = StudioLibrary.decode(widget.music.designs.encode());
  StudioDesign get design => draft.active;
  HSVColor? _picker;
  int tab = 0;
  bool saving = false;

  Future<void> _save() async {
    setState(() => saving = true);
    final ok = await widget.music.saveStudio(draft);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      return;
    }
    setState(() => saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not save Studio. Try again.')),
    );
  }

  Future<void> _namePreset() async {
    String name = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          final duplicate = draft.presets.containsKey(name);
          return AlertDialog(
            title: const Text('Save preset'),
            content: TextField(
              autofocus: true,
              maxLength: 32,
              decoration: InputDecoration(
                labelText: 'Preset name',
                errorText: duplicate ? 'Name already taken' : null,
              ),
              onChanged: (value) => refresh(() => name = value.trim()),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: name.isEmpty || duplicate
                    ? null
                    : () => Navigator.pop(context, name),
                child: const Text('Add'),
              ),
            ],
          );
        },
      ),
    );
    if (result != null && mounted) {
      setState(() => draft.presets[result] = design.copy());
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: const Color(0xff121113),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Discard changes',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Studio',
          style: TextStyle(
            fontFamily: 'Bricolage',
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: saving ? null : _save,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.music,
          builder: (context, _) {
            final track = widget.music.current;
            final wide = screen.width > screen.height;
            final preview = Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: FittedBox(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: MediaQuery(
                          data: MediaQuery.of(context).removePadding(
                            removeTop: true,
                            removeBottom: true,
                            removeLeft: true,
                            removeRight: true,
                          ),
                          child: SizedBox(
                            width: screen.width,
                            height:
                                screen.height -
                                MediaQuery.paddingOf(context).vertical,
                            child: NowPlaying(
                              music: widget.music,
                              design: design,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            final controls = Material(
              color: const Color(0xff211f22),
              borderRadius: BorderRadius.circular(26),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final (i, label) in [
                        'Styles',
                        'Color',
                        'Fonts',
                        'Presets',
                      ].indexed)
                        Expanded(
                          child: TextButton(
                            onPressed: () => setState(() => tab = i),
                            style: TextButton.styleFrom(
                              foregroundColor: tab == i
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.white60,
                              padding: EdgeInsets.zero,
                            ),
                            child: Text(label),
                          ),
                        ),
                    ],
                  ),
                  const Divider(height: 1, color: Colors.white12),
                  Expanded(
                    child: ListView(
                      key: ValueKey(tab),
                      padding: const EdgeInsets.all(14),
                      children: switch (tab) {
                        0 => [
                          Row(
                            children: [
                              for (final (i, label) in [
                                'Immersive',
                                'Cookie',
                                'Type',
                              ].indexed)
                                Expanded(
                                  child: _tile(
                                    track,
                                    ArtStyle.values[i],
                                    label,
                                  ),
                                ),
                            ],
                          ),
                        ],
                        1 => _colors(track),
                        2 => [
                          for (final title in [true, false]) ...[
                            Text(
                              title ? 'Song title' : 'Artist',
                              style: const TextStyle(color: Colors.white60),
                            ),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final font in StudioFont.values)
                                  ChoiceChip(
                                    showCheckmark: false,
                                    label: Text(
                                      font.label,
                                      style: font.apply(
                                        const TextStyle(fontSize: 16),
                                      ),
                                    ),
                                    selected:
                                        (title
                                            ? design.title
                                            : design.artist) ==
                                        font,
                                    onSelected: (_) => setState(() {
                                      if (title) {
                                        design.title = font;
                                      } else {
                                        design.artist = font;
                                      }
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                        ],
                        _ => [
                          OutlinedButton.icon(
                            onPressed: _namePreset,
                            icon: const Icon(Icons.add),
                            label: const Text('Save current look'),
                          ),
                          ListTile(
                            title: const Text('Original player'),
                            leading: const Icon(Icons.restore_rounded),
                            onTap: () =>
                                setState(() => draft.active = StudioDesign()),
                          ),
                          for (final entry in draft.presets.entries)
                            ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    entry.value.color ?? track.color,
                              ),
                              title: Text(entry.key),
                              onTap: () => setState(
                                () => draft.active = entry.value.copy(),
                              ),
                              trailing: IconButton(
                                tooltip: 'Delete preset',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => setState(
                                  () => draft.presets.remove(entry.key),
                                ),
                              ),
                            ),
                          const Text(
                            'Tap Save to keep changes to your presets.',
                            style: TextStyle(color: Colors.white60),
                          ),
                        ],
                      },
                    ),
                  ),
                ],
              ),
            );
            if (wide) {
              return Row(
                children: [
                  Expanded(child: preview),
                  Expanded(child: controls),
                ],
              );
            }
            return Column(
              children: [
                Expanded(child: preview),
                SizedBox(
                  height: math.min(292, screen.height * .38),
                  child: controls,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tile(Track track, ArtStyle style, String label) {
    final selected = design.style == style;
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: () => setState(() => design.style = style),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              width: 2,
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.transparent,
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 82,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.expand(
                    child: _StudioArt(
                      track,
                      style,
                      false,
                      surface,
                      design.color ?? track.color,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(child: Text(label)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _colors(Track track) {
    final color = design.color ?? track.color;
    final hsv = _picker != null && _picker!.toColor() == color
        ? _picker!
        : HSVColor.fromColor(color);
    final hex = color.toARGB32().toRadixString(16).substring(2).toUpperCase();
    Widget slider(
      String name,
      double value,
      double max,
      HSVColor Function(double) update,
    ) => Row(
      children: [
        SizedBox(width: 82, child: Text(name)),
        Expanded(
          child: Slider(
            value: value,
            max: max,
            onChanged: (v) => setState(() {
              _picker = update(v);
              design.color = _picker!.toColor();
            }),
          ),
        ),
      ],
    );
    return [
      Row(
        children: [
          ChoiceChip(
            label: const Text('Album colors'),
            selected: design.color == null,
            onSelected: (_) => setState(() => design.color = null),
          ),
          const Spacer(),
          CircleAvatar(radius: 13, backgroundColor: color),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () async {
              Color? value;
              final result = await showDialog<Color>(
                context: context,
                builder: (context) => StatefulBuilder(
                  builder: (context, refresh) => AlertDialog(
                    title: const Text('Custom color'),
                    content: TextFormField(
                      initialValue: hex,
                      autofocus: true,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        prefixText: '#',
                        labelText: 'Hex color',
                      ),
                      onChanged: (s) => refresh(
                        () => value = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(s)
                            ? Color(int.parse('ff$s', radix: 16))
                            : null,
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: value == null
                            ? null
                            : () => Navigator.pop(context, value),
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                ),
              );
              if (result != null && mounted) {
                setState(() => design.color = result);
              }
            },
            child: Text('#$hex'),
          ),
        ],
      ),
      slider('Hue', hsv.hue, 360, hsv.withHue),
      slider('Saturation', hsv.saturation, 1, hsv.withSaturation),
      slider('Brightness', hsv.value, 1, hsv.withValue),
    ];
  }
}
