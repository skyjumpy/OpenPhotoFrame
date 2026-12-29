import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import 'settings_controls.dart';

/// Shown while the user looks through the photos that arrived last. At the
/// bottom, because the heads that must not be cut off are at the top.
class PhotoReviewBar extends StatelessWidget {
  const PhotoReviewBar({
    super.key,
    required this.arrival,
    required this.isLast,
    required this.canMove,
    required this.onDone,
  });

  /// When the photo on screen arrived, if that is known.
  final DateTime? arrival;

  /// True if no other photo comes after this one.
  final bool isLast;

  /// True if a photo on screen can be moved up and down.
  final bool canMove;

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final s = SettingsScale.factorFor(MediaQuery.sizeOf(context));
    final arrival = this.arrival;
    final locale = Localizations.localeOf(context).toString();
    return SettingsScale(
      scale: s,
      child: Theme(
        data: settingsTheme(),
        child: SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.all(32 * s),
              child: Material(
                color: SettingsColors.panel.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(24 * s),
                child: Padding(
                  padding: EdgeInsets.all(20 * s),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (arrival != null)
                              Text(
                                l10n.reviewArrived(
                                  DateFormat.yMMMd(locale)
                                      .add_Hm()
                                      .format(arrival),
                                ),
                                style: TextStyle(fontSize: 26 * s),
                              ),
                            SettingsHint(
                              [
                                isLast
                                    ? l10n.reviewLastPhoto
                                    : l10n.reviewSwipeSideways,
                                if (canMove) l10n.reviewSwipeUpDown,
                              ].join('\n'),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 32 * s),
                      SettingsButton(
                        label: l10n.reviewDone,
                        selected: true,
                        onPressed: onDone,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
