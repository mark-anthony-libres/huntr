import 'dart:async';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/messaging_state.dart';
import '../theme.dart';
import 'chats/chat_row_frame.dart' show UnreadCountPill;
import 'network_photo.dart';
import 'profile/photo_gallery.dart' show photoCarouselEvery;
import 'roam/roaming.dart';
import 'verified_badge.dart';
import 'avatar.dart';

/// One person in the Explore grid, a rounded card: portrait, status and
/// badges in the top corners; along the bottom what [layout] shows (name,
/// age and distance; just the name; or nothing).
class ProfileTile extends StatelessWidget {
  const ProfileTile(
      {super.key,
      required this.profile,
      required this.onTap,
      this.favorite = false,
      this.layout = ExploreLayout.two});

  final Profile profile;
  final VoidCallback onTap;
  final bool favorite;
  final ExploreLayout layout;

  @override
  Widget build(BuildContext context) {
    // 3 across on a phone: smaller badges and text so nothing overlaps
    return LayoutBuilder(
        builder: (context, box) => _tile(context,
            // the small layouts are compact at any width (a dot, not "Online")
            compact: box.maxWidth < 140 ||
                layout == ExploreLayout.three ||
                layout == ExploreLayout.four));
  }

  Widget _tile(BuildContext context, {required bool compact}) {
    final noName = profile.name.isEmpty;
    final inset = compact ? 7.0 : 12.0;
    // what the bottom says: name and distance, just the name, or nothing
    final showName = layout != ExploreLayout.four;
    final showDistance =
        layout == ExploreLayout.two || layout == ExploreLayout.one;
    final showAge = showDistance || noName;
    // long names (up to 20 characters) a little smaller, and on two lines
    // when they need them, so they show in full
    final long = profile.name.characters.length > 12;
    final nameSize = compact ? (long ? 12.5 : 13.5) : (long ? 16.0 : 18.0);
    // messages from them I haven't read (our direct chat): the tile in the
    // theme's accent, with how many
    final unread = _unreadFrom(context);
    final edge = unread > 0
        ? BorderSide(color: HuntrColors.orange, width: 2)
        : BorderSide(color: Colors.white.withValues(alpha: 0.10));
    return Semantics(
      button: true,
      label:
          '${profile.nameAndAge}, ${profile.roaming != null ? 'roaming' : profile.distanceLabel}${profile.online ? ', online' : ''}${profile.isNew ? ', new' : ''}${unread > 0 ? ', $unread unread' : ''}',
      child: Material(
        color: HuntrColors.surface,
        clipBehavior: Clip.antiAlias,
        // the wall (3 or 4 across): square corners
        shape: layout.wall
            ? Border.fromBorderSide(edge)
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: edge,
              ),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Hero(
                  tag: 'art-${profile.id}',
                  // online (the green dot) with more than one photo: goes
                  // through them; else the main one (or the stand-in picture
                  // up top, clear of the name below)
                  child: profile.online &&
                          profile.photoUrls.length > 1 &&
                          profile.backendId != null &&
                          profile.anonymousAvatar == null
                      ? TilePhotos(
                          key: Key('tilePhotos-${profile.id}'),
                          profile: profile)
                      : ProfileArt(
                          profile: profile,
                          fontSize: 34,
                          alignment: const Alignment(0, -0.45))),
              // keeps the text readable on any photo
              if (showName)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.35, 1],
                      colors: [Colors.transparent, Color(0xF20F1014)],
                    ),
                  ),
                ),

              // ---- top corners: status (and roaming), then badges, in one
              // row: the left ones get only the room the badges leave ----
              Positioned(
                top: inset,
                left: inset,
                right: inset,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        // one line: the tag gets the room left beside the
                        // dot (and the badges), the globe alone when
                        // "Roaming" doesn't fit
                        child: Row(children: [
                          if (profile.online) ...[
                            compact ? const _OnlineMark() : const _OnlinePill(),
                            const SizedBox(width: 4),
                          ]
                          // or the blue dot: active in the last day
                          else if (profile
                              .recentlyActiveAt(DateTime.now())) ...[
                            _ActiveMark(until: profile.activeUntil!),
                            const SizedBox(width: 4),
                          ],
                          // somewhere else, looking around here
                          if (profile.roaming != null)
                            Flexible(child: RoamingTag(small: compact)),
                        ]),
                      ),
                      const SizedBox(width: 4),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        if (unread > 0)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: UnreadCountPill(
                                key: Key('tileUnread-${profile.id}'),
                                count: unread),
                          ),
                        if (favorite)
                          Container(
                            margin: const EdgeInsets.only(right: 4),
                            padding: EdgeInsets.all(compact ? 2 : 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.5),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.star_rounded,
                                size: compact ? 16 : 20,
                                color: HuntrColors.orange),
                          ),
                        // (an unread count says more than NEW: one badge)
                        if (profile.isNew && unread == 0)
                          NewBadge(
                              key: Key('newBadge-${profile.id}'),
                              small: compact),
                      ]),
                    ]),
              ),

              // ---- bottom: who and how far ----
              if (showName)
                Positioned(
                  left: inset,
                  right: inset,
                  bottom: inset,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // "Name, 24" as on profiles: the age stays with the
                      // name's last word (never alone on a line) and the
                      // verified mark stays with whatever comes last
                      _TileName(
                        key: const Key('tileName'),
                        profile: profile,
                        noName: noName,
                        showAge: showAge,
                        nameSize: nameSize,
                        badgeSize: compact ? 13 : 15,
                      ),
                      // roaming: no distance (the tag says it)
                      if (showDistance && profile.roaming == null) ...[
                        const SizedBox(height: 3),
                        Row(children: [
                          Icon(
                              profile.distanceHidden
                                  ? Icons.location_off_outlined
                                  : Icons.near_me_rounded,
                              size: compact ? 12 : 15,
                              color: Colors.white70),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              // "4.30 km" fits a phone's narrow tile ("away" doesn't)
                              compact
                                  ? profile.distanceLabel
                                      .replaceFirst(' away', '')
                                  : profile.distanceLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: compact ? 11 : 13.5,
                                  color: Colors.white70),
                            ),
                          ),
                          // they have a place
                          if (profile.hasPlace) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.home_rounded,
                                key: const Key('tileHasPlace'),
                                semanticLabel: 'Has a place',
                                size: compact ? 13 : 16,
                                color: HuntrColors.orange),
                          ],
                        ]),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Someone's photos on their Explore tile, one after another (a fade every
/// [photoCarouselEvery]), starting a little apart from tile to tile so the
/// grid doesn't change all at once. Only while the tile is built (on
/// screen), Explore is the tab in front and the app is open; not when the
/// device asks for less motion. The next photo is downloaded before it
/// shows (then kept, so going round again costs nothing); one that can't be
/// is left out.
class TilePhotos extends StatefulWidget {
  const TilePhotos({super.key, required this.profile});

  final Profile profile;

  @override
  State<TilePhotos> createState() => _TilePhotosState();
}

class _TilePhotosState extends State<TilePhotos> {
  int _index = 0;
  Timer? _timer;

  /// Photos that couldn't be downloaded: skipped.
  final _broken = <String>{};

  List<String> get _urls => widget.profile.photoUrls;

  @override
  void initState() {
    super.initState();
    // a little apart from tile to tile
    final offset = (widget.profile.id.hashCode % 4) * 900;
    _timer = Timer(Duration(milliseconds: 1500 + offset), () {
      _next();
      _timer = Timer.periodic(photoCarouselEvery, (_) => _next());
    });
  }

  @override
  void didUpdateWidget(TilePhotos old) {
    super.didUpdateWidget(old);
    if (_index >= _urls.length) _index = 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _next() async {
    if (!mounted || _urls.length < 2) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if ((state != null && state != AppLifecycleState.resumed) ||
        !TickerMode.getValuesNotifier(context).value.enabled ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    var next = (_index + 1) % _urls.length;
    while (next != _index && _broken.contains(_urls[next])) {
      next = (next + 1) % _urls.length;
    }
    if (next == _index) return;
    final url = _urls[next];
    var failed = false;
    await precacheImage(
        NetworkImage(url,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback),
        context,
        onError: (_, __) => failed = true);
    if (!mounted || next >= _urls.length || _urls[next] != url) return;
    if (failed) {
      _broken.add(url);
      return;
    }
    setState(() => _index = next);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      // the old photo stays under the new one as it fades in
      layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, if (current != null) current]),
      child: NetworkPhoto(_urls[_index],
          key: ValueKey(_urls[_index]),
          broken: DefaultPortrait(
              alignment: const Alignment(0, -0.45), hue: p.hue)),
    );
  }
}

/// One person as a row (the Detailed layout): photo, name and age, bio, and
/// what they're looking for.
class ProfileRowTile extends StatelessWidget {
  const ProfileRowTile(
      {super.key,
      required this.profile,
      required this.onTap,
      this.favorite = false});

  final Profile profile;
  final VoidCallback onTap;
  final bool favorite;

  @override
  Widget build(BuildContext context) {
    final noName = profile.name.isEmpty;
    return Semantics(
      button: true,
      label:
          '${profile.nameAndAge}, ${profile.roaming != null ? 'roaming' : profile.distanceLabel}${profile.online ? ', online' : ''}${profile.isNew ? ', new' : ''}',
      child: Material(
        color: HuntrColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 112,
              child: Stack(fit: StackFit.expand, children: [
                Hero(
                    tag: 'art-${profile.id}',
                    child: ProfileArt(profile: profile, fontSize: 28)),
                if (profile.online)
                  const Positioned(top: 7, left: 7, child: _OnlineMark())
                else if (profile.recentlyActiveAt(DateTime.now()))
                  Positioned(
                      top: 7,
                      left: 7,
                      child: _ActiveMark(until: profile.activeUntil!)),
                if (profile.roaming != null)
                  const Positioned(
                      left: 6, bottom: 6, child: RoamingTag(small: true)),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text.rich(
                          key: const Key('tileName'),
                          TextSpan(children: [
                            if (!noName)
                              TextSpan(
                                  text: profile.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                            if (!profile.ageHidden)
                              TextSpan(
                                  text: noName
                                      ? '${profile.age}'
                                      : ',\u00A0${profile.age}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            if (profile.verified)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: VerifiedBadge(
                                      size: 15, interactive: false),
                                ),
                              ),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16.5, color: Colors.white),
                        ),
                      ),
                      if (favorite) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.star_rounded,
                            size: 18, color: HuntrColors.orange),
                      ],
                      if (profile.isNew) ...[
                        const SizedBox(width: 6),
                        NewBadge(
                            key: Key('newBadge-${profile.id}'), small: true),
                      ],
                    ]),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(
                        profile.bio.trim().isEmpty
                            ? 'No bio yet.'
                            : profile.bio.trim(),
                        key: const Key('tileBio'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5,
                            height: 1.3,
                            color: profile.bio.trim().isEmpty
                                ? HuntrColors.muted
                                : Colors.white.withValues(alpha: 0.85),
                            fontStyle: profile.bio.trim().isEmpty
                                ? FontStyle.italic
                                : null),
                      ),
                    ),
                    if (profile.lookingFor.isNotEmpty)
                      SizedBox(
                        height: 24,
                        child: ListView(
                          key: const Key('tileLookingFor'),
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            for (final want in profile.lookingFor)
                              Container(
                                margin: const EdgeInsets.only(right: 6),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  color: HuntrColors.orange
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(want.icon,
                                          size: 13, color: HuntrColors.orange),
                                      const SizedBox(width: 4),
                                      Text(want.label,
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: HuntrColors.orange)),
                                    ]),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "● Online" on a dark glass pill, readable on any photo.
class _OnlinePill extends StatelessWidget {
  const _OnlinePill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        OnlineDot(size: 9),
        SizedBox(width: 5),
        Text('Active',
            style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// The blue dot (recently active), on a dark ring like the green one.
class _ActiveMark extends StatelessWidget {
  const _ActiveMark({required this.until});

  final DateTime until;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('activeMark'),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
        child: RecentlyActiveDot(until: until, size: 9),
      );
}

/// Just the green dot, on a dark ring (narrow tiles: no room for "Online").
class _OnlineMark extends StatelessWidget {
  const _OnlineMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('onlineMark'),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        shape: BoxShape.circle,
      ),
      child: const OnlineDot(size: 9),
    );
  }
}

/// Joined in the last week.
class NewBadge extends StatelessWidget {
  const NewBadge({super.key, this.small = false});

  /// On a narrow tile.
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: small ? 6 : 8, vertical: small ? 2 : 3),
      decoration: BoxDecoration(
        color: HuntrColors.active,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
              color: HuntrColors.active.withValues(alpha: 0.45), blurRadius: 8),
        ],
      ),
      child: Text('NEW',
          style: TextStyle(
              color: Colors.white,
              fontSize: small ? 9.5 : 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6)),
    );
  }
}

/// A tile's "Name, 24 ✓". The name's last word, the age and the blue check
/// stay together, so on a narrow tile they wrap as one: the age and the
/// check are never alone on a line.
class _TileName extends StatelessWidget {
  const _TileName(
      {super.key,
      required this.profile,
      required this.noName,
      required this.showAge,
      required this.nameSize,
      required this.badgeSize});

  final Profile profile;
  final bool noName;
  final bool showAge;
  final double nameSize;
  final double badgeSize;

  @override
  Widget build(BuildContext context) {
    final base =
        TextStyle(fontSize: nameSize, height: 1.15, color: Colors.white);
    final nameStyle = base.copyWith(fontWeight: FontWeight.w800);
    final name = noName ? '' : profile.name;
    final cut = name.lastIndexOf(' ') + 1;
    final age = showAge && !profile.ageHidden
        ? (noName ? '${profile.age}' : ', ${profile.age}')
        : '';
    // the last word and the age, kept together
    final tail = [
      if (cut < name.length)
        TextSpan(text: name.substring(cut), style: nameStyle),
      if (age.isNotEmpty)
        TextSpan(
            text: age,
            style: base.copyWith(
                fontSize: noName ? nameSize + 2 : nameSize,
                fontWeight: noName ? FontWeight.w800 : FontWeight.w600)),
    ];
    return Text.rich(
      TextSpan(children: [
        if (cut > 0) TextSpan(text: name.substring(0, cut), style: nameStyle),
        if (!profile.verified)
          ...tail
        else
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text.rich(TextSpan(children: tail),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: base),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: VerifiedBadge(size: badgeSize, interactive: false),
                ),
              ],
            ),
          ),
      ]),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: base,
    );
  }
}

/// How many of [ProfileTile]'s person's messages to me (our direct chat)
/// I haven't read; 0 without chats loaded.
extension on ProfileTile {
  int _unreadFrom(BuildContext context) {
    final id = profile.backendId;
    if (id == null) return 0;
    for (final c in MessagingScope.of(context)?.conversations ?? const []) {
      if (c.other.backendId == id) return c.unreadCount;
    }
    return 0;
  }
}
