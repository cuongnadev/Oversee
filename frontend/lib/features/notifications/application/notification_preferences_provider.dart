import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/notifications/data/notification_repository.dart';
import 'package:frontend/features/notifications/domain/notification_model.dart';

class NotificationPreferencesState extends Equatable {
  final NotificationPreferencesModel prefs;
  final bool isLoading;
  final String? errorMessage;
  final String? toastError;

  const NotificationPreferencesState({
    this.prefs = const NotificationPreferencesModel(),
    this.isLoading = false,
    this.errorMessage,
    this.toastError,
  });

  NotificationPreferencesState copyWith({
    NotificationPreferencesModel? prefs,
    bool? isLoading,
    String? Function()? errorMessage,
    String? Function()? toastError,
  }) {
    return NotificationPreferencesState(
      prefs: prefs ?? this.prefs,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      toastError: toastError != null ? toastError() : this.toastError,
    );
  }

  @override
  List<Object?> get props => [prefs, isLoading, errorMessage, toastError];
}

class NotificationPreferencesNotifier extends StateNotifier<NotificationPreferencesState> {
  final NotificationRepository _repo;

  NotificationPreferencesNotifier(this._repo)
      : super(const NotificationPreferencesState(isLoading: true));

  Future<void> load() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);
    try {
      final data = await _repo.getPreferences();
      state = state.copyWith(prefs: data, isLoading: false, errorMessage: () => null);
    } catch (e) {
      final msg = e is AppException ? e.message : 'Failed to load preferences: $e';
      state = state.copyWith(isLoading: false, errorMessage: () => msg);
    }
  }

  void clearToastError() => state = state.copyWith(toastError: () => null);

  Future<bool> toggleField(String fieldKey, bool value) async {
    final prev = state.prefs;
    NotificationPreferencesModel next;
    switch (fieldKey) {
      case 'in_app_enabled':
        next = prev.copyWith(inAppEnabled: value);
        break;
      case 'email_enabled':
        next = prev.copyWith(emailEnabled: value);
        break;
      case 'on_assigned':
        next = prev.copyWith(onAssigned: value);
        break;
      case 'on_mentioned':
        next = prev.copyWith(onMentioned: value);
        break;
      case 'on_comment':
        next = prev.copyWith(onComment: value);
        break;
      case 'on_status_change':
        next = prev.copyWith(onStatusChange: value);
        break;
      case 'on_sprint_change':
        next = prev.copyWith(onSprintChange: value);
        break;
      default:
        return false;
    }

    state = state.copyWith(prefs: next, toastError: () => null);
    try {
      final saved = await _repo.updatePreferences({fieldKey: value});
      state = state.copyWith(prefs: saved);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = state.copyWith(prefs: prev, toastError: () => msg);
      return false;
    }
  }
}

final notificationPreferencesProvider = StateNotifierProvider.autoDispose<
    NotificationPreferencesNotifier, NotificationPreferencesState>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  final notifier = NotificationPreferencesNotifier(repo);
  notifier.load();
  return notifier;
});
