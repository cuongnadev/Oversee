import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:frontend/core/l10n/app_localizations.dart';

enum AiSlashCommandId {
  risk,
  standup,
  workload,
  docs,
  triage,
  audit,
  clear,
}

class AiSlashCommand extends Equatable {
  final AiSlashCommandId id;
  final String trigger;
  final String? argumentHint;
  final IconData icon;

  const AiSlashCommand({
    required this.id,
    required this.trigger,
    this.argumentHint,
    required this.icon,
  });

  String get commandText => '/$trigger';
  String get insertionText => '/$trigger ';

  String description(AppLocalizations l10n) {
    switch (id) {
      case AiSlashCommandId.risk:
        return l10n.aiSlashRiskDesc;
      case AiSlashCommandId.standup:
        return l10n.aiSlashStandupDesc;
      case AiSlashCommandId.workload:
        return l10n.aiSlashWorkloadDesc;
      case AiSlashCommandId.docs:
        return l10n.aiSlashDocsDesc;
      case AiSlashCommandId.triage:
        return l10n.aiSlashTriageDesc;
      case AiSlashCommandId.audit:
        return l10n.aiSlashAuditDesc;
      case AiSlashCommandId.clear:
        return l10n.aiSlashClearDesc;
    }
  }

  static const List<AiSlashCommand> all = [
    AiSlashCommand(
      id: AiSlashCommandId.risk,
      trigger: 'risk',
      icon: Icons.warning_amber_rounded,
    ),
    AiSlashCommand(
      id: AiSlashCommandId.standup,
      trigger: 'standup',
      icon: Icons.summarize_outlined,
    ),
    AiSlashCommand(
      id: AiSlashCommandId.workload,
      trigger: 'workload',
      icon: Icons.people_outline_rounded,
    ),
    AiSlashCommand(
      id: AiSlashCommandId.docs,
      trigger: 'docs',
      icon: Icons.description_outlined,
    ),
    AiSlashCommand(
      id: AiSlashCommandId.triage,
      trigger: 'triage',
      argumentHint: '<notes>',
      icon: Icons.playlist_add_rounded,
    ),
    AiSlashCommand(
      id: AiSlashCommandId.audit,
      trigger: 'audit',
      icon: Icons.fact_check_outlined,
    ),
    AiSlashCommand(
      id: AiSlashCommandId.clear,
      trigger: 'clear',
      icon: Icons.delete_sweep_outlined,
    ),
  ];

  /// Returns matching commands while the user is typing a leading `/command`
  /// token (before any whitespace). Returns empty when popup should stay closed.
  static List<AiSlashCommand> matchInput(String rawInput) {
    if (!rawInput.startsWith('/')) return const [];
    if (rawInput.contains(RegExp(r'\s'))) return const [];

    final query = rawInput.substring(1).toLowerCase();
    if (query.isEmpty) return all;

    final prefixMatches = <AiSlashCommand>[];
    final containsMatches = <AiSlashCommand>[];
    for (final cmd in all) {
      if (cmd.trigger.startsWith(query)) {
        prefixMatches.add(cmd);
      } else if (cmd.trigger.contains(query)) {
        containsMatches.add(cmd);
      }
    }
    return [...prefixMatches, ...containsMatches];
  }

  /// Parses a submitted slash command (e.g. `/risk` or `/triage fix login bug`).
  static ParsedSlashCommand? parse(String rawInput) {
    final trimmed = rawInput.trim();
    if (!trimmed.startsWith('/')) return null;

    final withoutSlash = trimmed.substring(1);
    if (withoutSlash.isEmpty) return null;

    final splitIdx = withoutSlash.indexOf(RegExp(r'\s'));
    final trigger = (splitIdx == -1 ? withoutSlash : withoutSlash.substring(0, splitIdx))
        .toLowerCase();
    final args = splitIdx == -1 ? '' : withoutSlash.substring(splitIdx).trim();

    for (final cmd in all) {
      if (cmd.trigger == trigger) {
        return ParsedSlashCommand(command: cmd, arguments: args);
      }
    }
    return null;
  }

  @override
  List<Object?> get props => [id, trigger, argumentHint, icon];
}

class ParsedSlashCommand extends Equatable {
  final AiSlashCommand command;
  final String arguments;

  const ParsedSlashCommand({
    required this.command,
    this.arguments = '',
  });

  @override
  List<Object?> get props => [command, arguments];
}
