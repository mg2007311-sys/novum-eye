import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../device/domain/device_models.dart';
import '../../device/domain/glasses_transport.dart';
import '../../device/presentation/device_controller.dart';
import '../data/media_store.dart';
import '../domain/media_models.dart';
import '../domain/media_repository.dart';

final mediaRepositoryProvider = Provider<MediaRepository>((ref) => FileMediaStore());

/// Bumped once each time an incoming photo or clip has been written to disk.
///
/// The gallery watches this counter instead of being invalidated from inside
/// the intake, so a save that lands while the person is on another screen still
/// refreshes the list the next time it is read.
class MediaRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final mediaRevisionProvider = NotifierProvider<MediaRevision, int>(MediaRevision.new);

/// Saves whatever the glasses send, as it arrives.
///
/// Keeping this out of the screens means a photo is stored even when the person
/// is looking at the assistant, and a failed save is reported once instead of
/// silently dropping the file.
class MediaIntake {
  MediaIntake({
    required GlassesTransport transport,
    required MediaRepository repository,
    required void Function() onSaved,
    required void Function(AppFailure failure) onFailed,
  })  : _transport = transport,
        _repository = repository,
        _onSaved = onSaved,
        _onFailed = onFailed;

  final GlassesTransport _transport;
  final MediaRepository _repository;
  final void Function() _onSaved;
  final void Function(AppFailure failure) _onFailed;

  StreamSubscription<GlassesEvent>? _subscription;

  void start() {
    _subscription ??= _transport.events.listen((event) {
      if (event is MediaReceived) {
        unawaited(_save(event.media));
      }
    });
  }

  Future<void> _save(MediaTransfer transfer) async {
    try {
      await _repository.save(transfer);
      _onSaved();
    } on AppFailure catch (failure) {
      _onFailed(failure);
    } on Object catch (error) {
      _onFailed(AppFailure.fromException(error));
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}

final mediaIntakeProvider = Provider<MediaIntake>((ref) {
  final intake = MediaIntake(
    transport: ref.watch(glassesTransportProvider),
    repository: ref.watch(mediaRepositoryProvider),
    onSaved: () => ref.read(mediaRevisionProvider.notifier).bump(),
    onFailed: (failure) => ref.read(appLoggerProvider).warning(
          'Incoming media was not saved',
          name: 'gallery',
          error: failure,
        ),
  );
  intake.start();
  ref.onDispose(() => unawaited(intake.dispose()));
  return intake;
});

/// The gallery, newest first.
class GalleryController extends AsyncNotifier<List<MediaItem>> {
  @override
  Future<List<MediaItem>> build() async {
    ref.watch(mediaIntakeProvider);
    ref.watch(mediaRevisionProvider);
    return ref.watch(mediaRepositoryProvider).load();
  }

  Future<void> refresh() async {
    state = const AsyncValue<List<MediaItem>>.loading();
    state = await AsyncValue.guard(() => ref.read(mediaRepositoryProvider).load());
  }

  Future<void> delete(String id) async {
    state = await AsyncValue.guard(() async {
      await ref.read(mediaRepositoryProvider).delete(id);
      return ref.read(mediaRepositoryProvider).load();
    });
  }

  Future<void> clearAll() async {
    state = await AsyncValue.guard(() async {
      await ref.read(mediaRepositoryProvider).clearAll();
      return const <MediaItem>[];
    });
  }
}

final galleryControllerProvider =
    AsyncNotifierProvider<GalleryController, List<MediaItem>>(GalleryController.new);
