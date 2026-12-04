import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

import '../quran_models.dart';
import 'mushaf_hit_tester.dart';
import 'mushaf_theme.dart';

/// Immutable state of the Mushaf Audio-Page Follow Machine
/// (Architecture Guide §4.3).
@immutable
class MushafFollowState {
  const MushafFollowState({
    this.isReadAlongActive = false,
    this.isPlaying = false,
    this.isFollowingReciter = true,
    this.activeAyah,
    this.activePage,
    this.activeSuraName = '',
    required this.visiblePage,
  });

  final bool isReadAlongActive;
  final bool isPlaying;
  final bool isFollowingReciter;
  final AyahKey? activeAyah;
  final int? activePage;
  final String activeSuraName;
  final int visiblePage;

  /// Shows the non-intrusive "Return to Reciter" pill whenever audio is active
  /// on a different page AND the user manually browsed away (`!isFollowingReciter`).
  bool get showReturnToReciterPill =>
      isReadAlongActive &&
      activePage != null &&
      activePage != visiblePage &&
      !isFollowingReciter;

  MushafFollowState copyWith({
    bool? isReadAlongActive,
    bool? isPlaying,
    bool? isFollowingReciter,
    AyahKey? activeAyah,
    bool clearActiveAyah = false,
    int? activePage,
    bool clearActivePage = false,
    String? activeSuraName,
    int? visiblePage,
  }) {
    return MushafFollowState(
      isReadAlongActive: isReadAlongActive ?? this.isReadAlongActive,
      isPlaying: isPlaying ?? this.isPlaying,
      isFollowingReciter: isFollowingReciter ?? this.isFollowingReciter,
      activeAyah: clearActiveAyah ? null : (activeAyah ?? this.activeAyah),
      activePage: clearActivePage ? null : (activePage ?? this.activePage),
      activeSuraName: activeSuraName ?? this.activeSuraName,
      visiblePage: visiblePage ?? this.visiblePage,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MushafFollowState &&
        other.isReadAlongActive == isReadAlongActive &&
        other.isPlaying == isPlaying &&
        other.isFollowingReciter == isFollowingReciter &&
        other.activeAyah == activeAyah &&
        other.activePage == activePage &&
        other.activeSuraName == activeSuraName &&
        other.visiblePage == visiblePage;
  }

  @override
  int get hashCode => Object.hash(
        isReadAlongActive,
        isPlaying,
        isFollowingReciter,
        activeAyah,
        activePage,
        activeSuraName,
        visiblePage,
      );
}

/// Coordinates real-time audio read-along synchronization with the 604-page
/// Mushaf [PageView] without hijacking manual user scrolling
/// (Architecture Guide §4.3).
class MushafPlaybackCoordinator extends ValueNotifier<MushafFollowState> {
  MushafPlaybackCoordinator({
    required int initialVisiblePage,
    this.onAutoTurnToPage,
  }) : super(MushafFollowState(visiblePage: initialVisiblePage.clamp(1, 604)));

  /// Callback invoked (`350ms Curves.easeOutCubic`) ONLY when
  /// `isFollowingReciter == true` and playback crosses onto a new page.
  final ValueChanged<int>? onAutoTurnToPage;

  int? _programmaticTargetPage;

  /// Processes a new audio state update (called only when mode/playing/ayah/page
  /// changes — never on raw 30–50ms position ticks).
  void onAudioStateChanged({
    required bool isReadAlongActive,
    required bool isPlaying,
    required AyahKey? activeAyah,
    required int? activePage,
    String activeSuraName = '',
  }) {
    final prev = value;

    if (!isReadAlongActive) {
      _programmaticTargetPage = null;
      value = prev.copyWith(
        isReadAlongActive: false,
        isPlaying: false,
        isFollowingReciter: true,
        clearActiveAyah: true,
        clearActivePage: true,
        activeSuraName: '',
      );
      return;
    }

    // Re-enable following automatically whenever a fresh read-along session starts.
    final startedFreshSession = !prev.isReadAlongActive && isReadAlongActive;
    final nextFollowing = startedFreshSession ? true : prev.isFollowingReciter;
    final clampedTargetPage = activePage?.clamp(1, 604);

    value = prev.copyWith(
      isReadAlongActive: true,
      isPlaying: isPlaying,
      isFollowingReciter: nextFollowing,
      activeAyah: activeAyah,
      clearActiveAyah: activeAyah == null,
      activePage: clampedTargetPage,
      clearActivePage: clampedTargetPage == null,
      activeSuraName: activeSuraName,
    );

    if (isPlaying &&
        nextFollowing &&
        clampedTargetPage != null &&
        clampedTargetPage != value.visiblePage) {
      _programmaticTargetPage = clampedTargetPage;
      onAutoTurnToPage?.call(clampedTargetPage);
    }
  }

  /// Detects genuine user-initiated finger drags on the [PageView] via
  /// [UserScrollNotification] and pauses auto-page-turning instead of yanking
  /// the user back mid-browse.
  bool handleScrollNotification(ScrollNotification notification) {
    if (notification is UserScrollNotification &&
        notification.direction != ScrollDirection.idle &&
        value.isReadAlongActive) {
      _programmaticTargetPage = null;
      if (value.isFollowingReciter) {
        value = value.copyWith(isFollowingReciter: false);
      }
    }
    return false;
  }

  /// Updates the currently visible Mushaf page (`1..604`).
  void onVisiblePageChanged(int pageNumber) {
    final safe = pageNumber.clamp(1, 604);
    final prev = value;

    final isProgrammaticArrival = _programmaticTargetPage == safe;
    if (isProgrammaticArrival) {
      _programmaticTargetPage = null;
    }

    // If the user manually swiped back onto the reciter's active page, silently
    // re-engage follow mode so subsequent page turns resume naturally!
    final reengagedByLandingOnActivePage =
        prev.isReadAlongActive && prev.activePage == safe;

    final nextFollowing = isProgrammaticArrival || reengagedByLandingOnActivePage
        ? true
        : prev.isFollowingReciter;

    value = prev.copyWith(
      visiblePage: safe,
      isFollowingReciter: nextFollowing,
    );
  }

  /// Invoked when the user taps the floating "Return to Reciter" pill.
  void resumeFollowingReciter() {
    final target = value.activePage;
    value = value.copyWith(isFollowingReciter: true);
    if (target != null && target != value.visiblePage) {
      _programmaticTargetPage = target;
      onAutoTurnToPage?.call(target);
    }
  }
}

/// Non-intrusive floating pill displayed when the user manually browses away
/// from the reciter's active page during read-along playback.
class MushafReturnToReciterPill extends StatelessWidget {
  const MushafReturnToReciterPill({
    super.key,
    required this.coordinator,
    required this.theme,
  });

  final ValueListenable<MushafFollowState> coordinator;
  final MushafThemeData theme;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MushafFollowState>(
      valueListenable: coordinator,
      builder: (context, state, _) {
        if (!state.showReturnToReciterPill || state.activePage == null) {
          return const SizedBox.shrink();
        }
        final pageText = toArabicDigits(state.activePage!);
        final ayahSuffix = state.activeAyah != null
            ? ' · آية ${toArabicDigits(state.activeAyah!.ayah)}'
            : '';

        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              if (coordinator is MushafPlaybackCoordinator) {
                (coordinator as MushafPlaybackCoordinator)
                    .resumeFollowingReciter();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: theme.chromeBg.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: theme.chromeAccent.withValues(alpha: 0.65),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.graphic_eq_rounded,
                    size: 16,
                    color: theme.chromeAccent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'العودة إلى القارئ (صـ $pageText$ayahSuffix)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: theme.chromeFg,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_back_rounded,
                    size: 15,
                    color: theme.chromeAccent,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
