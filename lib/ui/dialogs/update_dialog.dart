import 'package:flutter/material.dart';

import '../../infrastructure/services/update_service.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/settings_controls.dart';

/// Offers to install [info] and follows the installation. [canSkip] adds a
/// button that stops the app from offering this version by itself.
Future<void> showUpdateDialog(
  BuildContext context,
  UpdateInfo info,
  UpdateService service, {
  bool canSkip = false,
}) async {
  service.clearProblem();
  final rooted = await service.native.hasRoot();
  if (!context.mounted) return;
  await _showUpdatePanel<void>(
    context,
    (_) => _UpdatePanel(
      info: info,
      service: service,
      canSkip: canSkip,
      rooted: rooted,
    ),
  );
}

/// Lets the user pick one of the test versions. Returns null if none was
/// picked.
Future<UpdateInfo?> pickTestVersion(
  BuildContext context,
  List<UpdateInfo> tests,
) => _showUpdatePanel<UpdateInfo>(context, (_) => _TestVersionsPanel(tests));

Future<T?> _showUpdatePanel<T>(BuildContext context, WidgetBuilder builder) {
  return showDialog<T>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      final s = SettingsScale.factorFor(MediaQuery.sizeOf(context));
      return SettingsScale(
        scale: s,
        child: Theme(
          data: settingsTheme(),
          child: Dialog(
            insetPadding: EdgeInsets.all(40 * s),
            backgroundColor: SettingsColors.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(32 * s),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 1000 * s),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(40 * s),
                child: Builder(builder: builder),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PanelContent extends StatelessWidget {
  const _PanelContent({
    required this.title,
    required this.children,
    required this.buttons,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final s = SettingsScale.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24 * s,
      children: [
        Text(title, style: TextStyle(fontSize: 36 * s, height: 1.2)),
        ...children,
        if (buttons.isNotEmpty)
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 16 * s,
            runSpacing: 16 * s,
            children: buttons,
          ),
      ],
    );
  }
}

class _TestVersionsPanel extends StatelessWidget {
  const _TestVersionsPanel(this.tests);

  final List<UpdateInfo> tests;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _PanelContent(
      title: l10n.testVersions,
      buttons: [
        SettingsButton(
          label: l10n.updateClose,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      children: [
        SettingsHint(l10n.testVersionsExplanation),
        SettingsPanel(
          children: [
            for (final test in tests)
              SettingsRow(
                title: test.testTitle!,
                subtitle: l10n.versionLabel(test.version.name),
                control: SettingsButton(
                  label: l10n.testVersionChoose,
                  onPressed: () => Navigator.of(context).pop(test),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _UpdatePanel extends StatelessWidget {
  const _UpdatePanel({
    required this.info,
    required this.service,
    required this.canSkip,
    required this.rooted,
  });

  final UpdateInfo info;
  final UpdateService service;
  final bool canSkip;
  final bool rooted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final s = SettingsScale.of(context);
        final phase = service.phase;
        final problem = service.problem;
        final idle = phase == UpdatePhase.idle;
        final waiting = phase == UpdatePhase.waitingForAndroid;
        // Root only helps if Android's own installer is the obstacle
        final offerRoot =
            rooted &&
            (waiting ||
                idle &&
                    (problem == UpdateProblem.install ||
                        problem == UpdateProblem.cancelled));
        final details = service.problemDetails;

        final panel = _PanelContent(
          title: info.isTest ? info.testTitle! : l10n.updateAvailableTitle,
          buttons: [
            if (idle && canSkip)
              SettingsButton(
                label: l10n.updateSkip,
                onPressed: () async {
                  await service.skip(info);
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            if (idle || waiting)
              SettingsButton(
                label: idle ? l10n.updateClose : l10n.cancel,
                onPressed: () {
                  service.cancelWaiting();
                  Navigator.of(context).pop();
                },
              ),
            if (offerRoot)
              SettingsButton(
                label: l10n.updateInstallAsRoot,
                onPressed: () => service.downloadAndInstall(info, asRoot: true),
              ),
            if (idle)
              SettingsButton(
                label: problem == null
                    ? l10n.updateDownloadInstall
                    : l10n.updateTryAgain,
                selected: true,
                onPressed: () => service.downloadAndInstall(info),
              ),
          ],
          children: [
            Text(
              switch (phase) {
                UpdatePhase.idle =>
                  problem == null
                      ? l10n.updateAvailableMessage(info.version.name)
                      : _describe(l10n, problem),
                UpdatePhase.downloading => l10n.updateDownloading,
                UpdatePhase.checking => l10n.updateChecking,
                UpdatePhase.waitingForAndroid => l10n.updateWaitingForAndroid,
                UpdatePhase.installing => l10n.updateInstalling,
              },
              style: TextStyle(fontSize: 26 * s, height: 1.3),
            ),
            if (idle && problem == null) SettingsHint(l10n.updateRestartNote),
            if (idle && problem == UpdateProblem.install && details != null)
              SettingsHint(details),
            if (offerRoot) SettingsHint(l10n.updateRootNote),
            if (!idle && !waiting)
              LinearProgressIndicator(
                value: phase == UpdatePhase.downloading
                    ? service.downloadProgress
                    : null,
                minHeight: 8 * s,
              ),
          ],
        );
        // The back button must not hide a running installation
        return PopScope(canPop: idle, child: panel);
      },
    );
  }

  String _describe(AppLocalizations l10n, UpdateProblem problem) =>
      switch (problem) {
        UpdateProblem.download => l10n.updateProblemDownload,
        UpdateProblem.damaged => l10n.updateProblemDamaged,
        UpdateProblem.wrongApp => l10n.updateProblemWrongApp,
        UpdateProblem.wrongSignature => l10n.updateProblemWrongSignature,
        UpdateProblem.notNewer => l10n.updateProblemNotNewer,
        UpdateProblem.cancelled => l10n.updateProblemCancelled,
        UpdateProblem.install => l10n.updateProblemInstall,
        UpdateProblem.refused => l10n.updateProblemRefused,
      };
}
