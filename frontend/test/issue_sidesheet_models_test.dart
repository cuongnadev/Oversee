import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/issue/application/issue_detail_provider.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_activity_model.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/issue/domain/issue_sidesheet_models.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_member_model.dart';

class _FakeSideSheetIssueRepo implements IssueRepository {
  late IssueModel issue;
  List<IssueModel> subIssues = [];
  List<IssueModel> projectEpics = [];
  List<IssueCommentModel> comments = [];
  List<IssueLinkModel> links = [];
  List<IssueAttachmentModel> attachments = [];
  List<IssueActivityModel> activities = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<IssueModel> getIssue(String issueId) async => issue;

  @override
  Future<List<IssueModel>> listSubIssues(String issueId) async => List.from(subIssues);

  @override
  Future<List<IssueActivityModel>> listIssueActivities(String issueId) async => List.from(activities);

  @override
  Future<IssuePageModel> listProjectIssues(
    String projectId, {
    int page = 1,
    int pageSize = 100,
    String? search,
    IssuePriority? priority,
    IssueType? type,
    IssueStatus? status,
    String? sort,
  }) async {
    final items = type == IssueType.epic ? projectEpics : [issue, ...projectEpics];
    return IssuePageModel(
      items: items,
      total: items.length,
      page: 1,
      pageSize: pageSize,
      totalPages: 1,
    );
  }

  @override
  Future<IssueModel> updateIssue(
    String issueId, {
    String? title,
    String? description,
    IssueType? type,
    IssueStatus? status,
    IssuePriority? priority,
    String? label,
    bool clearLabel = false,
    String? parentId,
    bool clearParent = false,
    double? estimate,
    String? assigneeId,
    String? sprintId,
    bool clearSprint = false,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
  }) async {
    issue = issue.copyWith(
      title: title,
      description: description,
      type: type,
      status: status,
      priority: priority,
      label: label,
      clearLabel: clearLabel,
      parentId: parentId,
      clearParent: clearParent,
      estimate: estimate,
      assigneeId: assigneeId,
      sprintId: sprintId,
      clearSprint: clearSprint,
      startDate: startDate,
      clearStartDate: clearStartDate,
      endDate: endDate,
      clearEndDate: clearEndDate,
    );
    return issue;
  }

  @override
  Future<void> deleteIssue(String issueId) async {
    subIssues.removeWhere((s) => s.id == issueId);
  }

  @override
  Future<List<IssueCommentModel>> listIssueComments(String issueId) async => List.from(comments);

  @override
  Future<IssueCommentModel> createIssueComment(String issueId, String body) async {
    final created = IssueCommentModel(
      id: 'c-${comments.length + 1}',
      issueId: issueId,
      authorId: 'u-1',
      body: body,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      author: const UserModel(id: 'u-1', email: 'u1@test.dev', fullName: 'Minh Tuan'),
    );
    comments.add(created);
    return created;
  }

  @override
  Future<void> deleteIssueComment(String issueId, String commentId) async {
    comments.removeWhere((c) => c.id == commentId);
  }

  @override
  Future<({bool isWatching, int watcherCount})> watchIssue(String issueId) async {
    issue = issue.copyWith(isWatching: true, watcherCount: issue.watcherCount + 1);
    return (isWatching: true, watcherCount: issue.watcherCount);
  }

  @override
  Future<({bool isWatching, int watcherCount})> unwatchIssue(String issueId) async {
    final next = (issue.watcherCount - 1).clamp(0, 999);
    issue = issue.copyWith(isWatching: false, watcherCount: next);
    return (isWatching: false, watcherCount: next);
  }

  @override
  Future<List<IssueLinkModel>> listIssueLinks(String issueId) async => List.from(links);

  @override
  Future<IssueLinkModel> createIssueLink(
    String issueId, {
    required IssueLinkType linkType,
    String? targetIssueId,
    String? url,
    String? title,
  }) async {
    final created = IssueLinkModel(
      id: 'l-${links.length + 1}',
      issueId: issueId,
      targetIssueId: targetIssueId,
      linkType: linkType,
      url: url,
      title: title,
      createdBy: 'u-1',
      createdAt: DateTime.now(),
    );
    links.add(created);
    return created;
  }

  @override
  Future<void> deleteIssueLink(String issueId, String linkId) async {
    links.removeWhere((l) => l.id == linkId);
  }

  @override
  Future<List<IssueAttachmentModel>> listIssueAttachments(String issueId) async =>
      List.from(attachments);

  @override
  Future<IssueAttachmentModel> createIssueAttachment(
    String issueId, {
    required String fileName,
    required String fileUrl,
    String? mimeType,
    int? fileSize,
  }) async {
    final created = IssueAttachmentModel(
      id: 'a-${attachments.length + 1}',
      issueId: issueId,
      uploadedBy: 'u-1',
      fileName: fileName,
      fileUrl: fileUrl,
      mimeType: mimeType,
      fileSize: fileSize,
      createdAt: DateTime.now(),
    );
    attachments.add(created);
    return created;
  }

  @override
  Future<void> deleteIssueAttachment(String issueId, String attachmentId) async {
    attachments.removeWhere((a) => a.id == attachmentId);
  }
}

class _FakeProjectRepo implements ProjectRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<ProjectMemberModel>> listProjectMembers(String projectId) async => [];
}

void main() {
  test('IssueModel parses label, reporter, watcherCount, isWatching from JSON', () {
    final model = IssueModel.fromJson(const {
      'id': 'iss-1',
      'project_id': 'proj-1',
      'issue_number': 108,
      'title': 'Responsive mobile layout',
      'type': 'task',
      'status': 'in_review',
      'priority': 'medium',
      'label': 'Frontend',
      'reporter_id': 'u-rep',
      'reporter': {
        'id': 'u-rep',
        'email': 'lp@oversee.dev',
        'full_name': 'Linh Phuong',
      },
      'watcher_count': 3,
      'is_watching': true,
    });

    expect(model.label, 'Frontend');
    expect(model.reporter?.fullName, 'Linh Phuong');
    expect(model.watcherCount, 3);
    expect(model.isWatching, isTrue);
  });

  test('IssueDetailNotifier handles label, epic, comments, watch, links, attachments, and subtask deletion',
      () async {
    final repo = _FakeSideSheetIssueRepo()
      ..issue = const IssueModel(
        id: 'iss-1',
        projectId: 'proj-1',
        issueNumber: 108,
        title: 'Responsive mobile layout',
        reporterId: 'u-rep',
      )
      ..subIssues = [
        const IssueModel(
          id: 'sub-1',
          projectId: 'proj-1',
          issueNumber: 109,
          title: 'Write tests',
          type: IssueType.subtask,
          parentId: 'iss-1',
          reporterId: 'u-rep',
        ),
      ]
      ..projectEpics = const [
        IssueModel(
          id: 'epic-1',
          projectId: 'proj-1',
          issueNumber: 1,
          title: 'Design System',
          type: IssueType.epic,
          reporterId: 'u-rep',
        ),
      ];

    final notifier = IssueDetailNotifier(
      projectId: 'proj-1',
      initialIssue: repo.issue,
      issueRepository: repo,
      projectRepository: _FakeProjectRepo(),
    );

    await notifier.loadDetails();
    expect(notifier.state.epics.length, 1);

    // Label set & clear
    expect(await notifier.updateLabel('Frontend'), isTrue);
    expect(notifier.state.issue.label, 'Frontend');
    expect(await notifier.updateLabel(null), isTrue);
    expect(notifier.state.issue.label, isNull);

    // Epic set & clear
    expect(await notifier.updateEpic('epic-1'), isTrue);
    expect(notifier.state.issue.parentId, 'epic-1');
    expect(await notifier.updateEpic(null), isTrue);
    expect(notifier.state.issue.parentId, isNull);

    // Watch toggle
    expect(await notifier.toggleWatch(), isTrue);
    expect(notifier.state.issue.isWatching, isTrue);
    expect(notifier.state.issue.watcherCount, 1);
    expect(await notifier.toggleWatch(), isTrue);
    expect(notifier.state.issue.isWatching, isFalse);

    // Comments add & delete
    expect(await notifier.addComment('Hello world'), isTrue);
    expect(notifier.state.comments.length, 1);
    expect(await notifier.deleteComment(notifier.state.comments.first.id), isTrue);
    expect(notifier.state.comments, isEmpty);

    // Links add & delete
    expect(
      await notifier.addLink(
        linkType: IssueLinkType.external,
        url: 'https://figma.com/design/abc',
        title: 'Figma',
      ),
      isTrue,
    );
    expect(notifier.state.links.length, 1);
    expect(await notifier.deleteLink(notifier.state.links.first.id), isTrue);
    expect(notifier.state.links, isEmpty);

    // Attachments add & delete
    expect(
      await notifier.addAttachment(
        fileName: 'spec.pdf',
        fileUrl: 'https://example.com/spec.pdf',
      ),
      isTrue,
    );
    expect(notifier.state.attachments.length, 1);
    expect(await notifier.deleteAttachment(notifier.state.attachments.first.id), isTrue);
    expect(notifier.state.attachments, isEmpty);

    // Delete subtask
    expect(await notifier.deleteSubTask('sub-1'), isTrue);
    expect(notifier.state.subIssues, isEmpty);
  });
}
