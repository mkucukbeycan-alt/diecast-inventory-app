// Update dialogs: "Version X is ready", download progress, token entry.
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../update.dart';

class UpdateUi {
  /// Checks quietly at start-up and offers the update with a snackbar.
  static Future<void> quietCheck(BuildContext context, Store st) async {
    try {
      final u = await checkForUpdate(st.ghToken);
      if (u == null || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          content: Text('Version ${u.version} is available.'),
          action: SnackBarAction(
            label: 'UPDATE',
            onPressed: () => install(context, st, u),
          ),
        ),
      );
    } catch (_) {
      // Quiet: More → Check for updates shows the reason.
    }
  }

  /// The "Check for updates" button.
  static Future<void> check(BuildContext context, Store st) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final u = await checkForUpdate(st.ghToken);
      if (!context.mounted) return;
      if (u == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('You have the latest version.')),
        );
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Version ${u.version} is ready'),
          content: const Text(
            'Download and install it now? Your data stays as it is.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Install'),
            ),
          ],
        ),
      );
      if (ok == true && context.mounted) await install(context, st, u);
    } catch (e) {
      if (!context.mounted) return;
      await showDialog(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Could not check for updates'),
          content: Text('$e'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  static Future<void> install(
    BuildContext context,
    Store st,
    AppUpdate u,
  ) async {
    final progress = ValueNotifier<double>(0);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text('Downloading ${u.version}'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, _) =>
              LinearProgressIndicator(value: v > 0 ? v : null),
        ),
      ),
    );
    String? err;
    try {
      await installUpdate(u, st.ghToken, (v) => progress.value = v);
    } catch (e) {
      err = '$e';
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), duration: const Duration(seconds: 8)),
      );
    }
  }

  static Future<void> editToken(BuildContext context, Store st) async {
    final c = TextEditingController(text: st.ghToken);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Update token'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Only needed while the GitHub repository is private. Create a fine-grained token at '
              'github.com/settings/tokens with read-only access to Contents of diecast-inventory-app, '
              'and paste it here. It is stored only in your own Firebase data.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              autocorrect: false,
              decoration: const InputDecoration(hintText: 'github_pat_…'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (v != null) await st.saveGhToken(v);
  }
}
