import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';

import '../support/focus.dart';
import '../support/navigation.dart';

void main() {
  for (final mode in ['campus', 'personal']) {
    testWidgets(
      '$mode focus route is protected, restored and clears on logout',
      (tester) async {
        final navigation = testNavigation(
          auth: TestAuthSession(authenticated: false),
        );
        final model = FocusTimerViewModel(MemoryFocusTimers());
        addTearDown(model.dispose);
        await navigation.initialize();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              focusTimerViewModelProvider.overrideWithValue(model),
              focusSettingsProvider.overrideWith(
                (ref) async => FocusSettings.defaults,
              ),
            ],
            child: TarteebApp(
              navigation: navigation,
              initialLocation: '/$mode/focus',
              demoAccessEnabled: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(model.state.owner, isNull);
        expect(find.text('Sign in to Tarteeb'), findsOneWidget);
        await tapVisible(tester, find.text('Enter demo workspace'));
        final router =
            tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
                as GoRouter;
        expect(router.routeInformationProvider.value.uri.path, '/$mode/focus');
        expect(AppRoutes.destination('/$mode/focus'), '/$mode/focus');
        await tapVisible(tester, find.text('Start focus'));
        expect(model.state.timer!.mode.name, mode);
        await navigation.auth.signOut();
        await tester.pumpAndSettle();
        expect(model.state.owner, isNull);
        expect(model.state.timer, isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
