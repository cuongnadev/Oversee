import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/l10n/app_localizations.dart';
import 'package:frontend/features/ai_assistant/presentation/widgets/ai_copilot_chat_view.dart';

Widget _wrapCopilot({
  required Future<void> Function(String text) onSend,
}) {
  return MaterialApp(
    localizationsDelegates: const [AppLocalizations.delegate],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SizedBox(
        width: 900,
        height: 700,
        child: AiCopilotChatView(
          messages: const [],
          isSending: false,
          onSend: onSend,
          onOpenIssue: (_) async {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('typing "/" opens popup, arrow keys navigate with wrap, and Tab quick-inserts',
      (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(_wrapCopilot(onSend: (t) async => sent.add(t)));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const Key('ai_chat_input'));
    await tester.tap(inputFinder);
    await tester.pump();

    // Type "/" -> popup opens with /risk highlighted by default
    await tester.enterText(inputFinder, '/');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_slash_command_popup')), findsOneWidget);
    expect(find.byKey(const Key('ai_slash_selected_risk')), findsOneWidget);

    // ArrowDown moves selection to /standup
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.byKey(const Key('ai_slash_selected_standup')), findsOneWidget);

    // ArrowUp moves back to /risk, another ArrowUp wraps to /clear
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(find.byKey(const Key('ai_slash_selected_risk')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_slash_selected_clear')), findsOneWidget);

    // ArrowDown wraps back to /risk, ArrowDown once more -> /standup
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_slash_selected_standup')), findsOneWidget);

    // Tab quick-inserts "/standup " into the box and closes the popup while keeping focus
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    final textField = tester.widget<TextField>(inputFinder);
    expect(textField.controller!.text, '/standup ');
    expect(find.byKey(const Key('ai_slash_command_popup')), findsNothing);
    expect(textField.focusNode!.hasFocus, isTrue);
    expect(sent, isEmpty);
  });

  testWidgets('Escape dismisses popup and Enter runs selected filtered command', (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(_wrapCopilot(onSend: (t) async => sent.add(t)));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const Key('ai_chat_input'));
    await tester.tap(inputFinder);
    await tester.enterText(inputFinder, '/');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_slash_command_popup')), findsOneWidget);

    // Escape closes popup
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const Key('ai_slash_command_popup')), findsNothing);

    // Typing "/tri" re-opens and filters to /triage
    await tester.enterText(inputFinder, '/tri');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_slash_command_popup')), findsOneWidget);
    expect(find.byKey(const Key('ai_slash_selected_triage')), findsOneWidget);

    // Pressing Enter submits "/triage"
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(sent, ['/triage']);
  });

  testWidgets('clicking a command row inserts it into the input box', (tester) async {
    await tester.pumpWidget(_wrapCopilot(onSend: (_) async {}));
    await tester.pumpAndSettle();

    final inputFinder = find.byKey(const Key('ai_chat_input'));
    await tester.tap(inputFinder);
    await tester.enterText(inputFinder, '/');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('ai_slash_cmd_workload')));
    await tester.pumpAndSettle();

    final textField = tester.widget<TextField>(inputFinder);
    expect(textField.controller!.text, '/workload ');
    expect(find.byKey(const Key('ai_slash_command_popup')), findsNothing);
  });
}
