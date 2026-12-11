import 'package:material_ui/material_ui.dart';

import '../../../core/local_store.dart';
import '../../../core/household_device_notices.dart';

import '../data/household_live_source.dart';
import 'push_settings_page.dart';

class HouseholdNoticesPage extends StatefulWidget {
  const HouseholdNoticesPage({
    super.key,
    required this.repository,
    required this.initial,
    this.initialError,
    required this.deviceNoticeKey,
  });
  final HouseholdNoticeRepository repository;
  final List<HouseholdNotice> initial;
  final String? initialError;
  final String deviceNoticeKey;
  @override
  State<HouseholdNoticesPage> createState() => _HouseholdNoticesPageState();
}

class _HouseholdNoticesPageState extends State<HouseholdNoticesPage> {
  late List<HouseholdNotice> notices = widget.initial;
  late String? error = widget.initialError;
  bool busy = false;
  late bool deviceNotices =
      LocalStore.instance.read(widget.deviceNoticeKey) == '1';
  int limit = 100;
  Future<void> load({bool markAll = false}) async {
    setState(() => busy = true);
    try {
      if (markAll) await widget.repository.markRead();
      final result = await widget.repository.load(limit: limit);
      if (mounted) {
        setState(() {
          notices = result;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Meldungen konnten nicht aktualisiert werden. Bitte erneut versuchen.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Haushaltsmeldungen'),
      actions: [
        IconButton(
          tooltip: 'Meldungen aktualisieren',
          onPressed: busy ? null : load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Änderungen aus deinen Haushalten bleiben hier gespeichert, auch wenn du beim Bearbeiten nicht online warst.',
        ),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Icons.notifications_active_outlined),
          title: const Text('Push bei geschlossener App'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  PushSettingsPage(client: widget.repository.client),
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Gerätehinweise bei geöffneter App'),
          subtitle: const Text(
            'Auf diesem Gerät zusätzlich benachrichtigen. Bei geschlossener App bleiben alle Meldungen im Postfach und erscheinen beim nächsten Öffnen.',
          ),
          value: deviceNotices,
          onChanged: busy
              ? null
              : (enabled) async {
                  setState(() => busy = true);
                  try {
                    final allowed =
                        !enabled ||
                        await HouseholdDeviceNotices.requestPermission();
                    if (!mounted) return;
                    if (allowed) {
                      await LocalStore.instance.write(
                        widget.deviceNoticeKey,
                        enabled ? '1' : null,
                      );
                      if (mounted) setState(() => deviceNotices = enabled);
                    } else {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Gerätehinweise sind nicht freigegeben. Deine Meldungen bleiben im Postfach.',
                          ),
                        ),
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Die Einstellung konnte nicht gespeichert werden. Deine Meldungen bleiben im Postfach.',
                          ),
                        ),
                      );
                    }
                  } finally {
                    if (mounted) setState(() => busy = false);
                  }
                },
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!),
          TextButton(
            onPressed: busy ? null : load,
            child: const Text('Erneut versuchen'),
          ),
        ],
        if (notices.any((n) => !n.read))
          TextButton(
            onPressed: busy ? null : () => load(markAll: true),
            child: const Text('Alle als gelesen markieren'),
          ),
        if (notices.isEmpty && error == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Text('Noch keine Meldungen'),
          ),
        for (final notice in notices)
          Card(
            child: ListTile(
              key: ValueKey('household-notice-${notice.id}'),
              leading: Icon(
                notice.kind == 'catalog_recipe'
                    ? Icons.menu_book_outlined
                    : Icons.calendar_today_outlined,
              ),
              title: Text(
                notice.title,
                style: TextStyle(
                  fontWeight: notice.read ? FontWeight.normal : FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${notice.body}\n${notice.created.toLocal().day}.${notice.created.toLocal().month}.${notice.created.toLocal().year}',
              ),
              trailing: notice.read ? null : const Icon(Icons.circle, size: 9),
              onTap: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      try {
                        await widget.repository.markRead([notice.id]);
                        if (context.mounted) Navigator.pop(context, notice);
                      } catch (_) {
                        if (mounted) {
                          setState(() {
                            busy = false;
                            error = 'Die Meldung konnte noch nicht als gelesen gespeichert werden.';
                          });
                        }
                      }
                    },
            ),
          ),
        if (notices.length >= limit)
          TextButton(
            onPressed: busy
                ? null
                : () {
                    limit += 100;
                    load();
                  },
            child: const Text('Ältere Meldungen laden'),
          ),
      ],
    ),
  );
}
