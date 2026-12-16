/// Endpoint path constants for Core Workspace Pages (Issue #186).
/// Kept in a separate file so local overrides in `api_constants.dart` remain untouched.
class WorkspaceApiEndpoints {
  WorkspaceApiEndpoints._();

  static const String notifications = '/notifications';
  static const String notificationsUnreadCount = '/notifications/unread-count';
  static const String notificationsMarkAllRead = '/notifications/mark-all-read';
  static const String myNotificationPreferences = '/users/me/notification-preferences';

  static String workspaceMyTasks(String workspaceId) => '/workspaces/$workspaceId/my-tasks';
  static String projectInitiativesHierarchy(String projectId) =>
      '/projects/$projectId/initiatives/hierarchy';
  static String projectInitiatives(String projectId) => '/projects/$projectId/initiatives';
  static String initiativeById(String initiativeId) => '/initiatives/$initiativeId';
  static String projectMilestones(String projectId) => '/projects/$projectId/milestones';
  static String milestoneById(String milestoneId) => '/milestones/$milestoneId';
  static String projectRoadmap(String projectId) => '/projects/$projectId/roadmap';
  static String projectReports(String projectId) => '/projects/$projectId/reports';
  static String projectAutoSchedulePreview(String projectId) =>
      '/projects/$projectId/auto-schedule/preview';
  static String projectAutoScheduleApply(String projectId) =>
      '/projects/$projectId/auto-schedule/apply';
}
