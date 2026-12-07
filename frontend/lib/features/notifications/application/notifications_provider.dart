import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/errors/app_exception.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/notifications/data/notification_repository.dart';
import 'package:frontend/features/notifications/domain/notification_model.dart';

enum InboxTab {
  all('all'),
  unread('unread'),
  mentioned('mentioned'),
  assigned('assigned'),
  snoozed('snoozed'),
  archived('archived');

  final String apiValue;
  const InboxTab(this.apiValue);
}

class NotificationsState extends Equatable {
  final List<NotificationModel> items;
  final InboxTab activeTab;
  final int unreadCount;
  final String? selectedId;
  final bool isLoading;
  final bool hasLoaded;
  final String? errorMessage;
  final String? toastError;

  const NotificationsState({
    this.items = const [],
    this.activeTab = InboxTab.all,
    this.unreadCount = 0,
    this.selectedId,
    this.isLoading = false,
    this.hasLoaded = false,
    this.errorMessage,
    this.toastError,
  });

  NotificationModel? get selectedNotification {
    if (items.isEmpty) return null;
    if (selectedId == null) return items.first;
    final idx = items.indexWhere((i) => i.id == selectedId);
    return idx != -1 ? items[idx] : items.first;
  }

  NotificationsState copyWith({
    List<NotificationModel>? items,
    InboxTab? activeTab,
    int? unreadCount,
    String? Function()? selectedId,
    bool? isLoading,
    bool? hasLoaded,
    String? Function()? errorMessage,
    String? Function()? toastError,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      activeTab: activeTab ?? this.activeTab,
      unreadCount: unreadCount ?? this.unreadCount,
      selectedId: selectedId != null ? selectedId() : this.selectedId,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      toastError: toastError != null ? toastError() : this.toastError,
    );
  }

  @override
  List<Object?> get props => [
        items,
        activeTab,
        unreadCount,
        selectedId,
        isLoading,
        hasLoaded,
        errorMessage,
        toastError,
      ];
}

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  final NotificationRepository _repository;
  final bool _isAuthenticated;

  NotificationsNotifier({
    required NotificationRepository repository,
    required bool isAuthenticated,
  })  : _repository = repository,
        _isAuthenticated = isAuthenticated,
        super(const NotificationsState());

  Future<void> load({InboxTab? tab, bool silent = false}) async {
    if (!_isAuthenticated) {
      state = const NotificationsState(hasLoaded: true);
      return;
    }
    final targetTab = tab ?? state.activeTab;
    if (!silent) {
      state = state.copyWith(
        activeTab: targetTab,
        isLoading: true,
        errorMessage: () => null,
      );
    } else {
      state = state.copyWith(activeTab: targetTab);
    }

    try {
      final page = await _repository.listNotifications(tab: targetTab.apiValue);
      final currentSelected = state.selectedId;
      final stillExists =
          currentSelected != null && page.items.any((n) => n.id == currentSelected);
      state = state.copyWith(
        items: page.items,
        unreadCount: page.unreadCount,
        selectedId: () =>
            stillExists ? currentSelected : (page.items.isNotEmpty ? page.items.first.id : null),
        isLoading: false,
        hasLoaded: true,
        errorMessage: () => null,
      );
    } catch (e) {
      final msg = e is AppException ? e.message : 'Failed to load notifications: $e';
      state = state.copyWith(
        isLoading: false,
        hasLoaded: true,
        errorMessage: () => silent ? state.errorMessage : msg,
      );
    }
  }

  void selectNotification(String id) {
    state = state.copyWith(selectedId: () => id);
    final idx = state.items.indexWhere((n) => n.id == id);
    if (idx != -1 && !state.items[idx].isRead) {
      toggleRead(id, isRead: true);
    }
  }

  void clearToastError() {
    state = state.copyWith(toastError: () => null);
  }

  Future<bool> toggleRead(String id, {bool? isRead}) async {
    final idx = state.items.indexWhere((n) => n.id == id);
    if (idx == -1) return false;
    final prevState = state;
    final target = prevState.items[idx];
    final nextRead = isRead ?? !target.isRead;
    if (target.isRead == nextRead) return true;

    final updatedItem = target.copyWith(isRead: nextRead);
    final nextItems = List<NotificationModel>.from(prevState.items);
    if (prevState.activeTab == InboxTab.unread && nextRead) {
      nextItems.removeAt(idx);
    } else {
      nextItems[idx] = updatedItem;
    }

    final delta = (!target.isArchived && !target.isSnoozed) ? (nextRead ? -1 : 1) : 0;
    final nextUnread = (prevState.unreadCount + delta).clamp(0, 9999);

    state = prevState.copyWith(
      items: nextItems,
      unreadCount: nextUnread,
      toastError: () => null,
    );

    try {
      await _repository.updateNotification(id, isRead: nextRead);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = prevState.copyWith(toastError: () => msg);
      return false;
    }
  }

  Future<bool> toggleArchive(String id, {bool? isArchived}) async {
    final idx = state.items.indexWhere((n) => n.id == id);
    if (idx == -1) return false;
    final prevState = state;
    final target = prevState.items[idx];
    final nextArchived = isArchived ?? !target.isArchived;

    final nextItems = List<NotificationModel>.from(prevState.items)..removeAt(idx);
    final delta = (!target.isRead && !target.isSnoozed)
        ? (nextArchived ? -1 : 1)
        : 0;
    final nextUnread = (prevState.unreadCount + delta).clamp(0, 9999);

    state = prevState.copyWith(
      items: nextItems,
      unreadCount: nextUnread,
      selectedId: () => nextItems.isNotEmpty ? nextItems.first.id : null,
      toastError: () => null,
    );

    try {
      await _repository.updateNotification(id, isArchived: nextArchived);
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = prevState.copyWith(toastError: () => msg);
      return false;
    }
  }

  Future<bool> snooze(String id, DateTime? until) async {
    final idx = state.items.indexWhere((n) => n.id == id);
    if (idx == -1) return false;
    final prevState = state;
    final target = prevState.items[idx];
    final clearing = until == null;

    final nextItems = List<NotificationModel>.from(prevState.items)..removeAt(idx);
    final delta = (!target.isRead && !target.isArchived)
        ? (clearing ? 1 : -1)
        : 0;
    final nextUnread = (prevState.unreadCount + delta).clamp(0, 9999);

    state = prevState.copyWith(
      items: nextItems,
      unreadCount: nextUnread,
      selectedId: () => nextItems.isNotEmpty ? nextItems.first.id : null,
      toastError: () => null,
    );

    try {
      await _repository.updateNotification(
        id,
        snoozedUntil: until,
        clearSnooze: clearing,
      );
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = prevState.copyWith(toastError: () => msg);
      return false;
    }
  }

  Future<bool> markAllRead() async {
    if (state.unreadCount == 0 && state.items.every((i) => i.isRead)) return true;
    final prevState = state;
    final nextItems = prevState.activeTab == InboxTab.unread
        ? <NotificationModel>[]
        : prevState.items.map((n) => n.copyWith(isRead: true)).toList();

    state = prevState.copyWith(
      items: nextItems,
      unreadCount: 0,
      toastError: () => null,
    );

    try {
      await _repository.markAllRead();
      return true;
    } catch (e) {
      final msg = e is AppException ? e.message : e.toString();
      state = prevState.copyWith(toastError: () => msg);
      return false;
    }
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  final authStatus = ref.watch(authNotifierProvider.select((s) => s.status));
  return NotificationsNotifier(
    repository: repo,
    isAuthenticated: authStatus == AuthStatus.authenticated,
  );
});

final unreadNotificationsCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsProvider.select((s) => s.unreadCount));
});
