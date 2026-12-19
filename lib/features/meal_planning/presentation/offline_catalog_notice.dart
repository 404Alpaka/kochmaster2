part of 'planning_page.dart';

class _OfflineCatalogNotice extends StatefulWidget {
  const _OfflineCatalogNotice({required this.repository});
  final CachedRecipeRepository repository;

  @override
  State<_OfflineCatalogNotice> createState() => _OfflineCatalogNoticeState();
}

class _OfflineCatalogNoticeState extends State<_OfflineCatalogNotice>
    with WidgetsBindingObserver {
  Timer? retry;
  int delaySeconds = 10;
  bool refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    scheduleRetry();
  }

  void scheduleRetry() {
    retry?.cancel();
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        widget.repository.snapshot.value?.offline != true) {
      return;
    }
    retry = Timer(Duration(seconds: delaySeconds), refresh);
    delaySeconds = (delaySeconds * 2).clamp(10, 120).toInt();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    retry?.cancel();
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  Future<void> refresh() async {
    if (!mounted || refreshing || widget.repository.snapshot.value?.offline != true) {
      return;
    }
    retry?.cancel();
    setState(() => refreshing = true);
    try {
      await widget.repository.refresh();
    } catch (_) {
      // Keep the last usable catalog until a refresh succeeds.
    } finally {
      if (mounted) {
        setState(() => refreshing = false);
        scheduleRetry();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    retry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      bottom: false,
      minimum: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Tooltip(
        message: 'Gespeicherte Rezepte werden angezeigt. Bilder können fehlen. Zum Aktualisieren antippen.',
        child: TextButton.icon(
          onPressed: refreshing ? null : refresh,
          style: TextButton.styleFrom(
            backgroundColor: colors.surfaceContainerHigh,
            foregroundColor: colors.onSurfaceVariant,
            minimumSize: const Size(44, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          ),
          icon: refreshing
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_off_outlined, size: 18),
          label: Text(
            refreshing ? 'Rezepte werden aktualisiert …' : 'Rezepte offline · Aktualisieren',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ),
    );
  }
}
