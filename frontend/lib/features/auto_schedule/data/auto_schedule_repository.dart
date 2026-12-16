import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/workspace_api_endpoints.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/auto_schedule/domain/auto_schedule_models.dart';

final Provider<AutoScheduleRepository> autoScheduleRepositoryProvider =
    Provider<AutoScheduleRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return AutoScheduleRepository(client);
});

class AutoScheduleRepository {
  final ApiClient _client;

  AutoScheduleRepository(this._client);

  Future<AutoSchedulePreviewResult> previewSchedule(
    String projectId, {
    required AutoScheduleMode mode,
    DateTime? startDate,
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.projectAutoSchedulePreview(projectId),
      data: {
        'mode': mode.apiValue,
        if (startDate != null)
          'start_date': _formatIsoDate(startDate),
      },
    );
    return AutoSchedulePreviewResult.fromJson(response.data!);
  }

  Future<AutoScheduleApplyResult> applySchedule(
    String projectId, {
    required List<AutoScheduleChange> changes,
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.projectAutoScheduleApply(projectId),
      data: {
        'items': changes.map((c) => c.toApplyJson()).toList(),
      },
    );
    return AutoScheduleApplyResult.fromJson(response.data!);
  }

  static String _formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
