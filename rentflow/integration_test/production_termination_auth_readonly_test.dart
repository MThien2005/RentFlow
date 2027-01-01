import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/contract/presentation/bloc/contract_termination_cubit.dart';
import 'package:rentflow/features/contract/presentation/pages/contract_termination_page.dart';
import 'package:rentflow/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Production session opens real termination preview without writes',
    (tester) async {
      const enabled = bool.fromEnvironment(
        'PRODUCTION_READONLY_TERMINATION_TEST',
        defaultValue: false,
      );
      if (!enabled) return;

      const contractId = String.fromEnvironment(
        'PRODUCTION_READONLY_CONTRACT_ID',
      );
      expect(contractId, isNotEmpty);
      await FirebaseEnvironment.initialize();
      expect(FirebaseEnvironment.environment, 'production');
      expect(FirebaseEnvironment.app.options.projectId, 'rentflow-2026');
      final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
      final user = auth.currentUser;
      expect(
        user,
        isNotNull,
        reason: 'Sign in as Owner on this Simulator first.',
      );
      final idToken = await user!.getIdToken(true);
      expect(idToken, isNotEmpty);

      final me = await _getAuthMe(idToken!);
      expect(
        me.status,
        HttpStatus.ok,
        reason: me.errorCode ?? 'auth/me failed',
      );
      expect(me.role, 'OWNER');

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator.pushNamed(AppRoutes.contractDetails, arguments: contractId);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text('Chi tiết hợp đồng'), findsOneWidget);

      final button = find.byKey(const Key('contractTerminationOpenButton'));
      expect(button, findsOneWidget);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();

      final page = find.byType(ContractTerminationPage);
      final deadline = DateTime.now().add(const Duration(seconds: 45));
      while (DateTime.now().isBefore(deadline) &&
          (page.evaluate().isEmpty ||
              tester.element(page).read<ContractTerminationCubit>().state
                  is ContractTerminationLoading)) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(page, findsOneWidget);
      final state = tester.element(page).read<ContractTerminationCubit>().state;
      expect(state, isA<ContractTerminationReady>(), reason: '$state');
      expect(find.text('Thông tin thanh lý'), findsOneWidget);
    },
  );
}

Future<_AuthMeResult> _getAuthMe(String token) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(
      Uri.parse('${FirebaseEnvironment.apiBaseUrl}/api/auth/me'),
    );
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(const Duration(seconds: 20));
    final decoded =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    final data = decoded['data'];
    final error = decoded['error'];
    return _AuthMeResult(
      response.statusCode,
      data is Map<String, dynamic> ? data['role'] as String? : null,
      error is Map<String, dynamic> ? error['code'] as String? : null,
    );
  } finally {
    client.close(force: true);
  }
}

class _AuthMeResult {
  const _AuthMeResult(this.status, this.role, this.errorCode);
  final int status;
  final String? role;
  final String? errorCode;
}
