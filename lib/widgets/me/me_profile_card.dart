import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;

import '../../models/models.dart';
import '../../theme.dart';
import '../photos/cached_photo_image.dart';
import '../profile/photo_gallery.dart'
    show PhotoCounter, PhotoPageBars, photoCarouselEvery, photoCarouselSlide;
import '../verified_badge.dart';

/// The top of Me: my photos big (swipe through them), my story on top, my
/// name and bio over the bottom with Edit profile and Preview, and a row of
/// my photos under it.
class MeProfileCard extends StatefulWidget {
  const MeProfileCard({
    super.key,
    required this.name,
    required this.age,
    required this.bio,
    required this.photos,
    required this.maxPhotos,
    required this.placeholder,
    required this.story,
    required this.onEdit,
    required this.onPreview,
    this.verified = false,
    this.showPhotoRow = true,
  });

  /// The row of my photos under the big one (off where my photos are
  /// shown beside it: Me on a wide screen).
  final bool showPhotoRow;

  final String name;
  final int age;
  final String bio;

  /// The blue check by my name.
  final bool verified;

  /// My profile photos, the main one first.
  final List<ProfilePhoto> photos;

  /// The most I can have (null until known: the row offers to add one).
  final int? maxPhotos;

  /// Shown until I have a photo (my character avatar).
  final Widget placeholder;

  /// At the top right of the photo.
  final Widget story;
  final VoidCallback onEdit;
  final VoidCallback onPreview;

  @override
  State<MeProfileCard> createState() => _MeProfileCardState();
}

class _MeProfileCardState extends State<MeProfileCard> {
  /// How often the photos move on by themselves.

  final _pages = PageController();

  /// The page shown; the pages go round, so the photo is this modulo the
  /// number of photos.
  int _page = 0;
  Timer? _timer;

  int get _count => widget.photos.length;
  int get _photo => _count == 0 ? 0 : _page % _count;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(MeProfileCard old) {
    super.didUpdateWidget(old);
    // a photo was added, removed or reordered: back to the main one
    if (old.photos.length != _count ||
        old.photos.firstOrNull?.id != widget.photos.firstOrNull?.id) {
      _page = 0;
      if (_pages.hasClients) _pages.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  /// Starts the clock again (after a touch, so it doesn't jump right away).
  void _restart() {
    _timer?.cancel();
    _timer = Timer.periodic(photoCarouselEvery, (_) {
      // not while another screen covers Me, or with one photo
      if (_count > 1 &&
          _pages.hasClients &&
          TickerMode.getValuesNotifier(context).value.enabled) {
        _go(_page + 1);
      }
    });
  }

  void _go(int page) => _pages.animateToPage(page,
      duration: photoCarouselSlide, curve: Curves.easeInOut);

  /// Shows photo [index] (from the row of photos).
  void _show(int index) {
    _restart();
    _go(_page - _photo + index);
  }

  /// The next (1) or previous (-1) photo.
  void _step(int by) {
    if (_count > 1 && _page + by >= 0) _go(_page + by);
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    return LayoutBuilder(builder: (context, box) {
      final height = (box.maxWidth * 1.2).clamp(380.0, 640.0);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: height,
          decoration: BoxDecoration(
            color: HuntrColors.surface,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: HuntrColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(fit: StackFit.expand, children: [
            if (photos.isEmpty)
              widget.placeholder
            else
              // swipe, drag with a mouse, or tap the left or right side;
              // holding it pauses; letting go starts the clock again
              Listener(
                onPointerDown: (_) => _timer?.cancel(),
                onPointerUp: (_) => _restart(),
                onPointerCancel: (_) => _restart(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (tap) =>
                      _step(tap.localPosition.dx < box.maxWidth / 2 ? -1 : 1),
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: PointerDeviceKind.values.toSet()),
                    child: PageView.builder(
                      key: const Key('mePhotos'),
                      controller: _pages,
                      // no count: it goes round
                      onPageChanged: (page) => setState(() => _page = page),
                      itemBuilder: (_, i) =>
                          CachedPhotoImage(photos[i % photos.length]),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _NameAndActions(
                name: widget.name,
                age: widget.age,
                bio: widget.bio,
                verified: widget.verified,
                onEdit: widget.onEdit,
                onPreview: widget.onPreview,
              ),
            ),
            // as on a profile: a bar per photo, and which one
            if (photos.length > 1) ...[
              Positioned(
                left: 16,
                right: 16,
                top: 10,
                child: PhotoPageBars(page: _photo, count: photos.length),
              ),
              Positioned(
                top: 22,
                left: 12,
                child: PhotoCounter(
                    key: const Key('mePhotoCount'),
                    page: _photo,
                    count: photos.length),
              ),
            ],
            Positioned(top: 22, right: 12, child: widget.story),
          ]),
        ),
        if (widget.showPhotoRow) ...[
          const SizedBox(height: 12),
          _PhotoRow(
            photos: photos,
            canAdd:
                widget.maxPhotos == null || photos.length < widget.maxPhotos!,
            selected: _photo,
            onOpen: _show,
            onAdd: widget.onEdit,
          ),
        ],
      ]);
    });
  }
}

class _NameAndActions extends StatelessWidget {
  const _NameAndActions({
    required this.name,
    required this.age,
    required this.bio,
    required this.onEdit,
    required this.onPreview,
    required this.verified,
  });

  final String name;
  final int age;
  final String bio;
  final bool verified;
  final VoidCallback onEdit;

  static const _textShadow = [
    Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 1)),
  ];
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    // the shade lets swipes through to the photos; only the text and
    // buttons take touches
    return Stack(children: [
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // clear at the top, then dark enough behind the text for
                // any photo (a bright one too)
                stops: const [0, 0.3, 0.55, 1],
                colors: [
                  HuntrColors.night.withValues(alpha: 0),
                  HuntrColors.night.withValues(alpha: 0.7),
                  HuntrColors.night.withValues(alpha: 0.9),
                  HuntrColors.night.withValues(alpha: 0.98),
                ],
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 96, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // a long name shortens; the age always shows
            DefaultTextStyle.merge(
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  shadows: _textShadow),
              child: Row(children: [
                Flexible(child: _ShortName(name)),
                Text(', $age'),
                if (verified) ...[
                  const SizedBox(width: 8),
                  VerifiedBadge(key: const Key('meVerified'), name: name),
                ],
              ]),
            ),
            const SizedBox(height: 6),
            if (bio.isEmpty)
              OutlinedButton.icon(
                key: const Key('addBio'),
                onPressed: onEdit,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                  textStyle: const TextStyle(
                      fontFamily: huntrFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add a bio'),
              )
            else
              Text(bio,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 13.5,
                      height: 1.4,
                      shadows: _textShadow)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: HuntrColors.accentGradient,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: FilledButton.icon(
                    key: const Key('editProfile'),
                    onPressed: onEdit,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.black,
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      iconSize: 17,
                      textStyle: const TextStyle(
                          fontFamily: huntrFontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w800),
                    ),
                    icon: const Icon(Icons.edit),
                    label: const Text('Edit profile',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('viewMyProfile'),
                  onPressed: onPreview,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: HuntrColors.night.withValues(alpha: 0.7),
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    iconSize: 17,
                    side:
                        BorderSide(color: Colors.white.withValues(alpha: 0.22)),
                    textStyle: const TextStyle(
                        fontFamily: huntrFontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Preview',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ]),
          ],
        ),
      ),
    ]);
  }
}

/// A name on one line, shortened with "…" when it doesn't fit, and only as
/// wide as what's shown (so what follows sits right after it; a Text with
/// an ellipsis takes all the room it's given).
class _ShortName extends StatelessWidget {
  const _ShortName(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1);
      bool fits(String text) {
        painter
          ..text =
              TextSpan(text: text, style: DefaultTextStyle.of(context).style)
          ..layout();
        return painter.width <= box.maxWidth;
      }

      var shown = name;
      if (!fits(name)) {
        // the most characters that fit with the "…"
        final chars = name.characters.toList();
        String cut(int n) => '${chars.take(n).join().trimRight()}…';
        var low = 0, high = chars.length - 1;
        while (low < high) {
          final mid = (low + high + 1) ~/ 2;
          if (fits(cut(mid))) {
            low = mid;
          } else {
            high = mid - 1;
          }
        }
        shown = cut(low);
      }
      painter.dispose();
      return Text(shown, maxLines: 1, softWrap: false);
    });
  }
}

/// My photos small, under the big one: tap one to show it, + to add one.
class _PhotoRow extends StatelessWidget {
  const _PhotoRow({
    required this.photos,
    required this.canAdd,
    required this.selected,
    required this.onOpen,
    required this.onAdd,
  });

  final List<ProfilePhoto> photos;
  final bool canAdd;
  final int selected;
  final ValueChanged<int> onOpen;
  final VoidCallback onAdd;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final count = photos.length + (canAdd ? 1 : 0);
    return LayoutBuilder(builder: (context, box) {
      final columns = count > 5 ? count : 5;
      final width = (box.maxWidth - _gap * (columns - 1)) / columns;
      final size = Size(width, width / 0.85);
      return Row(children: [
        for (final (i, photo) in photos.indexed) ...[
          if (i > 0) const SizedBox(width: _gap),
          SizedBox.fromSize(
            size: size,
            child: Material(
              color: HuntrColors.surfaceHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: i == selected
                    ? BorderSide(color: HuntrColors.orange, width: 2)
                    : const BorderSide(color: HuntrColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('mePhoto-${photo.id}'),
                onTap: () => onOpen(i),
                child: CachedPhotoImage(photo),
              ),
            ),
          ),
        ],
        if (canAdd) ...[
          if (photos.isNotEmpty) const SizedBox(width: _gap),
          SizedBox.fromSize(
            size: size,
            child: Tooltip(
              message: 'Add a photo',
              child: Material(
                color: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0xFF4A4B55), width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('meAddPhoto'),
                  onTap: onAdd,
                  child: Icon(Icons.add_rounded, color: HuntrColors.orange),
                ),
              ),
            ),
          ),
        ],
      ]);
    });
  }
}
