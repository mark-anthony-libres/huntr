import 'package:flutter/material.dart';

import '../state/tap_state.dart';
import '../theme.dart';
import 'avatar.dart';

/// Beside the Taps button for a moment when someone taps me or views my
/// profile: their photo (a blank portrait when it isn't known who) with an
/// eye (viewed) or a hand (tapped) on it; the words only as its tooltip and
/// for screen readers. Tapping it opens them.
class ActivityBubble extends StatelessWidget {
  const ActivityBubble(
      {super.key,
      required this.activity,
      required this.visible,
      required this.onTap,
      this.small = false});

  final TapActivity activity;

  /// Smaller (a phone's bottom bar); full size beside the sidebar.
  final bool small;

  /// Fading in (true) or out.
  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final person = activity.person;
    final name = person == null || person.name.isEmpty ? null : person.name;
    final said = activity.viewed
        ? '${name ?? 'Someone'} viewed you'
        : '${name ?? 'Someone'} tapped you';
    final photo = small ? 34.0 : 36.0;
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 220),
      child: AnimatedScale(
        scale: visible ? 1 : 0.85,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        child: Semantics(
          button: true,
          label: said,
          child: Tooltip(
            message: said,
            child: Material(
              key: const Key('activityBubble'),
              // nothing behind the photo: its own soft shadow sets it off
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                // who, with what happened on their photo
                child: Stack(clipBehavior: Clip.none, children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: HuntrColors.accentGradient,
                        boxShadow: const [
                          BoxShadow(
                              color: Colors.black38,
                              blurRadius: 6,
                              offset: Offset(0, 2)),
                        ]),
                    child: person == null
                        ? Container(
                            key: const Key('activityBubbleBlank'),
                            width: photo,
                            height: photo,
                            decoration: const BoxDecoration(
                                color: HuntrColors.night,
                                shape: BoxShape.circle),
                            child: Icon(Icons.person_rounded,
                                color: HuntrColors.muted, size: photo * 0.66),
                          )
                        : Avatar(
                            profile: person, size: photo, showOnline: false),
                  ),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: activity.viewed
                            ? HuntrColors.surfaceHigh
                            : HuntrColors.orange,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: HuntrColors.surfaceHigh, width: 2),
                      ),
                      child: _Moving(
                          viewed: activity.viewed,
                          child: Icon(
                              activity.viewed
                                  ? Icons.visibility_rounded
                                  : Icons.waving_hand_rounded,
                              key: Key(activity.viewed
                                  ? 'activityBubbleViewed'
                                  : 'activityBubbleTapped'),
                              color: Colors.white,
                              size: 11)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What happened, moving: a tap's hand waves (a quick rock, then a rest),
/// a view's eye blinks. Still when the device asks for less motion.
class _Moving extends StatefulWidget {
  const _Moving({required this.viewed, required this.child});

  final bool viewed;
  final Widget child;

  @override
  State<_Moving> createState() => _MovingState();
}

class _MovingState extends State<_Moving> with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));

  // the hand: tilts (radians) over the first part of each beat, then rests
  static final _wave = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.45), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 0.45, end: -0.3), weight: 10),
    TweenSequenceItem(tween: Tween(begin: -0.3, end: 0.45), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 0.45, end: -0.3), weight: 10),
    TweenSequenceItem(tween: Tween(begin: -0.3, end: 0.0), weight: 10),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 50),
  ]);

  // the eye: open, a quick blink near the end of each beat
  static final _blink = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 70),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.1), weight: 6),
    TweenSequenceItem(tween: Tween(begin: 0.1, end: 1.0), weight: 6),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 18),
  ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _beat.stop();
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _beat,
        child: widget.child,
        builder: (context, child) => widget.viewed
            ? Transform.scale(scaleY: _blink.evaluate(_beat), child: child)
            // rocked from the wrist (lower middle), like a wave
            : Transform.rotate(
                angle: _wave.evaluate(_beat),
                alignment: const Alignment(0.2, 0.8),
                child: child),
      );
}
