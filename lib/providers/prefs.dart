import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Riverpod [Notifier] that subscribes to the singleton [Prefs]
/// [ChangeNotifier] without disposing the singleton when a [ProviderContainer]
/// is torn down.
class PrefsNotifier extends Notifier<Prefs> {
  @override
  Prefs build() {
    final prefs = Prefs();
    void onPrefsChanged() {
      state = prefs;
    }

    prefs.addListener(onPrefsChanged);
    ref.onDispose(() => prefs.removeListener(onPrefsChanged));
    return prefs;
  }

  @override
  bool updateShouldNotify(Prefs previous, Prefs next) => true;
}

/// Riverpod provider exposing the singleton [Prefs] with reactive rebuilds.
final prefsProvider = NotifierProvider<PrefsNotifier, Prefs>(PrefsNotifier.new);
