import 'package:kochmaster/features/households/data/household_live_source.dart';

/// Existing workflow tests control HTTP responses without opening real sockets.
/// Live event delivery is exercised with a controllable source in its own suite.
class PassiveHouseholdLiveSource implements HouseholdLiveSource {
  @override
  void start(Set<String> households, String user, void Function() onChange) {}

  @override
  Future<void> dispose() async {}
}
