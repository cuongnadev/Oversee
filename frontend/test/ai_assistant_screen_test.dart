import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/enums/app_enums.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/secure_storage_service.dart';
import 'package:frontend/features/ai_assistant/data/ai_assistant_repository.dart';
import 'package:frontend/features/ai_assistant/domain/ai_assistant_models.dart';
import 'package:frontend/features/ai_assistant/presentation/ai_assistant_screen.dart';
import 'package:frontend/features/auth/application/auth_provider.dart';
import 'package:frontend/features/auth/application/auth_state.dart';
import 'package:frontend/features/auth/domain/user_model.dart';
import 'package:frontend/features/issue/data/issue_repository.dart';
import 'package:frontend/features/issue/domain/issue_model.dart';
import 'package:frontend/features/project/data/project_repository.dart';
import 'package:frontend/features/project/domain/project_member_model.dart';
import 'package:frontend/features/project/domain/project_model.dart';
import 'package:frontend/features/project/presentation/widgets/project_screen_scaffold.dart';
import 'package:frontend/features/sprint/data/sprint_repository.dart';
import 'package:frontend/features/sprint/domain/sprint_model.dart';
import 'package:frontend/features/workspace/application/workspace_provider.dart';
import 'package:frontend/features/workspace/domain/workspace_model.dart';

class _FakeAiAssistantRepository extends AiAssistantRepository {
  AiStatusModel statusToReturn;
  int chatCalls = 0;
  int triageCalls = 0;
  int auditCalls = 0;

  _FakeAiAssistantRepository({required this.statusToReturn})
      : super(ApiClient(Dio()));

  @override
  Future<AiStatusModel> getStatus(String projectId) async => statusToReturn;

  @override
  Future<AiChatResponseModel> chat(
    String projectId, {
    required String message,
    List<AiChatMessage> history = const [],
    String locale = 'en',
  }) async {
    chatCalls++;
    return const AiChatResponseModel(
      reply: 'Top blocker is **OVS-1** (Fix OAuth refresh).',
      referencedIssues: [
        AiReferencedIssue(
          id: 'issue-1',
          issueKey: 'OVS-1',
          title: 'Fix OAuth refresh',
          status: IssueStatus.inProgress,
          priority: IssuePriority.urgent,
        ),
      ],
      mode: 'llm',
      model: 'llama3.2',
    );
  }

  @override
  Future<AiTriageResponseModel> triageNotes(
    String projectId, {
    required String rawText,
    String? sprintId,
    String locale = 'en',
  }) async {
    triageCalls++;
    return AiTriageResponseModel(
      summary: 'Drafted 1 issue proposal.',
      mode: 'fallback',
      proposals: [
        AiIssueProposal(
          localId: 'p1',
          title: 'Fix Safari login loop',
          description: 'Resolve redirect loop.\n\n## Acceptance Criteria\n- [ ] Safari login succeeds',
          type: IssueType.bug,
          priority: IssuePriority.urgent,
          label: 'Frontend',
          estimate: 3.0,
          sprintId: sprintId,
          rationale: 'Critical auth bug.',
        ),
      ],
    );
  }

  @override
  Future<AiBacklogAuditResponseModel> auditBacklog(
    String projectId, {
    int maxItems = 8,
    String locale = 'en',
  }) async {
    auditCalls++;
    return const AiBacklogAuditResponseModel(
      summary: 'Found 1 issue with gaps.',
      auditedCount: 4,
      mode: 'fallback',
      suggestions: [
        AiBacklogAuditSuggestion(
          issueId: 'issue-3',
          issueKey: 'OVS-3',
          title: 'Export sprint velocity CSV',
          currentDescription: 'Users want CSV export.',
          currentPriority: IssuePriority.high,
          currentEstimate: 5.0,
          currentLabel: 'Frontend',
          gaps: ['missing_acceptance_criteria'],
          suggestedDescription:
              'Users want CSV export.\n\n## Acceptance Criteria\n- [ ] CSV downloads cleanly',
          suggestedEstimate: null,
          suggestedPriority: null,
          suggestedLabel: null,
          rationale: 'Adds missing AC while preserving description.',
        ),
      ],
    );
  }
}

class _FakeIssueRepository extends IssueRepository {
  int createCalls = 0;
  String? lastCreatedLabel;
  int updateCalls = 0;
  Map<String, dynamic> lastUpdateArgs = {};

  _FakeIssueRepository() : super(ApiClient(Dio()));

  @override
  Future<IssueModel> createIssue(
    String projectId, {
    required String title,
    String? description,
    IssueType type = IssueType.task,
    IssueStatus? status,
    IssuePriority priority = IssuePriority.medium,
    String? label,
    double? estimate,
    String? assigneeId,
    String? sprintId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    createCalls++;
    lastCreatedLabel = label;
    return IssueModel(
      id: 'created-issue-$createCalls',
      projectId: projectId,
      issueNumber: 10 + createCalls,
      title: title,
      description: description,
      type: type,
      status: status ?? IssueStatus.backlog,
      priority: priority,
      label: label,
      estimate: estimate,
      reporterId: 'user-1',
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
    updateCalls++;
    lastUpdateArgs = {
      'description': description,
      'estimate': estimate,
      'priority': priority,
      'label': label,
    };
    return IssueModel(
      id: issueId,
      projectId: 'proj-1',
      issueNumber: 3,
      title: 'Export sprint velocity CSV',
      description: description,
      type: IssueType.story,
      status: IssueStatus.backlog,
      priority: IssuePriority.high,
      label: 'Frontend',
      estimate: 5.0,
      reporterId: 'user-1',
    );
  }

  @override
  Future<IssueModel> getIssue(String issueId) async {
    return IssueModel(
      id: issueId,
      projectId: 'proj-1',
      issueNumber: 1,
      title: 'Fix OAuth refresh',
      description: 'OAuth refresh issue details',
      type: IssueType.bug,
      status: IssueStatus.inProgress,
      priority: IssuePriority.urgent,
      reporterId: 'user-1',
    );
  }
}

class _FakeProjectRepository extends ProjectRepository {
  final RoleType memberRole;

  _FakeProjectRepository({required this.memberRole}) : super(ApiClient(Dio()));

  @override
  Future<ProjectModel> getProject(String projectId) async {
    return ProjectModel(
      id: projectId,
      workspaceId: 'ws-1',
      name: 'Oversee AI',
      key: 'OVS',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
  }

  @override
  Future<List<ProjectMemberModel>> listProjectMembers(String projectId) async {
    return [
      ProjectMemberModel(
        id: 'pm-1',
        projectId: projectId,
        userId: 'user-1',
        role: memberRole,
      ),
    ];
  }
}

class _FakeSprintRepository extends SprintRepository {
  _FakeSprintRepository() : super(client: ApiClient(Dio()));

  @override
  Future<List<SprintModel>> listProjectSprints(
    String projectId, {
    SprintStatus? status,
  }) async {
    return [
      SprintModel(
        id: 'sprint-1',
        projectId: projectId,
        name: 'Sprint 4',
        status: SprintStatus.active,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    ];
  }
}

class _StaticAuthNotifier extends AuthNotifier {
  _StaticAuthNotifier(UserModel user)
      : super(
          SecureStorageService(),
          initialState: AuthState(
            status: AuthStatus.authenticated,
            user: user,
            accessToken: 'tok',
          ),
        );
}

Widget _buildTestHarness({
  required String projectId,
  required _FakeAiAssistantRepository aiRepo,
  required _FakeIssueRepository issueRepo,
  required RoleType role,
}) {
  const user = UserModel(
    id: 'user-1',
    email: 'dev@example.com',
    fullName: 'Dev User',
  );
  final workspace = WorkspaceModel(
    id: 'ws-1',
    name: 'Workspace',
    slug: 'workspace',
    ownerId: role == RoleType.owner ? 'user-1' : 'other-owner',
    userRole: role,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  return ProviderScope(
    overrides: [
      aiAssistantRepositoryProvider.overrideWithValue(aiRepo),
      issueRepositoryProvider.overrideWithValue(issueRepo),
      projectRepositoryProvider.overrideWithValue(_FakeProjectRepository(memberRole: role)),
      sprintRepositoryProvider.overrideWithValue(_FakeSprintRepository()),
      authNotifierProvider.overrideWith((_) => _StaticAuthNotifier(user)),
      currentWorkspaceProvider.overrideWithValue(workspace),
    ],
    child: MaterialApp(
      localizationsDelegates: const [AppLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      home: ProjectShellScope(
        child: Scaffold(
          body: AiAssistantScreen(workspaceId: 'ws-1', projectId: projectId),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('Copilot chat displays status pill, sends starter prompt, and shows verified issue chip',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final aiRepo = _FakeAiAssistantRepository(
      statusToReturn: const AiStatusModel(
        enabled: true,
        providerMode: 'llm',
        model: 'llama3.2',
        providerHost: 'localhost:11434',
        reachable: true,
        activeSprintName: 'Sprint 4',
        openIssuesCount: 5,
        blockerCount: 2,
        staleCount: 1,
        unestimatedBacklogCount: 1,
      ),
    );
    final issueRepo = _FakeIssueRepository();

    await tester.pumpWidget(
      _buildTestHarness(
        projectId: 'proj-chat',
        aiRepo: aiRepo,
        issueRepo: issueRepo,
        role: RoleType.member,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_provider_status_pill')), findsOneWidget);
    expect(find.textContaining('llama3.2'), findsOneWidget);
    expect(find.text('Summarize sprint risk & blockers'), findsOneWidget);

    await tester.tap(find.text('Summarize sprint risk & blockers'));
    await tester.pumpAndSettle();

    expect(aiRepo.chatCalls, 1);
    expect(find.byKey(const Key('ai_ref_chip_OVS-1')), findsOneWidget);
  });

  testWidgets('Triage Notes creates issue on Approve & Create for member', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final aiRepo = _FakeAiAssistantRepository(
      statusToReturn: const AiStatusModel(
        enabled: false,
        providerMode: 'fallback',
        model: 'llama3.2',
        providerHost: 'localhost:11434',
        reachable: false,
      ),
    );
    final issueRepo = _FakeIssueRepository();

    await tester.pumpWidget(
      _buildTestHarness(
        projectId: 'proj-triage',
        aiRepo: aiRepo,
        issueRepo: issueRepo,
        role: RoleType.member,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Triage Notes'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('ai_triage_notes_input')),
      '- Urgent: fix Safari login loop',
    );
    await tester.tap(find.byKey(const Key('ai_triage_generate_btn')));
    await tester.pumpAndSettle();

    expect(aiRepo.triageCalls, 1);
    expect(find.byKey(const Key('ai_approve_proposal_p1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai_approve_proposal_p1')));
    await tester.pumpAndSettle();

    expect(issueRepo.createCalls, 1);
    expect(issueRepo.lastCreatedLabel, 'Frontend');
    expect(find.textContaining('OVS-11'), findsOneWidget);
  });

  testWidgets('Backlog Audit applies non-destructive sparse patch and gates viewers read-only',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final aiRepo = _FakeAiAssistantRepository(
      statusToReturn: const AiStatusModel(
        enabled: false,
        providerMode: 'fallback',
        model: 'llama3.2',
        providerHost: 'localhost:11434',
        reachable: false,
      ),
    );
    final issueRepo = _FakeIssueRepository();

    // 1. Member applies sparse patch (only description changes; estimate/priority/label omitted)
    await tester.pumpWidget(
      _buildTestHarness(
        projectId: 'proj-audit-member',
        aiRepo: aiRepo,
        issueRepo: issueRepo,
        role: RoleType.member,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Backlog Audit'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('ai_scan_backlog_btn')));
    await tester.pumpAndSettle();

    expect(aiRepo.auditCalls, 1);
    expect(find.text('OVS-3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai_apply_patch_issue-3')));
    await tester.pumpAndSettle();

    expect(issueRepo.updateCalls, 1);
    expect(issueRepo.lastUpdateArgs['description'], contains('Acceptance Criteria'));
    expect(issueRepo.lastUpdateArgs['estimate'], isNull);
    expect(issueRepo.lastUpdateArgs['priority'], isNull);
    expect(issueRepo.lastUpdateArgs['label'], isNull);

    // 2. Viewer sees read-only banner and disabled Apply Patch button
    await tester.pumpWidget(
      _buildTestHarness(
        projectId: 'proj-audit-viewer',
        aiRepo: aiRepo,
        issueRepo: issueRepo,
        role: RoleType.viewer,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Backlog Audit'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Read-only mode'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai_scan_backlog_btn')));
    await tester.pumpAndSettle();

    final applyBtn = tester.widget<FilledButton>(
      find.byKey(const Key('ai_apply_patch_issue-3')),
    );
    expect(applyBtn.onPressed, isNull);
  });

  testWidgets('Slash commands execute /risk, /clear, /triage <notes>, and /audit end-to-end',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final aiRepo = _FakeAiAssistantRepository(
      statusToReturn: const AiStatusModel(
        enabled: true,
        providerMode: 'llm',
        model: 'llama3.2',
        providerHost: 'localhost:11434',
        reachable: true,
      ),
    );
    final issueRepo = _FakeIssueRepository();

    await tester.pumpWidget(
      _buildTestHarness(
        projectId: 'proj-slash-exec',
        aiRepo: aiRepo,
        issueRepo: issueRepo,
        role: RoleType.member,
      ),
    );
    await tester.pumpAndSettle();

    final input = find.byKey(const Key('ai_chat_input'));

    // 1. Type "/risk" and press Enter -> dispatches risk chat prompt
    await tester.tap(input);
    await tester.enterText(input, '/risk');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(aiRepo.chatCalls, 1);
    expect(find.byKey(const Key('ai_ref_chip_OVS-1')), findsOneWidget);

    // 2. Type "/clear" and press Enter -> clears chat back to welcome starter state
    await tester.tap(input);
    await tester.enterText(input, '/clear');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_ref_chip_OVS-1')), findsNothing);
    expect(find.text('Ask anything about this project'), findsOneWidget);

    // 3. Type "/triage - Fix Safari login loop" -> switches to Triage & generates proposals
    await tester.tap(input);
    await tester.enterText(input, '/triage - Fix Safari login loop');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(aiRepo.triageCalls, 1);
    expect(find.byKey(const Key('ai_approve_proposal_p1')), findsOneWidget);

    // 4. Switch back to Copilot, type "/audit" + Enter -> switches to Audit & scans backlog
    await tester.tap(find.text('Copilot'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai_chat_input')));
    await tester.enterText(find.byKey(const Key('ai_chat_input')), '/audit');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(aiRepo.auditCalls, 1);
    expect(find.text('OVS-3'), findsOneWidget);
  });
}
