import 'market_repository.dart';
import 'market_snapshot.dart';
import 'server_clock.dart';

/// What the app shell needs from the data layer; lets tests fake it.
abstract interface class MarketSource {
  Future<MarketSnapshot?> loadCached();
  Future<RefreshResult> refresh();
  ServerClock get clock;
}
