import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/widgets/app_empty_state.dart';
import 'package:tarteeb/core/widgets/app_success_banner.dart';
import 'package:tarteeb/core/widgets/repository_state_view.dart';

void main() {
  for (final sliver in [false, true]) {
    testWidgets(
      'read transitions expose loading, empty, error and data (sliver=$sliver)',
      (tester) async {
        var retries = 0;
        Future<void> render(AsyncValue<List<String>> state) async {
          final view = RepositoryStateView<List<String>>(
            state: state,
            sliver: sliver,
            loadingLabel: 'Loading records',
            errorMessage: 'Records unavailable.',
            onRetry: () => retries++,
            isEmpty: (items) => items.isEmpty,
            empty: const AppEmptyState(message: 'No records yet.'),
            builder: (items) => sliver
                ? SliverToBoxAdapter(child: Text(items.single))
                : Text(items.single),
          );
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: sliver ? CustomScrollView(slivers: [view]) : view,
              ),
            ),
          );
          await tester.pump();
        }

        await render(const AsyncLoading());
        expect(find.text('Loading records'), findsOneWidget);
        await render(const AsyncData([]));
        expect(find.text('No records yet.'), findsOneWidget);
        final emptySemantics = tester
            .getSemantics(find.bySemanticsLabel('No records yet.'))
            .getSemanticsData();
        expect(emptySemantics.flagsCollection.isLiveRegion, isTrue);
        await render(
          AsyncError(
            const RepositoryFailure(FailureKind.network),
            StackTrace.empty,
          ),
        );
        expect(find.textContaining('Check your connection'), findsOneWidget);
        expect(find.text('No records yet.'), findsNothing);
        await tester.tap(find.text('Retry'));
        expect(retries, 1);
        var pendingRead = Completer<List<String>>();
        final provider = FutureProvider<List<String>>(
          (ref) => pendingRead.future,
          retry: (_, _) => null,
        );
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.listen(provider, (_, _) {});
        pendingRead.complete(['Saved record']);
        await container.read(provider.future);
        await render(container.read(provider));
        expect(find.text('Saved record'), findsOneWidget);
        // Riverpod retains previous data while refreshing; it must not mask status.
        pendingRead = Completer<List<String>>();
        container.invalidate(provider);
        await render(container.read(provider));
        expect(find.text('Loading records'), findsOneWidget);
        expect(find.text('Saved record'), findsNothing);
        pendingRead.completeError(StateError('private backend details'));
        await expectLater(container.read(provider.future), throwsStateError);
        await render(container.read(provider));
        expect(find.text('Records unavailable.'), findsOneWidget);
        expect(find.textContaining('private backend'), findsNothing);
        expect(find.text('Saved record'), findsNothing);
        await tester.pump(const Duration(milliseconds: 1));
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'success is accessible and dismissible at large text in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 650);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var dismissed = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(3)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: AppSuccessBanner(
                    message: 'Task marked completed.',
                    onDismiss: () => dismissed = true,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          tester
              .getSemantics(find.bySemanticsLabel('Task marked completed.'))
              .getSemanticsData()
              .flagsCollection
              .isLiveRegion,
          isTrue,
        );
        await tester.tap(find.byTooltip('Dismiss confirmation'));
        expect(dismissed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
