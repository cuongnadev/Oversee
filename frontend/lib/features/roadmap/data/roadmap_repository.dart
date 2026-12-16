import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/workspace_api_endpoints.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/roadmap/domain/roadmap_models.dart';

final Provider<RoadmapRepository> roadmapRepositoryProvider =
    Provider<RoadmapRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return RoadmapRepository(client);
});

class RoadmapRepository {
  final ApiClient _client;

  RoadmapRepository(this._client);

  Future<InitiativesHierarchyModel> getInitiativesHierarchy(String projectId) async {
    final response = await _client.get<Map<String, dynamic>>(
      WorkspaceApiEndpoints.projectInitiativesHierarchy(projectId),
    );
    return InitiativesHierarchyModel.fromJson(response.data!);
  }

  Future<void> createInitiative(
    String projectId, {
    required String name,
    String? description,
    InitiativeStatus status = InitiativeStatus.planned,
    String? color,
    DateTime? startDate,
    DateTime? targetDate,
  }) async {
    await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.projectInitiatives(projectId),
      data: {
        'name': name.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'status': status.value,
        if (color != null) 'color': color,
        if (startDate != null) 'start_date': startDate.toUtc().toIso8601String(),
        if (targetDate != null) 'target_date': targetDate.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> updateInitiative(
    String initiativeId, {
    String? name,
    String? description,
    InitiativeStatus? status,
    DateTime? startDate,
    DateTime? targetDate,
  }) async {
    await _client.patch<Map<String, dynamic>>(
      WorkspaceApiEndpoints.initiativeById(initiativeId),
      data: {
        if (name != null) 'name': name.trim(),
        if (description != null) 'description': description.trim(),
        if (status != null) 'status': status.value,
        if (startDate != null) 'start_date': startDate.toUtc().toIso8601String(),
        if (targetDate != null) 'target_date': targetDate.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> deleteInitiative(String initiativeId) async {
    await _client.delete<void>(WorkspaceApiEndpoints.initiativeById(initiativeId));
  }

  Future<RoadmapDataModel> getRoadmap(String projectId) async {
    final response = await _client.get<Map<String, dynamic>>(
      WorkspaceApiEndpoints.projectRoadmap(projectId),
    );
    return RoadmapDataModel.fromJson(response.data!);
  }

  Future<MilestoneModel> createMilestone(
    String projectId, {
    required String name,
    String? description,
    required DateTime targetDate,
    MilestoneStatus status = MilestoneStatus.planned,
    String? epicId,
  }) async {
    final response = await _client.post<Map<String, dynamic>>(
      WorkspaceApiEndpoints.projectMilestones(projectId),
      data: {
        'name': name.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'target_date': targetDate.toUtc().toIso8601String(),
        'status': status.value,
        if (epicId != null && epicId.isNotEmpty) 'epic_id': epicId,
      },
    );
    return MilestoneModel.fromJson(response.data!);
  }

  Future<MilestoneModel> updateMilestone(
    String milestoneId, {
    String? name,
    String? description,
    DateTime? targetDate,
    MilestoneStatus? status,
  }) async {
    final response = await _client.patch<Map<String, dynamic>>(
      WorkspaceApiEndpoints.milestoneById(milestoneId),
      data: {
        if (name != null) 'name': name.trim(),
        if (description != null) 'description': description.trim(),
        if (targetDate != null) 'target_date': targetDate.toUtc().toIso8601String(),
        if (status != null) 'status': status.value,
      },
    );
    return MilestoneModel.fromJson(response.data!);
  }

  Future<void> deleteMilestone(String milestoneId) async {
    await _client.delete<void>(WorkspaceApiEndpoints.milestoneById(milestoneId));
  }
}
