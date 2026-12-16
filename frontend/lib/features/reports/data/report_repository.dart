import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/workspace_api_endpoints.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/reports/domain/report_models.dart';

final Provider<ReportRepository> reportRepositoryProvider =
    Provider<ReportRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return ReportRepository(client);
});

class ReportRepository {
  final ApiClient _client;

  ReportRepository(this._client);

  Future<ProjectReportsModel> getProjectReports(
    String projectId, {
    String range = 'current_sprint',
    String? sprintId,
  }) async {
    final response = await _client.get<Map<String, dynamic>>(
      WorkspaceApiEndpoints.projectReports(projectId),
      queryParameters: {
        'range': range,
        if (sprintId != null && sprintId.isNotEmpty) 'sprint_id': sprintId,
      },
    );
    return ProjectReportsModel.fromJson(response.data!);
  }
}
