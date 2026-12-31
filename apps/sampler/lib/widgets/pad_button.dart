import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/starter_kit.dart';
import 'segment_display.dart';

/// Tactile on-screen pad with LED state, press animation and multi-touch friendly
/// gesture handling (each pad owns its own pointer).
class PadButton extends StatefulWidget {
  const PadButton({
    super.key,
    required this.info,
    required this.lit,
    required this.onDown,
    required this.onUp,
    this.cornerLabel,
  });

  final PadInfo info;
  final bool lit;
  final VoidCallback onDown;
  final VoidCallback onUp;
  final String? cornerLabel;

  @override
  State<PadButton> createState() => _PadButtonState();
}

class _PadButtonState extends State<PadButton> {
  final Set<int> _pointers = {};

  bool get _pressed => _pointers.isNotEmpty;

  void _down(PointerDownEvent event) {
    _pointers.add(event.pointer);
    if (_pointers.length == 1) {
      setState(() {});
      widget.onDown();
    }
  }

  void _up(PointerEvent event) {
    if (!_pointers.remove(event.pointer)) return;
    if (_pointers.isEmpty) {
      setState(() {});
      widget.onUp();
    }
  }

  @override
  void dispose() {
    if (_pointers.isNotEmpty) {
      widget.onUp();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = _pressed || widget.lit;
    return Semantics(
      button: true,
      label: 'Pad ${widget.info.number}, ${widget.info.name}',
      value: widget.lit ? 'active' : 'idle',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 140;
            final labelSize = compact ? 13.0 : 14.5;
            return AnimatedScale(
              scale: _pressed ? 0.965 : 1.0,
              duration: const Duration(milliseconds: 60),
              curve: Curves.easeOut,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 90),
                curve: Curves.easeOut,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(compact ? 9 : 11),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: active
                        ? const [Color(0xFF5E2A20), Color(0xFF34140F)]
                        : const [Color(0xFF27483C), Color(0xFF142C24)],
                  ),
                  border: Border.all(
                    color: active
                        ? SamplerColors.gold.withValues(alpha: 0.95)
                        : SamplerColors.padEdge,
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 5,
                      offset: const Offset(0, 3),
                    ),
                    if (active)
                      BoxShadow(
                        color: const Color(0xFFFFB347).withValues(alpha: 0.38),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: 1.5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(9)),
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(compact ? 9 : 12,
                          compact ? 7 : 9, compact ? 8 : 11, compact ? 7 : 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                widget.cornerLabel ??
                                    widget.info.number
                                        .toString()
                                        .padLeft(2, '0'),
                                style: TextStyle(
                                  fontFamily: 'BarlowCondensed',
                                  fontWeight: FontWeight.w600,
                                  fontSize: widget.cornerLabel == 'enter'
                                      ? (compact ? 14 : 16)
                                      : (compact ? 23 : 26),
                                  height: 1.0,
                                  color: active
                                      ? SamplerColors.gold
                                      : SamplerColors.bone
                                          .withValues(alpha: 0.78),
                                ),
                              ),
                              const Spacer(),
                              LedDot(on: widget.lit, size: compact ? 6 : 7),
                            ],
                          ),
                          const Spacer(),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              widget.info.name,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: 'BarlowCondensed',
                                fontSize: labelSize,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.9,
                                color: active
                                    ? SamplerColors.bone
                                    : SamplerColors.bone
                                        .withValues(alpha: 0.82),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
