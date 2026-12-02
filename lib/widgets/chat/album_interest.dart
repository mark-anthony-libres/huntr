import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/huntr_backend.dart';
import '../../theme.dart';

/// Whether I'm interested in their album of a trade, asked only of me: on
/// the album's last page, after its last item ([inside]), or - when I
/// closed it before answering - in my own chat, above the message box
/// (never a message itself; while I ignore it, or hide it with ×, it stays
/// asked and comes back next time). Yes tells them (one message); "Not
/// right now" tells nobody.
/// The other person's name to say (null or blank: none, then said without
/// one; never "they", which reads as several people).
String? _named(String? name) =>
    name == null || name.trim().isEmpty ? null : name.trim();

class AlbumInterestPrompt extends StatefulWidget {
  const AlbumInterestPrompt(
      {super.key,
      required this.onAnswer,
      this.onHide,
      this.inside = false,
      this.name});

  /// Whose album it is (e.g. Sam), to name them.
  final String? name;

  /// Saves my answer (throws [BackendException] when it couldn't).
  final Future<void> Function(bool interested) onAnswer;

  /// Out of the way for now (nothing is saved); null: no ×.
  final VoidCallback? onHide;

  /// On the album's own last page: in the middle, no handle.
  final bool inside;

  @override
  State<AlbumInterestPrompt> createState() => _AlbumInterestPromptState();
}

class _AlbumInterestPromptState extends State<AlbumInterestPrompt> {
  /// The answer being saved (null: none).
  bool? _saving;
  String? _error;

  Future<void> _answer(bool interested) async {
    if (_saving != null) return;
    setState(() {
      _saving = interested;
      _error = null;
    });
    try {
      await widget.onAnswer(interested);
    } on BackendException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'That didn’t go through. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saving = _saving;
    final name = _named(widget.name);
    final ask = name == null
        ? 'Want to say you’re interested?'
        : 'Want to let $name know you’re interested?';
    return _Card(
      key: const Key('albumInterestPrompt'),
      inside: widget.inside,
      onHide: saving == null ? widget.onHide : null,
      children: [
        // (in the album its photos lead in; no heart needed)
        if (!widget.inside) ...[
          Icon(Icons.favorite_border_rounded,
              color: HuntrColors.orange, size: 34),
          const SizedBox(height: 8),
        ],
        Text('Interested?',
            style: TextStyle(
                fontSize: widget.inside ? 26 : 19,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(widget.inside ? ask : 'You’ve had a look at the album. $ask',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: HuntrColors.muted,
                height: 1.4,
                fontSize: widget.inside ? 15.5 : null)),
        SizedBox(height: widget.inside ? 28 : 16),
        DecoratedBox(
          decoration: ShapeDecoration(
              gradient: HuntrColors.accentGradient,
              shape: const StadiumBorder()),
          child: FilledButton(
            key: const Key('albumInterestYes'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              foregroundColor: Colors.black,
              disabledForegroundColor: Colors.black54,
              shadowColor: Colors.transparent,
              textStyle: const TextStyle(
                  fontFamily: huntrFontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w800),
            ),
            onPressed: saving == null ? () => _answer(true) : null,
            child: saving == true
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.black))
                : const Text('Yes, I’m interested'),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const Key('albumInterestNotNow'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            shape: const StadiumBorder(),
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
          ),
          onPressed: saving == null ? () => _answer(false) : null,
          child: saving == false
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Not right now'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!,
              key: const Key('albumInterestError'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: HuntrColors.coral, fontSize: 13)),
        ],
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.lock_outline_rounded,
              size: 14, color: HuntrColors.muted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
                name == null
                    ? 'Only a yes is shared.'
                    : '$name only finds out if you say yes.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: HuntrColors.muted, fontSize: 12)),
          ),
        ]),
      ],
    );
  }
}

/// Right after a yes: 'Sent' for a few seconds (or until ×).
class AlbumInterestSent extends StatefulWidget {
  const AlbumInterestSent(
      {super.key, required this.onDone, this.inside = false, this.name});

  /// Whose album it is (e.g. Sam), to name them.
  final String? name;

  final VoidCallback onDone;

  /// On the album's last page: stays (no ×, no timer).
  final bool inside;

  @override
  State<AlbumInterestSent> createState() => _AlbumInterestSentState();
}

class _AlbumInterestSentState extends State<AlbumInterestSent> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!widget.inside) {
      _timer = Timer(const Duration(seconds: 5), widget.onDone);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      key: const Key('albumInterestSent'),
      inside: widget.inside,
      onHide: widget.inside ? null : widget.onDone,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _sparks(left: true),
          const SizedBox(width: 8),
          Icon(Icons.favorite_rounded, color: HuntrColors.orange, size: 34),
          const SizedBox(width: 8),
          _sparks(left: false),
        ]),
        const SizedBox(height: 10),
        const Text('Sent',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
            _named(widget.name) == null
                ? 'If it’s mutual, you’ll get a message.'
                : 'If ${_named(widget.name)} is interested too, you’ll get a '
                    'message.',
            textAlign: TextAlign.center,
            style: TextStyle(color: HuntrColors.muted, height: 1.4)),
      ],
    );
  }
}

/// Two little strokes beside the heart, leaning out.
Widget _sparks({required bool left}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          left ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        for (final (i, length) in [(0, 9.0), (1, 6.0)])
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 5),
            child: Transform.rotate(
              angle: (left ? 1 : -1) * (i == 0 ? 0.6 : -0.5),
              child: Container(
                  width: length,
                  height: 2.4,
                  decoration: BoxDecoration(
                      color: HuntrColors.orange,
                      borderRadius: BorderRadius.circular(2))),
            ),
          ),
      ],
    );

/// The prompt's rounded card, with a quiet × to put it away (in the chat);
/// on the album's last page ([inside]) no card, just what it says, in the
/// middle.
class _Card extends StatelessWidget {
  const _Card(
      {super.key, required this.children, this.onHide, this.inside = false});

  final List<Widget> children;
  final VoidCallback? onHide;
  final bool inside;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: inside ? Alignment.center : Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: inside ? 360 : 520),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          padding: inside
              ? EdgeInsets.zero
              : const EdgeInsets.fromLTRB(18, 10, 18, 16),
          // inside the album: on the album's own black, no box
          decoration: inside
              ? null
              : BoxDecoration(
                  color: HuntrColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: HuntrColors.border),
                ),
          child: Stack(children: [
            Column(mainAxisSize: MainAxisSize.min, children: [
              // the sheet's little handle, as in the rest of the app
              if (!inside)
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2)),
                ),
              ...children,
            ]),
            if (onHide != null)
              Positioned(
                top: -6,
                right: -10,
                child: IconButton(
                  key: const Key('albumInterestHide'),
                  tooltip: 'Hide',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded,
                      size: 20, color: HuntrColors.muted),
                  onPressed: onHide,
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// In the chat, centred like a note (not a bubble): a beating heart and
/// "Sam is interested in your album" (to the album's owner), or, to me,
/// "You told Sam you're interested".
class AlbumInterestCard extends StatefulWidget {
  const AlbumInterestCard(
      {super.key, required this.message, required this.otherName});

  final ChatMessage message;
  final String otherName;

  @override
  State<AlbumInterestCard> createState() => _AlbumInterestCardState();
}

class _AlbumInterestCardState extends State<AlbumInterestCard>
    with SingleTickerProviderStateMixin {
  // a heartbeat: two quick beats, then a rest
  late final _beat = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))
    // a few beats when it shows, then still
    ..repeat(count: 3);

  static final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1, end: 1.25), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1.25, end: 1), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1, end: 1.18), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1.18, end: 1), weight: 12),
    TweenSequenceItem(tween: ConstantTween(1), weight: 58),
  ]);

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mine = widget.message.fromMe;
    final who = widget.otherName.isEmpty ? 'Someone' : widget.otherName;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final heart =
        Icon(Icons.favorite_rounded, color: HuntrColors.orange, size: 18);
    return Padding(
      key: Key('albumInterest-${widget.message.id ?? widget.message.clientId}'),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          still
              ? heart
              : ScaleTransition(scale: _scale.animate(_beat), child: heart),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
                mine
                    ? 'You told $who you’re interested'
                    : '$who is interested in your album',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        ]),
      ]),
    );
  }
}
