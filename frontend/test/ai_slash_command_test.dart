import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/features/ai_assistant/domain/ai_slash_command.dart';

void main() {
  group('AiSlashCommand.matchInput', () {
    test('returns all commands on bare slash', () {
      final matches = AiSlashCommand.matchInput('/');
      expect(matches.length, AiSlashCommand.all.length);
      expect(matches.first.id, AiSlashCommandId.risk);
    });

    test('filters by prefix first then substring', () {
      final rMatches = AiSlashCommand.matchInput('/r');
      expect(rMatches.first.id, AiSlashCommandId.risk);
      expect(rMatches.map((c) => c.id), containsAll([AiSlashCommandId.triage, AiSlashCommandId.clear]));

      final triMatches = AiSlashCommand.matchInput('/tri');
      expect(triMatches.map((c) => c.id).toList(), [AiSlashCommandId.triage]);
    });

    test('returns empty once whitespace appears or input does not start with slash', () {
      expect(AiSlashCommand.matchInput('hello /risk'), isEmpty);
      expect(AiSlashCommand.matchInput('/triage fix bug'), isEmpty);
      expect(AiSlashCommand.matchInput('/risk '), isEmpty);
      expect(AiSlashCommand.matchInput(''), isEmpty);
    });
  });

  group('AiSlashCommand.parse', () {
    test('parses exact slash command and optional arguments', () {
      final risk = AiSlashCommand.parse('/risk');
      expect(risk?.command.id, AiSlashCommandId.risk);
      expect(risk?.arguments, isEmpty);

      final triage = AiSlashCommand.parse('  /TRIAGE   - Fix Safari login  ');
      expect(triage?.command.id, AiSlashCommandId.triage);
      expect(triage?.arguments, '- Fix Safari login');
    });

    test('returns null for unknown commands or plain chat messages', () {
      expect(AiSlashCommand.parse('/unknown'), isNull);
      expect(AiSlashCommand.parse('Summarize sprint risk'), isNull);
      expect(AiSlashCommand.parse('/'), isNull);
    });
  });

  test('provides localized descriptions in EN and VI', () {
    const en = AppLocalizations(AppLocalizations.en);
    const vi = AppLocalizations(AppLocalizations.vi);
    for (final cmd in AiSlashCommand.all) {
      expect(cmd.description(en), isNotEmpty);
      expect(cmd.description(vi), isNotEmpty);
      expect(cmd.insertionText, '/${cmd.trigger} ');
    }
  });
}
