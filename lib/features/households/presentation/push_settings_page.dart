import 'package:material_ui/material_ui.dart';
import 'package:supabase/supabase.dart';

import '../../../core/web_push.dart';
import '../../../core/config/app_config.dart';

class PushSettingsPage extends StatefulWidget {
  const PushSettingsPage({super.key, required this.client});
  final SupabaseClient client;
  @override
  State<PushSettingsPage> createState() => _PushSettingsPageState();
}

class _PushSettingsPageState extends State<PushSettingsPage> {
  bool plan = true, catalog = true, quiet = true, busy = false;
  int start = 22, end = 7;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!browserPushSupported || browserPushDevice.isEmpty) return;
    setState(() => busy = true);
    try {
      final row = await widget.client
          .from('household_push_subscriptions')
          .select('plan,catalog,quiet_start,quiet_end')
          .eq('device', browserPushDevice)
          .eq('user_id', widget.client.auth.currentUser!.id)
          .maybeSingle();
      if (row != null && mounted) {
        setState(() {
          plan = row['plan'] as bool;
          catalog = row['catalog'] as bool;
          quiet = row['quiet_start'] != null;
          start = (row['quiet_start'] as int?) ?? 22;
          end = (row['quiet_end'] as int?) ?? 7;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Push-Einstellungen konnten nicht geladen werden.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final info = await subscribeBrowserPush();
      await widget.client.rpc(
        'register_household_push',
        params: {
          'p_device': info['device'],
          'p_subscription': info['subscription'],
          'p_timezone': info['timezone'],
          'p_plan': plan,
          'p_catalog': catalog,
          'p_quiet_start': quiet ? start : null,
          'p_quiet_end': quiet ? end : null,
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Push für dieses Gerät gespeichert.')),
        );
      }
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = 'Push konnte nicht eingerichtet werden. Bitte Gerätefreigabe und serverseitige Einrichtung prüfen.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> disable() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // Revoke the endpoint at the browser even if the server is unreachable.
      if (browserPushDevice.isNotEmpty) {
        try {
          await widget.client
              .from('household_push_subscriptions')
              .delete()
              .eq('device', browserPushDevice)
              .eq('user_id', widget.client.auth.currentUser!.id);
        } catch (_) {
          /* Browser revocation still prevents further delivery. */
        }
      }
      await unsubscribeBrowserPush();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Push auf diesem Gerät deaktiviert.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Push-Benachrichtigungen')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (!AppConfig.householdPushEnabled)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
              'Push ist für die Veröffentlichung vorbereitet. Vor der Aktivierung müssen Serverversand und öffentliche App-Adresse eingerichtet werden.',
            ),
          ),
        const Text(
          'Haushaltsänderungen auch bei geschlossener Web-App empfangen. Die Freigabe gilt für dieses Gerät und dieses Konto.',
        ),
        if (!browserPushSupported)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Dieser Browser oder diese App-Version unterstützt den Web-Push-Empfang nicht. Haushaltsmeldungen bleiben im Postfach verfügbar.',
            ),
          ),
        SwitchListTile(
          title: const Text('Wochenplan geändert'),
          value: plan,
          onChanged: busy ? null : (value) => setState(() => plan = value),
        ),
        SwitchListTile(
          title: const Text('Verwendetes Katalogrezept geändert'),
          value: catalog,
          onChanged: busy ? null : (value) => setState(() => catalog = value),
        ),
        SwitchListTile(
          title: const Text('Ruhezeiten'),
          value: quiet,
          onChanged: busy ? null : (value) => setState(() => quiet = value),
        ),
        if (quiet) ...[
          DropdownButtonFormField<int>(
            borderRadius: BorderRadius.circular(18),
            key: ValueKey('quiet-start-$start'),
            initialValue: start,
            decoration: const InputDecoration(labelText: 'Ruhe ab'),
            items: [
              for (var hour = 0; hour < 24; hour++)
                DropdownMenuItem(
                  value: hour,
                  child: Text('${hour.toString().padLeft(2, '0')}:00'),
                ),
            ],
            onChanged: busy ? null : (value) => setState(() => start = value!),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            borderRadius: BorderRadius.circular(18),
            key: ValueKey('quiet-end-$end'),
            initialValue: end,
            decoration: const InputDecoration(labelText: 'Ruhe bis'),
            items: [
              for (var hour = 0; hour < 24; hour++)
                DropdownMenuItem(
                  value: hour,
                  child: Text('${hour.toString().padLeft(2, '0')}:00'),
                ),
            ],
            onChanged: busy ? null : (value) => setState(() => end = value!),
          ),
        ],
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed:
              busy || !browserPushSupported || !AppConfig.householdPushEnabled
              ? null
              : save,
          child: const Text('Auf diesem Gerät aktivieren'),
        ),
        TextButton(
          onPressed: busy ? null : disable,
          child: const Text('Auf diesem Gerät deaktivieren'),
        ),
      ],
    ),
  );
}
