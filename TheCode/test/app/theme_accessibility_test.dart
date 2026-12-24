import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/theme/app_theme.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_repository.dart';

import '../support/task_repository.dart';

import '../support/navigation.dart';

class _RetryRepository extends ReadOnlyTaskRepository {
  final first = Completer<List<Task>>();
  var requests = 0;

  @override
  Future<List<Task>> fetchTasks(TaskMode mode) {
    requests++;
    return requests == 1 ? first.future : Future.value([]);
  }
}

Future<Widget> _app(
  TaskRepository repository, {
  ThemeMode mode = ThemeMode.system,
}) async => ProviderScope(
  overrides: [taskRepositoryProvider.overrideWithValue(repository)],
  child: TarteebApp(
    themeMode: mode,
    navigation: await readyNavigation(),
    initialLocation: '/campus/tasks',
  ),
);

void _viewport(WidgetTester tester, Size size, double scale) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

// Overflow exceptions alone miss silently truncated or height-clipped text.
void _expectFullParagraphs(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  )) {
    expect(paragraph.didExceedMaxLines, isFalse);
    final painter = TextPainter(
      text: paragraph.text,
      textDirection: paragraph.textDirection,
      textScaler: paragraph.textScaler,
      strutStyle: paragraph.strutStyle,
      textHeightBehavior: paragraph.textHeightBehavior,
      locale: paragraph.locale,
    )..layout(maxWidth: paragraph.constraints.maxWidth);
    expect(
      paragraph.size.height + 0.01,
      greaterThanOrEqualTo(painter.height),
      reason: paragraph.text.toPlainText(),
    );
    painter.dispose();
  }
}

void main() {
  testWidgets('system brightness updates the shared app theme', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(await _app(InMemoryTaskRepository([])));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).colorScheme,
      AppTheme.light.colorScheme,
    );
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).colorScheme,
      AppTheme.dark.colorScheme,
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final scenario in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 2.0),
      (const Size(320, 568), 3.0),
      (const Size(568, 320), 3.0),
    ]) {
      final (size, scale) = scenario;
      testWidgets(
        '${mode.name} $size at ${scale}x: both modes wrap long titles',
        (tester) async {
          _viewport(tester, size, scale);
          const title =
              'Prepare a detailed plan for the coming week and review '
              'all outstanding tasks with the study group';
          await tester.pumpWidget(
            await _app(
              InMemoryTaskRepository([
                for (final taskMode in TaskMode.values)
                  Task(
                    id: taskMode.name,
                    title: '$title ${taskMode.name}',
                    mode: taskMode,
                  ),
              ]),
              mode: mode,
            ),
          );
          await tester.pumpAndSettle();
          for (final source in TaskMode.values) {
            final text = find.text('$title ${source.name}');
            await tester.scrollUntilVisible(
              text,
              150,
              scrollable: find.byType(Scrollable).first,
            );
            await Scrollable.ensureVisible(
              tester.element(text),
              alignment: 0.5,
            );
            await tester.pumpAndSettle();
            final theme = Theme.of(tester.element(text));
            expect(
              tester.widget<Text>(text).style,
              theme.textTheme.titleMedium!.copyWith(
                fontWeight: FontWeight.w600,
              ),
            );
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: text, matching: find.byType(RichText)),
            );
            expect(paragraph.textScaler.scale(16), 16 * scale);
            _expectFullParagraphs(tester);
            expect(
              tester
                  .getRect(find.byType(CustomScrollView))
                  .overlaps(tester.getRect(text)),
              isTrue,
            );
          }
        },
      );
    }

    testWidgets(
      '${mode.name} 3x: loading, retry and empty states remain usable',
      (tester) async {
        _viewport(tester, const Size(320, 568), 3);
        final repository = _RetryRepository();
        await tester.pumpWidget(await _app(repository, mode: mode));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.scrollUntilVisible(
          find.byType(CircularProgressIndicator),
          100,
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        _expectFullParagraphs(tester);
        repository.first.completeError(StateError('Test error'));
        await tester.pumpAndSettle();
        _expectFullParagraphs(tester);
        await tester.ensureVisible(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Retry').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(repository.requests, 4);
        await tester.scrollUntilVisible(
          find.text('No tasks to show'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('No tasks to show'), findsOneWidget);
        _expectFullParagraphs(tester);
      },
    );
  }
}
