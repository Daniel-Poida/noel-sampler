import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/sampler_backend.dart';

Future<void> showMidiDevicesSheet(
    BuildContext context, SamplerBackend backend) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => MidiDevicesSheet(backend: backend),
  );
}

class MidiDevicesSheet extends StatefulWidget {
  const MidiDevicesSheet({super.key, required this.backend});

  final SamplerBackend backend;

  @override
  State<MidiDevicesSheet> createState() => _MidiDevicesSheetState();
}

class _MidiDevicesSheetState extends State<MidiDevicesSheet> {
  MidiStatus _status = const MidiStatus.empty();
  bool _loading = true;
  bool _busy = false;
  int? _channel; // null = all channels, 0..15 = channel 1..16
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await widget.backend.midiStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      final status = await widget.backend.midiStatus();
      if (!mounted) return;
      setState(() => _status = status);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _selectChannel(int? channel) {
    setState(() => _channel = channel);
    widget.backend.setMidiChannel(channel);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.86),
      decoration: const BoxDecoration(
        color: SamplerColors.studioBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: SamplerColors.studioLine)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: SamplerColors.studioLine,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('MIDI DEVICES', style: PanelText.studioTitle),
                      SizedBox(height: 2),
                      Text(
                        'Notes 36–47 (any octave) play the 12 pads of the active group. '
                        'Start/Stop controls the transport.',
                        style: PanelText.studioSecondary,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh ports',
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded,
                      color: SamplerColors.accent),
                ),
              ],
            ),
          ),
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: SamplerColors.danger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: SamplerColors.danger.withValues(alpha: 0.5)),
              ),
              child: Text(_error!,
                  style: PanelText.studioBody
                      .copyWith(color: SamplerColors.textPrimary)),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('INPUT CHANNEL', style: PanelText.studioCaption),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _ChannelChip(
                          label: 'ALL',
                          selected: _channel == null,
                          onTap: () => _selectChannel(null),
                        ),
                        for (var c = 0; c < 16; c++)
                          _ChannelChip(
                            label: 'CH ${c + 1}',
                            selected: _channel == c,
                            onTap: () => _selectChannel(c),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: CircularProgressIndicator(
                            color: SamplerColors.accent),
                      ),
                    )
                  else ...[
                    _sectionTitle('INPUTS', _status.inputs.length),
                    const SizedBox(height: 8),
                    if (_status.inputs.isEmpty)
                      const _EmptyPorts(
                        icon: Icons.input_rounded,
                        text:
                            'No MIDI input ports found. Connect a USB or Bluetooth MIDI keyboard and tap Refresh.',
                      )
                    else
                      for (var i = 0; i < _status.inputs.length; i++)
                        _PortTile(
                          icon: Icons.input_rounded,
                          name: _status.inputs[i],
                          connected:
                              _status.connectedInput == _status.inputs[i],
                          busy: _busy,
                          onConnect: () =>
                              _run(() => widget.backend.connectMidiInput(i)),
                          onDisconnect: () =>
                              _run(widget.backend.disconnectMidiInput),
                        ),
                    const SizedBox(height: 16),
                    _sectionTitle('OUTPUTS', _status.outputs.length),
                    const SizedBox(height: 8),
                    if (_status.outputs.isEmpty)
                      const _EmptyPorts(
                        icon: Icons.output_rounded,
                        text:
                            'No MIDI output ports found. Connect a MIDI device or virtual port and tap Refresh.',
                      )
                    else
                      for (var i = 0; i < _status.outputs.length; i++)
                        _PortTile(
                          icon: Icons.output_rounded,
                          name: _status.outputs[i],
                          connected:
                              _status.connectedOutput == _status.outputs[i],
                          busy: _busy,
                          onConnect: () =>
                              _run(() => widget.backend.connectMidiOutput(i)),
                          onDisconnect: () =>
                              _run(widget.backend.disconnectMidiOutput),
                        ),
                    if (_status.hasConnections) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _busy
                              ? null
                              : () => _run(widget.backend.disconnectAllMidi),
                          child: const Text(
                            'DISCONNECT ALL',
                            style: TextStyle(
                              fontFamily: 'BarlowCondensed',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.1,
                              color: SamplerColors.accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, int count) {
    return Row(
      children: [
        Text(title, style: PanelText.studioCaption),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: SamplerColors.accentMuted,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              fontFamily: 'BarlowCondensed',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: SamplerColors.accentBright,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChannelChip extends StatelessWidget {
  const _ChannelChip(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? SamplerColors.accentMuted
                : SamplerColors.studioSurface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? SamplerColors.accent : SamplerColors.studioLine,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'BarlowCondensed',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.7,
              color: selected
                  ? SamplerColors.accentBright
                  : SamplerColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyPorts extends StatelessWidget {
  const _EmptyPorts({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SamplerColors.studioSurface,
        borderRadius: BorderRadius.circular(14),
        border:
            Border.all(color: SamplerColors.studioLine.withValues(alpha: 0.7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: SamplerColors.textTertiary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: PanelText.studioSecondary)),
        ],
      ),
    );
  }
}

class _PortTile extends StatelessWidget {
  const _PortTile({
    required this.icon,
    required this.name,
    required this.connected,
    required this.busy,
    required this.onConnect,
    required this.onDisconnect,
  });

  final IconData icon;
  final String name;
  final bool connected;
  final bool busy;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: connected
            ? SamplerColors.accentMuted.withValues(alpha: 0.55)
            : SamplerColors.studioSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: connected
              ? SamplerColors.accent.withValues(alpha: 0.75)
              : SamplerColors.studioLine.withValues(alpha: 0.75),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: connected
                  ? SamplerColors.accent.withValues(alpha: 0.18)
                  : SamplerColors.studioRaised,
            ),
            child: Icon(icon,
                size: 17,
                color: connected
                    ? SamplerColors.accentBright
                    : SamplerColors.textSecondary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: PanelText.studioBody,
                    overflow: TextOverflow.ellipsis),
                if (connected)
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Text(
                      'CONNECTED',
                      style: TextStyle(
                        fontFamily: 'BarlowCondensed',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                        color: SamplerColors.accentBright,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: busy ? null : (connected ? onDisconnect : onConnect),
            style: TextButton.styleFrom(
              backgroundColor:
                  connected ? SamplerColors.studioRaised : SamplerColors.accent,
              foregroundColor: connected
                  ? SamplerColors.accentBright
                  : const Color(0xFF22100D),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              minimumSize: const Size(0, 36),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999)),
            ),
            child: Text(
              connected ? 'DISCONNECT' : 'CONNECT',
              style: const TextStyle(
                fontFamily: 'BarlowCondensed',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.9,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
