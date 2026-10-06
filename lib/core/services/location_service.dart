import 'package:geolocator/geolocator.dart';

import '../../shared/models/panchang_model.dart';
import '../constants/firestore_paths.dart';
import '../helpers/logger.dart';
import 'local_storage_service.dart';

/// How the calendar found out where the user is.
enum LocationSource {
  /// A fresh fix from the device.
  device,

  /// The last fix this install got, replayed from storage. Still the user's
  /// real location — just not re-acquired this session.
  remembered,

  /// Nobody asked yet. The calendar is running on the default.
  notRequested,

  /// The user said no. A permanent answer until they change it in Settings.
  denied,

  /// Location services are switched off device-wide.
  servicesDisabled,
}

/// The answer to "where should tithis be computed for", with its provenance.
class LocatedPlace {
  const LocatedPlace(this.place, this.source);

  final PanchangPlace place;
  final LocationSource source;

  /// True when the calendar is running on [PanchangPlace.ahmedabad] rather than
  /// on the user's own coordinates.
  bool get isFallback => !place.isPreciseLocation;
}

/// Device location for the panchang, and nothing else.
///
/// ## Why this exists rather than calling Geolocator inline
///
/// Three behaviours the calendar depends on are all about *not* asking:
///
/// 1. **A remembered fix is returned instantly.** The last known coordinates
///    are kept in preferences, so opening the calendar draws the right month
///    immediately instead of after a GPS acquisition. A fresh fix, when one
///    arrives, only matters if it moved the user far enough to change sunrise.
/// 2. **A denial is not retried.** Asking again on every open is how an app
///    gets its permission permanently revoked by an irritated user. Once the
///    answer is no, the calendar runs on the default and offers a button.
/// 3. **Failure is never fatal.** Every path here returns a usable place. There
///    is no code path where the calendar has no coordinates, because a calendar
///    that shows nothing until a permission dialog is answered is worse than
///    one that shows Ahmedabad's tithis with a label saying so.
class LocationService {
  LocationService._();

  static LocationService? _instance;
  static LocationService get instance => _instance ??= LocationService._();

  LocalStorageService get _storage => LocalStorageService.instance;

  /// The best place available without asking the user anything.
  ///
  /// Never prompts, never touches the GPS. Safe to call during a build.
  LocatedPlace remembered() {
    final Map<String, dynamic>? saved =
        _storage.get(HiveBoxes.preferences, PrefKeys.panchangPlace);

    if (saved != null) {
      try {
        final PanchangPlace place = PanchangPlace.fromJson(saved);
        if (place.isPreciseLocation) {
          return LocatedPlace(place, LocationSource.remembered);
        }
      } on Object catch (error) {
        Log.w('Stored panchang place unreadable — ignoring ($error)');
      }
    }

    final bool refused = _storage.getBool(PrefKeys.panchangLocationRefused);
    return LocatedPlace(
      PanchangPlace.ahmedabad,
      refused ? LocationSource.denied : LocationSource.notRequested,
    );
  }

  /// Acquires the device's position, prompting for permission if it has not
  /// been decided.
  ///
  /// [force] re-asks even after a previous denial — used only by the explicit
  /// "use my location" button, never on open. On Android a permanent denial
  /// cannot be re-prompted from inside the app at all, so that path returns
  /// [LocationSource.denied] and the UI sends the user to system settings.
  Future<LocatedPlace> resolve({bool force = false}) async {
    final LocatedPlace fallback = remembered();

    if (!force && fallback.source == LocationSource.denied) return fallback;

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocatedPlace(fallback.place, LocationSource.servicesDisabled);
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        await _storage.setBool(PrefKeys.panchangLocationRefused, value: true);
        return LocatedPlace(fallback.place, LocationSource.denied);
      }

      await _storage.setBool(PrefKeys.panchangLocationRefused, value: false);

      // `lowest` accuracy on purpose. Sunrise shifts by about four minutes per
      // degree of longitude — roughly 25 km before a tithi at sunrise could
      // plausibly change — so a coarse network fix is as correct as a GPS one
      // here, and it returns in a second instead of thirty while the phone
      // hunts for satellites indoors.
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.lowest,
          timeLimit: Duration(seconds: 20),
        ),
      );

      final PanchangPlace place = PanchangPlace(
        latitude: position.latitude,
        longitude: position.longitude,
        label: 'Your location',
        isPreciseLocation: true,
      );

      await _storage.put(HiveBoxes.preferences, PrefKeys.panchangPlace, place.toJson());
      return LocatedPlace(place, LocationSource.device);
    } on Object catch (error, stack) {
      // A timeout, a platform channel failure, a device with no location
      // hardware. None of these should cost the user their calendar, and none
      // of them is a denial — so the refusal flag is deliberately left alone
      // and the next open will try again.
      Log.w('Location lookup failed — using ${fallback.place.label} ($error)');
      Log.d('$stack');
      return fallback;
    }
  }

  /// Acquires a position **only if permission has already been granted**.
  ///
  /// Never shows a dialog. This is what runs on open, and the distinction from
  /// [resolve] is the whole point: the calendar button sits on the Home screen,
  /// so anything it transitively triggers runs on first launch. Calling
  /// [resolve] there would put a location prompt in front of a user who has
  /// opened a scripture app and not yet asked for a calendar — the single
  /// fastest way to have the permission denied forever.
  ///
  /// The prompt belongs to [resolve], which is reached only from the explicit
  /// "use my location" button on the calendar.
  Future<LocatedPlace> resolveIfAlreadyGranted() async {
    final LocatedPlace fallback = remembered();

    try {
      final LocationPermission permission = await Geolocator.checkPermission();
      final bool granted = permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
      if (!granted) return fallback;

      if (!await Geolocator.isLocationServiceEnabled()) {
        return LocatedPlace(fallback.place, LocationSource.servicesDisabled);
      }
      return resolve();
    } on Object catch (error) {
      Log.w('Silent location check failed — using ${fallback.place.label} ($error)');
      return fallback;
    }
  }

  /// Opens the OS location settings, for a permanent denial that cannot be
  /// re-prompted in-app.
  Future<void> openSettings() => Geolocator.openAppSettings();

  /// Forgets the stored fix and the refusal flag. Used by the "use Ahmedabad
  /// instead" action.
  Future<void> clear() async {
    await _storage.delete(HiveBoxes.preferences, PrefKeys.panchangPlace);
    await _storage.setBool(PrefKeys.panchangLocationRefused, value: false);
  }
}
