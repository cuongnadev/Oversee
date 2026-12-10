import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:frontend/core/enums/app_enums.dart';

/// Strongly-typed bilingual localization (English & Vietnamese) for Oversee.
///
/// Works inside `MaterialApp` via [delegate] and degrades safely to English
/// in isolated widget tests that omit localization delegates.
class AppLocalizations {
  final Locale locale;

  const AppLocalizations(this.locale);

  static const Locale en = Locale('en');
  static const Locale vi = Locale('vi');

  static const List<Locale> supportedLocales = [en, vi];

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    final found = Localizations.of<AppLocalizations>(context, AppLocalizations);
    if (found != null) return found;
    final maybeLocale = Localizations.maybeLocaleOf(context);
    return AppLocalizations(maybeLocale?.languageCode == 'vi' ? vi : en);
  }

  bool get isVi => locale.languageCode == 'vi';

  String tr(String enText, String viText) => isVi ? viText : enText;

  // ── Language & Appearance Settings ──────────────────────────────────────────
  String get language => tr('Language', 'Ngôn ngữ');
  String get english => tr('English', 'Tiếng Anh');
  String get vietnamese => tr('Vietnamese', 'Tiếng Việt');
  String get languageCodeLabel => isVi ? 'VI' : 'EN';
  String get switchLanguageTooltip => tr(
        'Switch language (EN / VI)',
        'Đổi ngôn ngữ (EN / VI)',
      );

  String get appearanceAndSettings => tr('Appearance & Preferences', 'Giao diện & Tùy chỉnh');
  String get appearanceAndAccent => tr('Appearance & Accent Color', 'Giao diện & Màu chủ đạo');
  String get themeMode => tr('Theme Mode', 'Chế độ hiển thị');
  String get light => tr('Light', 'Sáng');
  String get dark => tr('Dark', 'Tối');
  String get system => tr('System', 'Hệ thống');
  String get seedColor => tr('Seed Color', 'Màu chủ đạo');
  String get seedColorDescription => tr(
        'Applies synchronously across buttons, badges, charts, and active indicators.',
        'Áp dụng đồng bộ trên nút bấm, nhãn, biểu đồ và chỉ báo đang chọn.',
      );
  String get customHexColor => tr('Custom Hex Color', 'Mã màu Hex tùy chỉnh');
  String get invalidHexColor => tr(
        'Enter a valid 6-digit hex color (e.g. #2563EB)',
        'Nhập mã màu hex 6 ký tự hợp lệ (VD: #2563EB)',
      );
  String get apply => tr('Apply', 'Áp dụng');
  String get confirm => tr('Confirm', 'Xác nhận');
  String get cancel => tr('Cancel', 'Hủy');
  String get done => tr('Done', 'Xong');
  String get close => tr('Close', 'Đóng');
  String get reset => tr('Reset', 'Đặt lại');
  String get resetToDefaultViolet => tr('Reset to Default Violet', 'Khôi phục màu tím mặc định');

  // ── Common UI ─────────────────────────────────────────────────────────────────
  String get gotIt => tr('Got it', 'Đã hiểu');
  String get pageNotFound => tr('Page Not Found', 'Không tìm thấy trang');
  String get backToWorkspaces => tr('Back to Workspaces', 'Quay lại không gian làm việc');
  String pageNotFoundUri(String? uri) {
    if (uri == null) {
      return tr(
        'The page you are looking for does not exist or has been moved.',
        'Trang bạn đang tìm không tồn tại hoặc đã được di chuyển.',
      );
    }
    return tr(
      'The requested URL "$uri" could not be found on Oversee.',
      'URL được yêu cầu "$uri" không thể được tìm thấy trên Oversee.',
    );
  }

  String get shortcutsSubtitle => tr(
        'Speed up your navigation across Oversee using these hotkeys:',
        'Nhanh chóng điều hướng trên Oversee bằng các phím tắt:',
      );
  String get closeEsc => tr('Close (Esc)', 'Đóng (Esc)');

  String get fontSize => tr('Font Size', 'Cỡ chữ');
  String get fontSizeDescription => tr(
        'Adjust in 10% steps and press Confirm to apply.',
        'Điều chỉnh theo từng bước 10% và nhấn Xác nhận để áp dụng.',
      );
  String get wholeAppFontSize => tr('Whole App Font Size', 'Cỡ chữ toàn ứng dụng');
  String get contentPaneFontSize => tr('Content Pane Font Size', 'Cỡ chữ vùng nội dung');
  String get decreaseFontSizeTooltip => tr('Decrease by 10%', 'Giảm 10%');
  String get increaseFontSizeTooltip => tr('Increase by 10%', 'Tăng 10%');
  String get fontSizeApplied => tr('Font size updated', 'Đã cập nhật cỡ chữ');

  // ── Topbar & Shell Navigation ───────────────────────────────────────────────
  String get navigationMenu => tr('Navigation Menu', 'Menu điều hướng');
  String get searchOrCommand => tr('Search or command...', 'Tìm kiếm hoặc lệnh...');
  String get searchOrCommandTooltip => tr('Search or command (⌘K)', 'Tìm kiếm hoặc lệnh (⌘K)');
  String get create => tr('Create', 'Tạo mới');
  String get quickCreateTooltip => tr('Quick Create', 'Tạo nhanh');
  String get seedColorAndThemeTooltip => tr('Seed Color & Theme', 'Màu chủ đạo & Giao diện');
  String get notifications => tr('Notifications', 'Thông báo');
  String get markAllRead => tr('Mark all read', 'Đánh dấu đã đọc');
  String get allCaughtUp => tr('You are all caught up!', 'Bạn đã xem hết thông báo!');
  String get keyboardShortcuts => tr('Keyboard Shortcuts', 'Phím tắt');
  String get keyboardShortcutsTooltip => tr('Keyboard Shortcuts (?)', 'Phím tắt (?)');
  String get toggleThemeTooltip => tr('Toggle Theme', 'Chuyển giao diện Sáng/Tối');
  String get userProfileTooltip => tr('User Profile', 'Tài khoản');
  String get allWorkspaces => tr('All Workspaces', 'Tất cả không gian làm việc');
  String get workspaceSettings => tr('Workspace Settings', 'Cài đặt không gian làm việc');
  String get logOut => tr('Log Out', 'Đăng xuất');
  String get logOutConfirmMessage => tr(
        'Are you sure you want to log out of Oversee?',
        'Bạn có chắc chắn muốn đăng xuất khỏi Oversee không?',
      );
  String get production => tr('production', 'production');
  String get yourProjects => tr('Your Projects', 'Dự án của bạn');
  String get newIssue => tr('New Issue', 'Tạo công việc');
  String get newEpic => tr('New Epic', 'Tạo Epic');
  String get newSprint => tr('New Sprint', 'Tạo Sprint');
  String get newDocument => tr('New Document', 'Tạo tài liệu');
  String get searchPlaceholder => tr('Jump to view, create, or run action...', 'Đi tới màn hình, tạo mới hoặc thực hiện lệnh...');

  String navGroupLabel(String groupKey) {
    switch (groupKey.toUpperCase()) {
      case 'WORKSPACE':
        return tr('WORKSPACE', 'KHÔNG GIAN LÀM VIỆC');
      case 'PLANNING':
        return tr('PLANNING', 'LẬP KẾ HOẠCH');
      case 'KNOWLEDGE':
        return tr('KNOWLEDGE', 'TRI THỨC');
      case 'AI TEAM':
        return tr('AI TEAM', 'ĐỘI NGŨ AI');
      case 'CONFIGURATION':
        return tr('CONFIGURATION', 'CẤU HÌNH');
      default:
        return groupKey;
    }
  }

  String navLabel(String keyName, [String? fallback]) {
    switch (keyName) {
      case 'inbox':
        return tr('Inbox', 'Hộp thư đến');
      case 'my_tasks':
        return tr('My Tasks', 'Việc của tôi');
      case 'overview':
        return tr('Overview', 'Tổng quan');
      case 'board':
        return tr('Board', 'Bảng Kanban');
      case 'backlog':
        return tr('Backlog', 'Backlog');
      case 'issues':
        return tr('Issues', 'Công việc');
      case 'sprints':
        return tr('Sprints', 'Sprint');
      case 'planning':
        return tr('Sprint Planning', 'Lập kế hoạch Sprint');
      case 'roadmap':
        return tr('Roadmap', 'Lộ trình');
      case 'timeline':
        return tr('Timeline', 'Dòng thời gian');
      case 'calendar':
        return tr('Calendar', 'Lịch');
      case 'initiatives':
        return tr('Initiatives & Epics', 'Sáng kiến & Epic');
      case 'documents':
        return tr('Documents', 'Tài liệu');
      case 'reports':
        return tr('Reports', 'Báo cáo');
      case 'dashboard':
        return tr('Dashboard', 'Bảng điều khiển');
      case 'ai_assistant':
        return tr('AI Assistant', 'Trợ lý AI');
      case 'auto_schedule':
        return tr('Auto Schedule', 'Tự động xếp lịch');
      case 'members':
        return tr('Members', 'Thành viên');
      case 'notifications':
        return tr('Notifications', 'Thông báo');
      case 'integrations':
        return tr('Integrations', 'Tích hợp');
      case 'settings':
        return tr('Project Settings', 'Cài đặt dự án');
      case 'api_docs':
        return tr('API docs', 'Tài liệu API');
      case 'developer':
        return tr('Developer / MCP', 'Nhà phát triển / MCP');
      default:
        return fallback ?? keyName;
    }
  }

  String tabLabel(String tabId, String fallback) {
    switch (tabId) {
      case 'overview':
        return tr('Overview', 'Tổng quan');
      case 'board':
        return tr('Kanban Board', 'Bảng Kanban');
      case 'backlog':
        return tr('Backlog', 'Backlog');
      case 'issues':
        return tr('Issues', 'Công việc');
      case 'timeline':
        return tr('Timeline', 'Dòng thời gian');
      case 'calendar':
        return tr('Calendar', 'Lịch');
      case 'sprints':
        return tr('Sprint Planning', 'Kế hoạch Sprint');
      case 'dashboard':
        return tr('Dashboard', 'Thống kê');
      case 'settings':
        return tr('Settings', 'Cài đặt');
      default:
        return fallback;
    }
  }

  String viewTitle(String rawTitle) {
    switch (rawTitle.toLowerCase()) {
      case 'overview':
        return tr('Overview', 'Tổng quan');
      case 'board':
      case 'kanban board':
        return tr('Kanban Board', 'Bảng Kanban');
      case 'backlog':
        return tr('Backlog', 'Backlog');
      case 'product backlog':
        return tr('Product Backlog', 'Product Backlog');
      case 'issues':
        return tr('Issues', 'Công việc');
      case 'sprints':
        return tr('Sprints', 'Sprint');
      case 'sprint planning':
        return tr('Sprint Planning', 'Kế hoạch Sprint');
      case 'timeline':
        return tr('Timeline', 'Dòng thời gian');
      case 'calendar':
        return tr('Calendar', 'Lịch');
      case 'dashboard':
      case 'project dashboard':
        return tr('Dashboard', 'Thống kê');
      case 'settings':
      case 'project settings':
        return tr('Settings', 'Cài đặt');
      case 'workspaces':
        return tr('Workspaces', 'Không gian làm việc');
      case 'projects':
        return tr('Projects', 'Dự án');
      case 'inbox':
        return tr('Inbox', 'Hộp thư đến');
      case 'my tasks':
        return tr('My Tasks', 'Việc của tôi');
      case 'roadmap':
        return tr('Roadmap', 'Lộ trình');
      case 'documents':
        return tr('Documents', 'Tài liệu');
      case 'reports':
        return tr('Reports', 'Báo cáo');
      case 'members':
        return tr('Members', 'Thành viên');
      case 'notifications':
        return tr('Notifications', 'Thông báo');
      default:
        return rawTitle;
    }
  }

  // ── Overview Page & 3 Work Sections ─────────────────────────────────────────
  String greetingForHour(int hour) {
    if (hour < 12) return tr('Good morning', 'Chào buổi sáng');
    if (hour < 18) return tr('Good afternoon', 'Chào buổi chiều');
    return tr('Good evening', 'Chào buổi tối');
  }

  String get workspaceOverviewEyebrow => tr('WORKSPACE OVERVIEW', 'TỔNG QUAN DỰ ÁN');
  String get overviewSubtitleFallback => tr(
        'A fresh day to build something great with your team.',
        'Một ngày mới để cùng đội ngũ tạo nên những giá trị tuyệt vời.',
      );
  String get customize => tr('Customize', 'Tùy chỉnh');
  String get customizeOverview => tr('Customize Overview', 'Tùy chỉnh Tổng quan');
  String get visibleSections => tr('Visible Sections', 'Các mục hiển thị');
  String get workFocusSectionsToggle => tr(
        'Ongoing, Upcoming & Participant Workloads',
        'Việc đang làm, Sắp tới & Khối lượng thành viên',
      );
  String get sprintBurndownAndDonut => tr(
        'Sprint Burndown & Status Donut',
        'Biểu đồ Burndown & Phân bổ trạng thái',
      );
  String get velocityAndRecentActivity => tr(
        'Velocity & Recent Activity',
        'Tốc độ Sprint & Hoạt động gần đây',
      );
  String get appSeedColor => tr('App Seed Color', 'Màu chủ đạo ứng dụng');
  String get settings => tr('Settings', 'Cài đặt');
  String get failedToLoadProject => tr('Failed to load project', 'Không thể tải dự án');
  String get retry => tr('Retry', 'Thử lại');
  String get projectNotFound => tr('Project not found', 'Không tìm thấy dự án');
  String get projectNotFoundDesc => tr(
        'The requested project could not be found or has been removed.',
        'Dự án yêu cầu không tồn tại hoặc đã bị xóa.',
      );
  String get syncedFromLiveData => tr('Synced from live project data', 'Đồng bộ từ dữ liệu dự án trực tiếp');
  String blockersSummary(int count) {
    if (count == 0) {
      return tr(
        '0 high-priority blocker issues in sprint',
        '0 công việc ưu tiên cao đang bị chặn trong sprint',
      );
    }
    return tr(
      '$count high-priority issue${count == 1 ? '' : 's'} needing attention',
      '$count công việc ưu tiên cao cần chú ý',
    );
  }

  String get sprintBurndown => tr('Sprint Burndown', 'Biểu đồ Sprint Burndown');
  String get storyPointsRemaining => tr(
        'Story points remaining over sprint duration',
        'Điểm câu chuyện còn lại theo thời gian sprint',
      );
  String get sprintOverview => tr('Sprint Overview', 'Tổng quan Sprint');
  String get viewBoard => tr('View Board', 'Xem bảng Kanban');
  String get completeSprint => tr('Complete Sprint', 'Hoàn thành Sprint');
  String get startSprint => tr('Start Sprint', 'Bắt đầu Sprint');
  String get planSprint => tr('Plan', 'Kế hoạch');
  String get sprintPlanning => tr('Sprint Planning', 'Lập kế hoạch Sprint');
  String get startActiveSprintHint => tr(
        'Start an active sprint to track daily burndown progress.',
        'Bắt đầu một sprint đang chạy để theo dõi tiến độ burndown hằng ngày.',
      );
  String get projectArchivedTitle => tr('This project is currently archived.', 'Dự án này hiện đang được lưu trữ.');
  String get projectArchivedDesc => tr(
        'Archived projects are read-only and hidden from active workspace project lists.',
        'Dự án lưu trữ ở chế độ chỉ đọc và ẩn khỏi danh sách dự án đang hoạt động.',
      );
  String get restoreProject => tr('Restore Project', 'Khôi phục dự án');
  String get projectRestoredSuccess => tr('Project restored successfully!', 'Đã khôi phục dự án thành công!');
  String get activeBadge => tr('ACTIVE', 'HOẠT ĐỘNG');
  String get archivedBadge => tr('ARCHIVED', 'LƯU TRỮ');
  String get teamMembers => tr('Team Members', 'Thành viên dự án');
  String get manageMembers => tr('Manage Members', 'Quản lý thành viên');
  String get noMembersFound => tr('No members found in this project.', 'Chưa có thành viên nào trong dự án này.');

  // ── Profile Dialog ──────────────────────────────────────────────────────────
  String get profileTitle => tr('Profile', 'Hồ sơ');
  String get profileName => tr('Name', 'Họ tên');
  String get profileEmail => tr('Email', 'Email');
  String get profileAvatar => tr('Avatar / Photo', 'Ảnh đại diện');
  String get profileThemeColor => tr('Theme Color', 'Màu chủ đề');
  String get profileThemeColorReset => tr(
        'Theme color reset to default.',
        'Đã đặt lại màu chủ đề về mặc định.',
      );
  String get finishedTasks => tr('Finished Tasks', 'Công việc đã hoàn thành');
  String finishedCount(int count) => tr(
        '$count finished',
        '$count đã hoàn thành',
      );
  String get finishedHistory => tr('Finished History', 'Lịch sử hoàn thành');
  String get streakHeatmap => tr('Streak Heatmap', 'Bản đồ nhiệt xử số');
  String get noFinishedTasks => tr('No finished tasks yet.', 'Chưa có công việc nào hoàn thành.');
  String dayFinishedLabel(String date, int count) => tr(
        '$date: $count finished',
        '$date: $count đã hoàn thành',
      );

  // Overview 3 Horizontal Work Sections
  String get myOngoingJobs => tr('My Ongoing Jobs', 'Công việc đang làm của tôi');
  String get myOngoingJobsSubtitle => tr('Assigned to you & active', 'Được giao cho bạn & đang xử lý');
  String get noOngoingJobs => tr('No ongoing jobs assigned to you.', 'Bạn hiện không có công việc nào đang xử lý.');

  String get upcomingJobs => tr('Upcoming Jobs', 'Công việc sắp tới');
  String get upcomingJobsSubtitle => tr('Planned sprints & scheduled dates', 'Sprint kế tiếp & lịch dự kiến');
  String get noUpcomingJobs => tr('No upcoming scheduled jobs yet.', 'Chưa có công việc sắp tới nào được lên lịch.');

  String get participantWorkloads => tr('Project Participant Workloads', 'Khối lượng công việc thành viên');
  String get participantWorkloadsSubtitle => tr('Tasks & completion by member', 'Số việc & tiến độ theo thành viên');
  String get noParticipantWorkloads => tr('No participant workload data yet.', 'Chưa có dữ liệu khối lượng công việc.');
  String get unassigned => tr('Unassigned', 'Chưa giao');
  String get openIssuesCount => tr('open', 'đang mở');
  String issuesAndPoints(int count, int points) => tr(
        '$count issue${count == 1 ? '' : 's'} · $points pts',
        '$count việc · $points điểm',
      );
  String doneOfTotal(int done, int total) => tr('$done/$total done', '$done/$total xong');
  String get startsLabel => tr('Starts', 'Bắt đầu');
  String get dueLabel => tr('Due', 'Hạn');
  String get viewAll => tr('View all', 'Xem tất cả');

  // ── Auth & Common Enums ─────────────────────────────────────────────────────
  String get signIn => tr('Sign In', 'Đăng nhập');
  String get signUp => tr('Sign Up', 'Đăng ký');
  String get createAccount => tr('Create Account', 'Tạo tài khoản');
  String get email => tr('Email', 'Email');
  String get password => tr('Password', 'Mật khẩu');
  String get fullName => tr('Full Name', 'Họ và tên');

  String statusLabel(IssueStatus status) {
    switch (status) {
      case IssueStatus.backlog:
        return tr('Backlog', 'Backlog');
      case IssueStatus.todo:
        return tr('To Do', 'Cần làm');
      case IssueStatus.inProgress:
        return tr('In Progress', 'Đang làm');
      case IssueStatus.inReview:
        return tr('In Review', 'Đang duyệt');
      case IssueStatus.done:
        return tr('Done', 'Hoàn thành');
      case IssueStatus.canceled:
        return tr('Canceled', 'Đã hủy');
    }
  }

  String priorityLabel(IssuePriority priority) {
    switch (priority) {
      case IssuePriority.lowest:
        return tr('Lowest', 'Thấp nhất');
      case IssuePriority.low:
        return tr('Low', 'Thấp');
      case IssuePriority.medium:
        return tr('Medium', 'Trung bình');
      case IssuePriority.high:
        return tr('High', 'Cao');
      case IssuePriority.urgent:
        return tr('Urgent', 'Khẩn cấp');
    }
  }

  String issueTypeLabel(IssueType type) {
    switch (type) {
      case IssueType.epic:
        return tr('Epic', 'Epic');
      case IssueType.story:
        return tr('Story', 'Story');
      case IssueType.task:
        return tr('Task', 'Công việc');
      case IssueType.bug:
        return tr('Bug', 'Lỗi');
      case IssueType.subtask:
        return tr('Subtask', 'Việc phụ');
    }
  }

  String roleLabel(RoleType role) {
    switch (role) {
      case RoleType.owner:
        return tr('Owner', 'Chủ sở hữu');
      case RoleType.admin:
        return tr('Admin', 'Quản trị');
      case RoleType.member:
        return tr('Member', 'Thành viên');
      case RoleType.viewer:
        return tr('Viewer', 'Người xem');
    }
  }

  String sprintStatusLabel(SprintStatus status) {
    switch (status) {
      case SprintStatus.planned:
        return tr('Planned', 'Đã lên kế hoạch');
      case SprintStatus.active:
        return tr('Active', 'Đang chạy');
      case SprintStatus.completed:
        return tr('Completed', 'Đã hoàn thành');
      case SprintStatus.closed:
        return tr('Closed', 'Đã đóng');
    }
  }

  // ── Issue SideSheet ─────────────────────────────────────────────────────────
  String get issueDescription => tr('Description', 'Mô tả');
  String get autoSaved => tr('Auto-saved', 'Lưu tự động');
  String get savingEllipsis => tr('Saving...', 'Đang lưu...');
  String get editLabel => tr('Edit', 'Chỉnh sửa');
  String get previewLabel => tr('Preview', 'Xem trước');
  String get descriptionPlaceholder => tr(
        'Add a description... (Markdown supported)',
        'Thêm mô tả... (Hỗ trợ Markdown)',
      );
  String get noDescriptionYet => tr(
        'No description provided. Click Edit to add details.',
        'Chưa có mô tả. Nhấn Chỉnh sửa để thêm nội dung.',
      );
  String get subtasksLabel => tr('Subtasks', 'Subtasks');
  String get addSubtaskPlaceholder => tr('Add subtask...', 'Thêm subtask…');
  String get addButton => tr('Add', 'Thêm');
  String get attachmentsLabel => tr('Attachments', 'Tệp đính kèm');
  String get attachButton => tr('Attach', 'Đính kèm');
  String get addAttachmentTitle => tr('Add Attachment', 'Thêm tệp đính kèm');
  String get fileNameLabel => tr('File name', 'Tên tệp');
  String get fileUrlLabel => tr('URL (https://...)', 'Đường dẫn (https://...)');
  String get commentsTab => tr('Comments', 'Bình luận');
  String get activityTab => tr('Activity', 'Hoạt động');
  String get linksTab => tr('Links', 'Liên kết');
  String get noCommentsYet => tr(
        'Start the first discussion.',
        'Bắt đầu cuộc thảo luận đầu tiên.',
      );
  String get commentPlaceholder => tr(
        'Write a comment… Enter to send, Shift+Enter for new line',
        'Viết bình luận… Enter để gửi, Shift+Enter xuống dòng',
      );
  String get sendComment => tr('Send comment', 'Gửi bình luận');
  String get noActivityYet => tr(
        'No activity history yet.',
        'Chưa có lịch sử hoạt động.',
      );
  String get noLinksYet => tr(
        'No linked issues or external links yet.',
        'Chưa có liên kết nào.',
      );
  String get addLinkButton => tr('Add link', 'Thêm liên kết');
  String get linkTypeLabel => tr('Link type', 'Loại liên kết');
  String get targetIssueLabel => tr('Target issue', 'Issue liên kết');
  String get linkTitleOptional => tr('Title (optional)', 'Tiêu đề (tùy chọn)');
  String get propertiesEyebrow => tr('PROPERTIES', 'THUỘC TÍNH');
  String get statusFieldLabel => tr('Status', 'Trạng thái');
  String get assigneeLabel => tr('Assignee', 'Người thực hiện');
  String get priorityLabelField => tr('Priority', 'Độ ưu tiên');
  String get epicLabel => tr('Epic', 'Epic');
  String get noEpic => tr('No Epic', 'Không có Epic');
  String get sprintLabel => tr('Sprint', 'Sprint');
  String get productBacklog => tr('Product Backlog', 'Product Backlog');
  String get pointsLabel => tr('Points', 'Points');
  String get labelField => tr('Label', 'Nhãn');
  String get noLabel => tr('None', 'Không có');
  String get startDateLabel => tr('Start date', 'Ngày bắt đầu');
  String get dueDateLabel => tr('Due date', 'Due date');
  String get selectDatePlaceholder => tr('Select date', 'Chọn ngày');
  String get reporterLabel => tr('Reporter', 'Reporter');
  String get watchIssue => tr('Watch Issue', 'Theo dõi Issue');
  String get watchingIssue => tr('Watching', 'Đang theo dõi');
  String get sideSheetFooterNote => tr(
        'Workspace synced · auto-saved',
        'Đồng bộ dữ liệu · tự động lưu',
      );
  String get copyLinkTooltip => tr('Copy issue link', 'Sao chép liên kết');
  String get linkCopied => tr('Issue link copied', 'Đã sao chép liên kết');
  String get expandPanelTooltip => tr('Expand panel', 'Mở rộng bảng');
  String get collapsePanelTooltip => tr('Restore panel width', 'Thu gọn bảng');
  String get previousIssueTooltip => tr('Previous issue', 'Issue trước');
  String get nextIssueTooltip => tr('Next issue', 'Issue tiếp theo');
  String get moreActionsTooltip => tr('More actions', 'Thêm thao tác');
  String get deleteIssueAction => tr('Delete issue', 'Xóa Issue');
  String get deleteIssueConfirm => tr(
        'Are you sure you want to archive this issue? Sub-tasks will also be archived.',
        'Bạn có chắc muốn xóa Issue này không? Các subtask cũng sẽ bị lưu trữ.',
      );
  String get unassignedLabel => tr('Unassigned', 'Chưa phân công');

  // ── AI Assistant ──────────────────────────────────────────────────────────────
  String get aiAssistantTitle => tr('AI Assistant', 'Trợ lý AI');
  String get aiAssistantSubtitle => tr(
        'Project-aware sprint copilot, note-to-issue triage, and backlog quality audit.',
        'Trợ lý sprint thông minh, tách issue từ ghi chú và kiểm tra chất lượng backlog.',
      );
  String get aiTabCopilot => tr('Copilot', 'Trợ lý Chat');
  String get aiTabTriage => tr('Triage Notes', 'Tách Issue');
  String get aiTabAudit => tr('Backlog Audit', 'Kiểm tra Backlog');
  String get aiClearSession => tr('Clear', 'Xóa phiên');
  String get aiLocalFallbackBadge => tr('Local Analytics', 'Phân tích nội bộ');
  String get aiLlmBadge => tr('Ollama / LLM', 'Ollama / LLM');
  String get aiModeFallbackTag => tr('Fallback', 'Nội bộ');
  String get aiMetricSprint => tr('Sprint', 'Sprint');
  String get aiMetricNoSprint => tr('No active sprint', 'Chưa có sprint');
  String get aiMetricOpen => tr('Open', 'Đang mở');
  String get aiMetricBlockers => tr('Blockers', 'Điểm nghẽn');
  String get aiMetricStale => tr('Stale 3d+', 'Tồn 3d+');
  String get aiMetricUnestimated => tr('Unestimated', 'Chưa ước lượng');
  String get aiChatWelcomeTitle => tr(
        'Ask anything about this project',
        'Hỏi bất kỳ điều gì về dự án này',
      );
  String get aiChatWelcomeSubtitle => tr(
        'Grounded in live sprint metrics, blockers, member workloads, recent activity, and project docs.',
        'Dựa trên dữ liệu trực tiếp về sprint, điểm nghẽn, khối lượng công việc, hoạt động gần đây và tài liệu.',
      );
  String get aiPromptSprintRisk => tr(
        'Summarize sprint risk & blockers',
        'Tóm tắt rủi ro sprint & điểm nghẽn',
      );
  String get aiPromptStandup => tr(
        'Draft today\'s standup from recent activity',
        'Soạn báo cáo standup hôm nay từ hoạt động gần đây',
      );
  String get aiPromptWorkload => tr(
        'Check team workload balance',
        'Kiểm tra phân bổ khối lượng công việc',
      );
  String get aiPromptDocs => tr(
        'Summarize project documents',
        'Tóm tắt các tài liệu dự án',
      );
  String get aiChatInputHint => tr(
        'Ask about sprint blockers, standups, workloads, or issues...',
        'Hỏi về rủi ro sprint, standup, khối lượng công việc hoặc issue...',
      );
  String get aiSend => tr('Send', 'Gửi');
  String get aiThinking => tr('Analyzing project context...', 'Đang phân tích dữ liệu dự án...');
  String get aiReferencedIssues => tr('Referenced issues', 'Issue liên quan');
  String get aiTriageInputLabel => tr(
        'Paste meeting notes, bug reports, or feature ideas',
        'Dán ghi chú cuộc họp, báo cáo lỗi hoặc ý tưởng tính năng',
      );
  String get aiTriageInputHint => tr(
        'Example:\n- Urgent: fix login redirect loop on Safari\n- Allow exporting sprint burndown to CSV\n- Add keyboard shortcut help modal',
        'Ví dụ:\n- Khẩn: sửa lỗi vòng lặp đăng nhập trên Safari\n- Cho phép xuất biểu đồ burndown ra CSV\n- Thêm bảng hướng dẫn phím tắt',
      );
  String get aiTargetSprintLabel => tr('Target destination', 'Đích tạo issue');
  String get aiGenerateProposals => tr('Generate Issue Proposals', 'Tạo đề xuất Issue');
  String get aiGeneratingProposals => tr('Drafting proposals...', 'Đang tạo đề xuất...');
  String get aiApproveCreate => tr('Approve & Create', 'Duyệt & Tạo');
  String get aiCreateAll => tr('Create All', 'Tạo tất cả');
  String get aiCreatedBadge => tr('Created', 'Đã tạo');
  String get aiDismiss => tr('Dismiss', 'Bỏ qua');
  String get aiViewerReadOnlyNotice => tr(
        'Read-only mode: Member role or higher is required to create or update issues.',
        'Chế độ chỉ xem: Cần quyền Member trở lên để tạo hoặc cập nhật issue.',
      );
  String get aiAuditDescription => tr(
        'Scan open backlog and sprint issues for missing descriptions, acceptance criteria, story point estimates, or labels.',
        'Quét các issue đang mở để phát hiện thiếu mô tả, tiêu chí nghiệm thu, ước lượng điểm hoặc nhãn.',
      );
  String get aiScanBacklog => tr('Scan Backlog', 'Quét Backlog');
  String get aiScanningBacklog => tr('Auditing backlog...', 'Đang kiểm tra backlog...');
  String get aiApplyPatch => tr('Apply Patch', 'Áp dụng cập nhật');
  String get aiAppliedBadge => tr('Applied', 'Đã cập nhật');
  String get aiNoAuditGaps => tr(
        'All scanned open issues look well-structured!',
        'Tất cả issue đang mở đều đã đầy đủ thông tin!',
      );
  String get aiCurrentDescriptionLabel => tr('Current description', 'Mô tả hiện tại');
  String get aiSuggestedDescriptionLabel => tr('Suggested description', 'Mô tả đề xuất');
  String get aiTitleField => tr('Title', 'Tiêu đề');
  String get aiDescriptionField => tr('Description', 'Mô tả');
  String get aiTypeField => tr('Type', 'Loại');
  String get aiEstimateField => tr('Estimate (SP)', 'Ước lượng (SP)');
  String get aiOpenIssue => tr('Open issue', 'Mở issue');
  String get aiSlashHeader => tr('Commands', 'Lệnh nhanh');
  String get aiSlashHint => tr('↑↓ navigate · Tab insert · Enter run', '↑↓ di chuyển · Tab chèn · Enter chạy');
  String get aiSlashRiskDesc => tr(
        'Summarize active sprint risk, blockers & stale tasks',
        'Tóm tắt rủi ro sprint, điểm nghẽn & task tồn đọng',
      );
  String get aiSlashStandupDesc => tr(
        'Draft today\'s standup from recent project activity',
        'Soạn báo cáo standup hôm nay từ hoạt động gần đây',
      );
  String get aiSlashWorkloadDesc => tr(
        'Check team workload & story point balance',
        'Kiểm tra phân bổ khối lượng & điểm story point',
      );
  String get aiSlashDocsDesc => tr(
        'Summarize project documents & specs',
        'Tóm tắt tài liệu & đặc tả dự án',
      );
  String get aiSlashTriageDesc => tr(
        'Switch to Triage Notes or draft issues from text (/triage <notes>)',
        'Chuyển sang Tách Issue hoặc tạo đề xuất ngay (/triage <ghi chú>)',
      );
  String get aiSlashAuditDesc => tr(
        'Switch to Backlog Audit and scan open issues for gaps',
        'Chuyển sang Kiểm tra Backlog và quét issue thiếu thông tin',
      );
  String get aiSlashClearDesc => tr(
        'Clear the current Copilot chat session',
        'Xóa lịch sử phiên chat Copilot hiện tại',
      );
  String aiGapLabel(String gap) {
    switch (gap) {
      case 'missing_description':
        return tr('Short / Missing Description', 'Thiếu mô tả');
      case 'missing_acceptance_criteria':
        return tr('No Acceptance Criteria', 'Thiếu tiêu chí nghiệm thu');
      case 'missing_estimate':
        return tr('Missing Estimate', 'Chưa ước lượng');
      case 'missing_label':
        return tr('Missing Label', 'Thiếu nhãn');
      default:
        return gap;
    }
  }

  // Core Workspace Pages (Issue #186)
  String get myTasksSubtitle => tr(
        'Personal queue of issues assigned to you with inline status, priority & due date edits.',
        'Danh sách công việc được giao cho bạn với thao tác đổi trạng thái, ưu tiên & hạn chót trực tiếp.',
      );
  String get myTasksEmptyTitle => tr('No tasks assigned to you', 'Chưa có công việc nào được giao');
  String get myTasksEmptyDesc => tr(
        'Issues assigned to you will appear here grouped by status or due date.',
        'Các issue được giao cho bạn sẽ xuất hiện tại đây theo trạng thái hoặc hạn chót.',
      );
  String get scopeProject => tr('Current Project', 'Dự án hiện tại');
  String get scopeWorkspace => tr('All Workspace', 'Toàn Workspace');
  String get groupByStatus => tr('By Status', 'Theo trạng thái');
  String get groupByDueDate => tr('By Due Date', 'Theo hạn chót');
  String get dueOverdue => tr('Overdue', 'Quá hạn');
  String get dueToday => tr('Today', 'Hôm nay');
  String get dueUpcoming => tr('Upcoming', 'Sắp tới');
  String get dueNoDate => tr('No due date', 'Chưa có hạn');
  String get inboxEmptyTitle => tr('Your inbox is clear', 'Hộp thư của bạn trống');
  String get inboxEmptyDesc => tr(
        'Mentions, task assignments, comments, and status updates will show up here.',
        'Các lượt nhắc đến, công việc được giao, bình luận và cập nhật trạng thái sẽ hiển thị ở đây.',
      );
  String get initiativesSubtitle => tr(
        'Track Initiative → Epics → Issues hierarchy with automatic progress rollup.',
        'Theo dõi cấu trúc Initiative → Epic → Issue với thanh tiến độ tự động tính từ child tasks.',
      );
  String get initiativesEmptyTitle =>
      tr('No initiatives or epics yet', 'Chưa có Initiative hoặc Epic nào');
  String get initiativesEmptyDesc => tr(
        'Create an Initiative or Epic to organize deliverables and monitor completion percentage.',
        'Tạo Initiative hoặc Epic để phân cấp đầu việc và theo dõi phần trăm hoàn thành.',
      );
  String get roadmapEmptyTitle => tr('No roadmap items yet', 'Chưa có mục nào trên Roadmap');
  String get roadmapEmptyDesc => tr(
        'Add Epics or Milestones to visualize delivery timelines across weeks, months, and quarters.',
        'Thêm Epic hoặc Milestone để hiển thị lộ trình theo tuần, tháng và quý.',
      );
  String get membersSubtitle => tr(
        'Manage team roles, active task workload, and workspace invitations.',
        'Quản lý vai trò thành viên, số công việc đang phụ trách và lời mời tham gia.',
      );
  String get reportsSubtitle => tr(
        'Real-time burn-down, burn-up, sprint velocity, and team workload insights.',
        'Biểu đồ burn-down, burn-up, velocity qua các sprint và phân bổ công việc thực tế.',
      );
  String get reportsEmptyTitle => tr('No analytics data yet', 'Chưa có dữ liệu thống kê');
  String get reportsEmptyDesc => tr(
        'Create tasks and sprints in this project to generate burn-down, velocity, and workload charts.',
        'Tạo công việc và sprint trong dự án để hiển thị biểu đồ burn-down, velocity và workload.',
      );
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en' || locale.languageCode == 'vi';

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) => false;
}

extension AppLocalizationsContextX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
