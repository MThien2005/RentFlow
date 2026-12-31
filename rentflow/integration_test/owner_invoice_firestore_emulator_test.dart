import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rentflow/app/router/app_router.dart';
import 'package:rentflow/app/router/app_routes.dart';
import 'package:rentflow/app/theme/app_theme.dart';
import 'package:rentflow/core/network/firebase_environment.dart';
import 'package:rentflow/features/auth/data/datasources/firebase_auth_data_source.dart';
import 'package:rentflow/features/auth/data/datasources/firestore_auth_data_source.dart';
import 'package:rentflow/features/auth/data/repositories/firebase_auth_repository.dart';
import 'package:rentflow/features/auth/domain/entities/auth_user.dart';
import 'package:rentflow/features/auth/domain/usecases/manage_auth_session.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_in_with_credentials.dart';
import 'package:rentflow/features/auth/domain/usecases/sign_out.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:rentflow/features/auth/presentation/bloc/auth_state.dart';
import 'package:rentflow/features/bill/data/repositories/firestore_owner_invoice_repository.dart';
import 'package:rentflow/features/bill/data/datasources/billing_api_data_source.dart';
import 'package:rentflow/features/bill/domain/entities/invoice_creation.dart';
import 'package:rentflow/features/bill/domain/repositories/invoice_creation_repository.dart';
import 'package:rentflow/features/bill/domain/repositories/owner_bill_repository.dart';
import 'package:rentflow/features/room/data/datasources/firestore_room_data_source.dart';
import 'package:rentflow/features/room/data/repositories/firestore_room_repository.dart';
import 'package:rentflow/features/room/domain/entities/room_records.dart';
import 'package:rentflow/features/room/presentation/bloc/room_cubit.dart';
import 'package:rentflow/features/utility/data/datasources/firestore_utility_rate_data_source.dart';
import 'package:rentflow/features/utility/data/repositories/firestore_utility_rate_repository.dart';
import 'package:rentflow/features/utility/domain/usecases/get_utility_rates.dart';
import 'package:rentflow/features/utility/domain/usecases/set_utility_rate.dart';
import 'package:rentflow/features/utility/domain/usecases/remove_utility_rate.dart';
import 'package:rentflow/features/utility/presentation/bloc/utility_rate_cubit.dart';
import 'package:rentflow/features/tenant/bill/data/repositories/firestore_tenant_bill_repository.dart';
import 'package:rentflow/features/notifications/data/repositories/firestore_notification_repository.dart';
import 'package:rentflow/features/notifications/domain/entities/in_app_notification.dart';

const authPort = int.fromEnvironment(
  'FIREBASE_AUTH_EMULATOR_PORT',
  defaultValue: 9099,
);
const firestorePort = int.fromEnvironment(
  'FIRESTORE_EMULATOR_PORT',
  defaultValue: 8089,
);

Object _restValue(Object? value) {
  if (value == null) return {'nullValue': null};
  if (value is String) return {'stringValue': value};
  if (value is bool) return {'booleanValue': value};
  if (value is int) return {'integerValue': '$value'};
  if (value is double) return {'doubleValue': value};
  if (value is Timestamp) {
    return {'timestampValue': value.toDate().toUtc().toIso8601String()};
  }
  if (value is DateTime) {
    return {'timestampValue': value.toUtc().toIso8601String()};
  }
  if (value is List) {
    return {
      'arrayValue': {'values': value.map(_restValue).toList()},
    };
  }
  if (value is Map<String, dynamic>) {
    return {
      'mapValue': {
        'fields': value.map((key, item) => MapEntry(key, _restValue(item))),
      },
    };
  }
  throw ArgumentError.value(value, 'value', 'Unsupported emulator value');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Owner creates and reopens a Firestore invoice through AppRouter', (
    tester,
  ) async {
    if (!FirebaseEnvironment.useEmulators) {
      fail('This test requires FIREBASE_EMULATORS=true.');
    }
    await FirebaseEnvironment.initialize();
    expect(FirebaseEnvironment.app.options.projectId, 'demo-rentflow');
    final auth = FirebaseAuth.instanceFor(app: FirebaseEnvironment.app);
    final firestore = FirebaseFirestore.instanceFor(
      app: FirebaseEnvironment.app,
    );
    await auth.signOut();

    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    Future<int> adminGetStatus(String path) async {
      final request = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    Future<List<dynamic>> adminQuery(
      String collection,
      String field,
      String value,
    ) async {
      final request = await http.postUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents:runQuery',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'structuredQuery': {
            'from': [
              {'collectionId': collection},
            ],
            'where': {
              'fieldFilter': {
                'field': {'fieldPath': field},
                'op': 'EQUAL',
                'value': {'stringValue': value},
              },
            },
          },
        }),
      );
      final response = await request.close();
      final decoded = jsonDecode(await utf8.decodeStream(response));
      expect(response.statusCode, 200, reason: '$decoded');
      return decoded as List<dynamic>;
    }

    final suffix = DateTime.now().microsecondsSinceEpoch.toString();
    final email = 'invoice-owner-$suffix@example.invalid';
    const password = 'Owner-invoice-test-password-42!';
    await auth.createUserWithEmailAndPassword(email: email, password: password);
    await auth.currentUser!.sendEmailVerification();
    final codesRequest = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final codesResponse = await codesRequest.close();
    expect(codesResponse.statusCode, 200);
    final payload =
        jsonDecode(await utf8.decodeStream(codesResponse))
            as Map<String, dynamic>;
    final codes = (payload['oobCodes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    await auth.applyActionCode(
      codes.lastWhere((item) => item['email'] == email)['oobCode'] as String,
    );
    await auth.currentUser!.reload();
    await auth.currentUser!.getIdToken(true);
    final uid = auth.currentUser!.uid;

    Map<String, Object?> string(String value) => {'stringValue': value};
    Map<String, Object?> boolean(bool value) => {'booleanValue': value};
    Map<String, Object?> integer(int value) => {
      'integerValue': value.toString(),
    };
    Map<String, Object?> nullValue() => {'nullValue': null};
    Map<String, Object?> timestamp(DateTime value) => {
      'timestampValue': value.toUtc().toIso8601String(),
    };
    Future<void> seed(String path, Map<String, Object?> fields) async {
      final documentUri =
          Uri.parse(
            'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/$path',
          ).replace(
            queryParameters: {
              'updateMask.fieldPaths': fields.keys.toList(growable: false),
            },
          );
      final request = await http.patchUrl(documentUri);
      request.headers.set('Authorization', 'Bearer owner');
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'fields': fields}));
      final response = await request.close();
      expect(
        response.statusCode,
        200,
        reason: await utf8.decodeStream(response),
      );
    }

    final now = DateTime.now();
    final start = DateTime(now.year, now.month);
    final period = '${start.month.toString().padLeft(2, '0')}/${start.year}';
    final propertyId = 'invoice-home-$suffix';
    final roomId = 'invoice-room-$suffix';
    final partialRoomId = 'invoice-partial-period-room-$suffix';
    final tenantId = 'invoice-tenant-$suffix';
    const tenantUserDocumentId = 'shared-tenant-user-document';
    final contractId = 'invoice-contract-$suffix';
    final serviceId = 'invoice-internet-$suffix';
    final serviceApplicationId = 'invoice-internet-application-$suffix';
    final readingPeriodKey =
        '${start.year}${start.month.toString().padLeft(2, '0')}';
    final electricityReadingId = '${roomId}_${readingPeriodKey}_ELECTRICITY';
    final waterReadingId = '${roomId}_${readingPeriodKey}_WATER';
    final electricityRateId = 'invoice-electricity-rate-$suffix';
    final waterRateId = 'invoice-water-rate-$suffix';

    await seed('Users/$uid', {
      'user_id': string(uid),
      'firebase_uid': string(uid),
      'email': string(email),
      'full_name': string('Invoice Owner'),
      'phone_number': string(''),
      'role': string('OWNER'),
      'account_status': string('ACTIVE'),
    });
    await seed('AuthUidMappings/$uid', {
      'user_document_id': string(uid),
      'user_id': string(uid),
    });
    await seed('Properties/$propertyId', {
      'owner_id': string(uid),
      'property_name': string('Invoice Test Home'),
      'address': string('Emulator'),
      'contact_info': {
        'mapValue': {'fields': {}},
      },
      'note': string(''),
      'property_status': string('ACTIVE'),
      'floor_count': integer(3),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seed('Rooms/$roomId', {
      'property_id': string(propertyId),
      'room_number': string('INV-A01'),
      'floor': integer(1),
      'area': {'doubleValue': 30.0},
      'base_rent': integer(777777),
      'room_status': string('OCCUPIED'),
      'note': string(''),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seed('Tenants/$tenantId', {
      'tenant_id': string(tenantId),
      'owner_id': string(uid),
      'full_name': string('Tenant Invoice Emulator'),
      'phone_number': string('0901234567'),
      'email': string(''),
      'user_id': string(tenantUserDocumentId),
      'link_status': string('LINKED'),
    });
    // Create and map the real Emulator Tenant before issuing the first
    // invoice. The Hybrid API validates both Users and AuthUidMappings in its
    // transaction; a bare Tenant business record is intentionally insufficient.
    final tenantApp = await Firebase.initializeApp(
      name: 'tenant-payment-$suffix',
      options: FirebaseEnvironment.app.options,
    );
    final tenantAuth = FirebaseAuth.instanceFor(app: tenantApp)
      ..useAuthEmulator('127.0.0.1', authPort);
    final tenantFirestore = FirebaseFirestore.instanceFor(app: tenantApp)
      ..useFirestoreEmulator('127.0.0.1', firestorePort);
    const paymentTenantPassword = 'Cash-payment-tenant-password-42!';
    final paymentTenantEmail = 'cash-payment-tenant-$suffix@example.invalid';
    await tenantAuth.createUserWithEmailAndPassword(
      email: paymentTenantEmail,
      password: paymentTenantPassword,
    );
    await tenantAuth.currentUser!.sendEmailVerification();
    final paymentOobResponse = await http.getUrl(
      Uri.parse(
        'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
      ),
    );
    final paymentOobResult = await paymentOobResponse.close();
    final paymentOobCodes =
        (jsonDecode(await utf8.decodeStream(paymentOobResult))
                as Map<String, dynamic>)['oobCodes']
            as List<dynamic>;
    final paymentOobCode =
        paymentOobCodes.cast<Map<String, dynamic>>().lastWhere(
              (item) => item['email'] == paymentTenantEmail,
            )['oobCode']
            as String;
    await tenantAuth.applyActionCode(paymentOobCode);
    await tenantAuth.currentUser!.reload();
    await tenantAuth.currentUser!.getIdToken(true);
    final paymentTenantUid = tenantAuth.currentUser!.uid;
    await seed('Users/$tenantUserDocumentId', {
      'user_id': string(tenantUserDocumentId),
      'firebase_uid': string(paymentTenantUid),
      'email': string(paymentTenantEmail),
      'full_name': string('Cash Payment Tenant'),
      'phone_number': string(''),
      'role': string('TENANT'),
      'account_status': string('ACTIVE'),
    });
    await seed('AuthUidMappings/$paymentTenantUid', {
      'user_document_id': string(tenantUserDocumentId),
      'user_id': string(tenantUserDocumentId),
    });
    await seed('Contracts/$contractId', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(roomId),
      'tenant_id': string(tenantId),
      'representative_tenant_id': string(tenantId),
      'contract_status': string('ACTIVE'),
      'start_date': timestamp(DateTime.utc(2020)),
      'move_in_date': timestamp(DateTime.utc(2020)),
      'end_date': timestamp(DateTime.utc(2035)),
      'move_out_date': {'nullValue': null},
      'monthly_rent': integer(1234567),
      'deposit_amount': integer(500000),
      'note': string(''),
      'created_by': string(uid),
      'signed_at': timestamp(DateTime.utc(2020)),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    Future<void> seedBillingSummary(String id) =>
        seed('ContractBillingSummaries/$id', {
          'contract_id': string(id),
          'owner_id': string(uid),
          'unpaid_invoice_count': integer(0),
          'initialized': boolean(true),
          'schema_version': integer(2),
          'updated_at': timestamp(now),
          'last_operation_type': string('MIGRATION'),
          'last_operation_id': string('invoice-test-summary-$suffix'),
          'last_invoice_id': string(''),
        });
    await seedBillingSummary(contractId);
    await seed('Rooms/$partialRoomId', {
      'property_id': string(propertyId),
      'room_number': string('INV-PARTIAL'),
      'floor': integer(1),
      'area': {'doubleValue': 30.0},
      'base_rent': integer(777777),
      'room_status': string('OCCUPIED'),
      'note': string(''),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seed('Contracts/invoice-partial-contract-$suffix', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(partialRoomId),
      'tenant_id': string(tenantId),
      'representative_tenant_id': string(tenantId),
      'contract_status': string('ACTIVE'),
      'start_date': timestamp(DateTime(start.year, start.month, 15)),
      'move_in_date': timestamp(DateTime(start.year, start.month, 15)),
      'end_date': timestamp(DateTime.utc(2035)),
      'move_out_date': {'nullValue': null},
      'monthly_rent': integer(1234567),
      'deposit_amount': integer(500000),
      'note': string(''),
      'created_by': string(uid),
      'signed_at': timestamp(DateTime.utc(2020)),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seedBillingSummary('invoice-partial-contract-$suffix');
    final partialElectricityReadingId =
        '${partialRoomId}_${readingPeriodKey}_ELECTRICITY';
    final partialWaterReadingId = '${partialRoomId}_${readingPeriodKey}_WATER';
    await seed('UtilityReadings/$partialElectricityReadingId', {
      'room_id': string(partialRoomId),
      'property_id': string(propertyId),
      'billing_period': string(period),
      'utility_type': string('ELECTRICITY'),
      'unit': string('kWh'),
      'reading_status': string('CONFIRMED'),
      'previous_reading': integer(20),
      'current_reading': integer(25),
      'recorded_at': timestamp(DateTime.utc(2020)),
      'recorded_by': string(uid),
      'confirmed_by': string(uid),
    });
    await seed('UtilityReadings/$partialWaterReadingId', {
      'room_id': string(partialRoomId),
      'property_id': string(propertyId),
      'billing_period': string(period),
      'utility_type': string('WATER'),
      'unit': string('m³'),
      'reading_status': string('CONFIRMED'),
      'previous_reading': integer(10),
      'current_reading': integer(12),
      'recorded_at': timestamp(DateTime.utc(2020)),
      'recorded_by': string(uid),
      'confirmed_by': string(uid),
    });
    await seed('ContractRoomLocks/$roomId', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(roomId),
      'contract_id': string(contractId),
      'updated_at': timestamp(now),
    });
    await seed('Services/$serviceId', {
      'owner_id': string(uid),
      'created_by': string(uid),
      'service_name': string('Internet'),
      'pricing_type': string('FIXED'),
      'price': integer(25000),
      'unit': string('tháng'),
      'description': string(''),
      'service_status': string('ACTIVE'),
      'scope_type': string('SELECTED_ROOMS'),
      'property_ids': {
        'arrayValue': {'values': []},
      },
      'room_ids': {
        'arrayValue': {
          'values': [string(roomId)],
        },
      },
      'created_at': timestamp(now),
      'updated_at': timestamp(now),
    });
    await seed('AppliedServices/$serviceApplicationId', {
      'service_id': string(serviceId),
      'property_id': string(propertyId),
      'room_id': string(roomId),
      'price': integer(27000),
      'effective_from': timestamp(start),
      'effective_to': {'nullValue': null},
    });
    await seed('UtilityReadings/$electricityReadingId', {
      'room_id': string(roomId),
      'property_id': string(propertyId),
      'billing_period': string(period),
      'period_month': string(start.month.toString().padLeft(2, '0')),
      'period_year': string('${start.year}'),
      'period_start': timestamp(DateTime.utc(start.year, start.month)),
      'utility_type': string('ELECTRICITY'),
      'unit': string('kWh'),
      'reading_status': string('CONFIRMED'),
      'previous_reading': integer(100),
      'current_reading': integer(110),
      'previous_reading_id': {'nullValue': null},
      'recorded_at': timestamp(DateTime.utc(2020)),
      'recorded_by': string(uid),
      'confirmed_by': string(uid),
    });
    await seed('UtilityReadings/$waterReadingId', {
      'room_id': string(roomId),
      'property_id': string(propertyId),
      'billing_period': string(period),
      'period_month': string(start.month.toString().padLeft(2, '0')),
      'period_year': string('${start.year}'),
      'period_start': timestamp(DateTime.utc(start.year, start.month)),
      'utility_type': string('WATER'),
      'unit': string('m³'),
      'reading_status': string('CONFIRMED'),
      'previous_reading': integer(50),
      'current_reading': integer(52),
      'previous_reading_id': {'nullValue': null},
      'recorded_at': timestamp(DateTime.utc(2020)),
      'recorded_by': string(uid),
      'confirmed_by': string(uid),
    });
    await seed('UtilityReadingLocks/${roomId}_ELECTRICITY', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(roomId),
      'utility_type': string('ELECTRICITY'),
      'current_reading_id': string(electricityReadingId),
      'updated_at': timestamp(now),
    });
    await seed('UtilityReadingLocks/${roomId}_WATER', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(roomId),
      'utility_type': string('WATER'),
      'current_reading_id': string(waterReadingId),
      'updated_at': timestamp(now),
    });
    await seed('UtilityRates/$electricityRateId', {
      'property_id': string(propertyId),
      'utility_type': string('ELECTRICITY'),
      'unit': string('kWh'),
      'unit_price': integer(3500),
      'effective_from': timestamp(DateTime.utc(2020)),
      'effective_to': {'nullValue': null},
      'created_by': string(uid),
    });
    await seed('UtilityRates/$waterRateId', {
      'property_id': string(propertyId),
      'utility_type': string('WATER'),
      'unit': string('m³'),
      'unit_price': integer(15000),
      'effective_from': timestamp(DateTime.utc(2020)),
      'effective_to': {'nullValue': null},
      'created_by': string(uid),
    });

    final roomDataSource = FirestoreRoomDataSource(firestore, auth);
    final repository = FirestoreOwnerInvoiceRepository(
      firestore,
      auth,
      roomDataSource,
      billingApi: FirebaseEnvironment.useHybridBillingApi
          ? BillingApiDataSource(
              auth: auth,
              baseUrl: FirebaseEnvironment.apiBaseUrl,
            )
          : null,
    );
    final initialCatalog = await repository.getCatalog(
      propertyId: propertyId,
      periodStart: start,
    );
    expect(
      initialCatalog.rooms.map((detail) => detail.room.id),
      contains(roomId),
    );
    expect(
      initialCatalog.rooms.map((detail) => detail.room.id),
      contains(partialRoomId),
    );
    expect(
      initialCatalog.utilityChargesByRoomId[roomId]
          ?.map((charge) => charge.type)
          .toSet(),
      containsAll({InvoiceChargeType.electricity, InvoiceChargeType.water}),
      reason:
          'The seeded current-period confirmed readings and matching rates '
          'must be visible to the Owner repository before AppRouter starts.',
    );
    expect(
      initialCatalog.warnings
          .where(
            (warning) =>
                warning.startsWith('Tiền thuê phòng INV-PARTIAL sẽ tính theo'),
          )
          .isEmpty,
      isTrue,
    );
    final partialRentDays = DateTime(start.year, start.month + 1, 0).day - 14;
    expect(initialCatalog.rentDaysByRoomId[partialRoomId], partialRentDays);
    expect(
      initialCatalog.rentVndByRoomId[partialRoomId],
      1234567 * partialRentDays ~/ DateTime(start.year, start.month + 1, 0).day,
    );
    final expectedPartialRent =
        1234567 *
        partialRentDays ~/
        DateTime(start.year, start.month + 1, 0).day;
    expect(initialCatalog.rentVndByRoomId[partialRoomId], expectedPartialRent);
    final partialInvoice = await repository.createInvoice(
      InvoiceCreationRequest(
        roomId: partialRoomId,
        propertyId: propertyId,
        billingPeriod: period,
        dueDate: DateTime(start.year, start.month + 1, 5),
        serviceQuantities: const {},
      ),
    );
    expect(partialInvoice.charges.first.amount, expectedPartialRent);
    expect(
      partialInvoice.charges.first.description,
      contains('Theo ngày thực tế'),
    );
    expect(
      partialInvoice.charges.first.description,
      contains(
        '$partialRentDays/${DateTime(start.year, start.month + 1, 0).day} ngày',
      ),
    );

    // Verify the real Firestore repository can issue an invoice using direct,
    // invoice-scoped utility prices without utility Services or applications.
    final directRoomId = 'invoice-direct-price-room-$suffix';
    final directContractId = 'invoice-direct-price-contract-$suffix';
    final directServiceId = 'invoice-direct-internet-$suffix';
    final directApplicationId = 'invoice-direct-internet-application-$suffix';
    await seed('Rooms/$directRoomId', {
      'property_id': string(propertyId),
      'room_number': string('INV-DIRECT'),
      'floor': integer(1),
      'area': {'doubleValue': 30.0},
      'base_rent': integer(6500000),
      'room_status': string('OCCUPIED'),
      'note': string(''),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seed('Contracts/$directContractId', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(directRoomId),
      'tenant_id': string(tenantId),
      'representative_tenant_id': string(tenantId),
      'contract_status': string('ACTIVE'),
      'start_date': timestamp(DateTime.utc(2020)),
      'move_in_date': timestamp(DateTime.utc(2020)),
      'end_date': timestamp(DateTime.utc(2035)),
      'move_out_date': {'nullValue': null},
      'monthly_rent': integer(6500000),
      'deposit_amount': integer(0),
      'note': string(''),
      'created_by': string(uid),
      'signed_at': timestamp(DateTime.utc(2020)),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seedBillingSummary(directContractId);
    await seed('Services/$directServiceId', {
      'owner_id': string(uid),
      'created_by': string(uid),
      'service_name': string('Internet'),
      'pricing_type': string('FIXED'),
      'price': integer(175000),
      'unit': string('tháng'),
      'description': string(''),
      'service_status': string('ACTIVE'),
      'scope_type': string('SELECTED_ROOMS'),
      'property_ids': {
        'arrayValue': {'values': []},
      },
      'room_ids': {
        'arrayValue': {
          'values': [string(directRoomId)],
        },
      },
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seed('AppliedServices/$directApplicationId', {
      'service_id': string(directServiceId),
      'property_id': string(propertyId),
      'room_id': string(directRoomId),
      'price': integer(175000),
      'effective_from': timestamp(DateTime.utc(2020)),
      'effective_to': {'nullValue': null},
    });
    final directInvoice = await repository.createInvoice(
      InvoiceCreationRequest(
        roomId: directRoomId,
        propertyId: propertyId,
        billingPeriod: period,
        dueDate: DateTime(start.year, start.month + 1, 5),
        serviceQuantities: const {},
        electricityMode: InvoiceElectricityBillingMode.byPerson,
        waterMode: InvoiceWaterBillingMode.fixedPerRoom,
        electricityPersonCount: 2,
        electricityUnitPrice: 31000,
        waterUnitPrice: 85000,
        manualCharges: const [
          InvoiceManualCharge(
            id: 'one-off-cleaning',
            kind: InvoiceManualChargeKind.surcharge,
            name: 'Phí vệ sinh',
            amountVnd: 100000,
          ),
          InvoiceManualCharge(
            id: 'first-month-support',
            kind: InvoiceManualChargeKind.discount,
            name: 'Hỗ trợ tháng đầu',
            amountVnd: 300000,
          ),
        ],
      ),
    );
    expect(
      directInvoice.charges.map((charge) => charge.amount),
      containsAll([62000, 85000]),
    );
    expect(
      directInvoice.charges.any(
        (charge) =>
            charge.manualChargeKind == 'DISCOUNT' && charge.amount == 300000,
      ),
      isTrue,
    );
    final directInvoiceId =
        '${directRoomId}_${start.year}${start.month.toString().padLeft(2, '0')}';
    final directDetails = await firestore
        .collection('InvoiceDetails')
        .where('invoice_id', isEqualTo: directInvoiceId)
        .get();
    expect(
      directDetails.docs.any(
        (doc) =>
            doc.data()['utility_price_source'] == 'OWNER_INVOICE_INPUT' &&
            doc.data()['utility_type'] == 'ELECTRICITY' &&
            doc.data()['unit_price'] == 31000 &&
            doc.data()['amount'] == 62000,
      ),
      isTrue,
    );
    expect(
      directDetails.docs.any(
        (doc) =>
            doc.data()['charge_kind'] == 'SURCHARGE' &&
            doc.data()['description'] == 'Phí vệ sinh' &&
            doc.data()['amount'] == 100000,
      ),
      isTrue,
    );
    expect(
      directDetails.docs.any(
        (doc) =>
            doc.data()['charge_kind'] == 'DISCOUNT' &&
            doc.data()['description'] == 'Hỗ trợ tháng đầu' &&
            doc.data()['amount'] == -300000,
      ),
      isTrue,
    );

    expect(
      await adminGetStatus('Services/invoice-direct-price-room-$suffix'),
      404,
    );
    final directApplications = await adminQuery(
      'AppliedServices',
      'room_id',
      directRoomId,
    );
    final persistedDirectApplications = directApplications
        .where((row) => row.containsKey('document'))
        .map((row) => row['document'] as Map<String, dynamic>)
        .toList(growable: false);
    expect(persistedDirectApplications, hasLength(1));
    final appliedServiceFields =
        persistedDirectApplications.single['fields'] as Map<String, dynamic>;
    expect(appliedServiceFields['service_id']?['stringValue'], directServiceId);

    // Set January's contract utility tariffs after the December invoices so
    // this AppRouter flow matches the reported production reproduction values.
    await seed('UtilityRates/$electricityRateId', {
      'effective_to': timestamp(DateTime.utc(2027, 1, 1)),
    });
    await seed('UtilityRates/$waterRateId', {
      'effective_to': timestamp(DateTime.utc(2027, 1, 1)),
    });
    await seed('UtilityRates/invoice-direct-electricity-january-$suffix', {
      'property_id': string(propertyId),
      'utility_type': string('ELECTRICITY'),
      'unit': string('kWh'),
      'unit_price': integer(3800),
      'effective_from': timestamp(DateTime.utc(2027, 1, 1)),
      'effective_to': {'nullValue': null},
      'created_by': string(uid),
    });
    await seed('UtilityRates/invoice-direct-water-january-$suffix', {
      'property_id': string(propertyId),
      'utility_type': string('WATER'),
      'unit': string('m³'),
      'unit_price': integer(20000),
      'effective_from': timestamp(DateTime.utc(2027, 1, 1)),
      'effective_to': {'nullValue': null},
      'created_by': string(uid),
    });

    final authRepository = FirebaseAuthRepository(
      FirebaseAuthDataSource(auth),
      FirestoreAuthDataSource(firestore),
    );
    final authCubit = AuthCubit(
      signIn: SignInWithCredentials(authRepository),
      signOut: SignOut(authRepository),
      session: ManageAuthSession(authRepository),
    );
    await authCubit.start();
    expect(authCubit.state, isA<AuthAuthenticated>());
    expect(authCubit.currentUser?.role, UserRole.owner);
    addTearDown(authCubit.close);
    addTearDown(auth.signOut);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<OwnerBillRepository>.value(value: repository),
          RepositoryProvider<InvoiceCreationRepository>.value(
            value: repository,
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => RoomCubit(FirestoreRoomRepository(roomDataSource)),
            ),
            BlocProvider(
              create: (_) {
                final repository = FirestoreUtilityRateRepository(
                  FirestoreUtilityRateDataSource(
                    firestore,
                    auth,
                    roomDataSource,
                  ),
                );
                return UtilityRateCubit(
                  getRates: GetUtilityRates(repository),
                  setRate: SetUtilityRate(repository),
                  removeRate: RemoveUtilityRate(repository),
                );
              },
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            onGenerateRoute: AppRouter(authCubit: authCubit).onGenerateRoute,
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    final scaffoldMessenger = tester.state<ScaffoldMessengerState>(
      find.byType(ScaffoldMessenger),
    );
    navigator.pushNamed(AppRoutes.roomDetails, arguments: roomId);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Phòng INV-A01'), findsOneWidget);
    final roomInvoiceAction = find.text('Tạo hóa đơn').last;
    await tester.ensureVisible(roomInvoiceAction);
    await tester.tap(roomInvoiceAction);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Tạo hóa đơn'), findsOneWidget);
    Future<void> tapVisible(Finder finder) async {
      final scrollable = find.ancestor(
        of: finder,
        matching: find.byType(Scrollable),
      );
      if (scrollable.evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(
          finder,
          220,
          scrollable: scrollable.first,
          maxScrolls: 12,
        );
      } else {
        await tester.ensureVisible(finder);
      }
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final roomDropdown = find.byType(DropdownButtonFormField<String>).first;
    await tapVisible(roomDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-A01').last);
    await tester.pumpAndSettle();
    await tapVisible(find.text('Tiếp tục').last);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is TextField && widget.controller?.text == '100',
      ),
      findsOneWidget,
      reason:
          'Invoice step did not load the selected room utility data. '
          'fields=${tester.widgetList<TextField>(find.byType(TextField)).map((field) => field.controller?.text).toList()} '
          'labels=${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).whereType<String>().toList()}',
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is TextField && widget.controller?.text == '110',
      ),
      findsOneWidget,
      reason:
          'Invoice step should prefill the saved current electricity reading',
    );
    expect(find.text('Tiêu thụ: 10 kWh'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is TextField && widget.controller?.text == '50',
      ),
      findsOneWidget,
    );
    expect(find.text('Tiêu thụ: 2 m³'), findsOneWidget);
    final electricityPreviousField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ trước' &&
          widget.decoration?.suffixText == 'kWh',
    );
    await tapVisible(electricityPreviousField);
    await tester.enterText(electricityPreviousField, '105');
    final electricityCurrentField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ này' &&
          widget.decoration?.suffixText == 'kWh',
    );
    await tester.enterText(electricityCurrentField, '115');
    final waterPreviousField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ trước' &&
          widget.decoration?.suffixText == 'm³',
    );
    await tester.enterText(waterPreviousField, '51');
    final waterCurrentField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ này' &&
          widget.decoration?.suffixText == 'm³',
    );
    await tester.enterText(waterCurrentField, '55');
    await tester.pumpAndSettle();
    expect(find.text('Tiêu thụ: 10 kWh'), findsOneWidget);
    expect(find.text('Tiêu thụ: 4 m³'), findsOneWidget);
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tapVisible(find.text('Tiếp tục').last);
    await tester.tap(find.text('Internet').first);
    await tester.pumpAndSettle();
    await tapVisible(find.text('Tiếp tục').last);
    expect(find.text('Tenant Invoice Emulator'), findsOneWidget);
    // The same amount is intentionally shown in the invoice summary and the
    // rent detail card on the preview page.
    expect(find.text('1.234.567 đ'), findsWidgets);
    expect(find.text('1.356.567 đ'), findsWidgets);
    final issueButton = find.ancestor(
      of: find.text('Tạo hóa đơn'),
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );
    await tapVisible(issueButton.last);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      find.textContaining('Không thể ghi chỉ số điện nước'),
      findsNothing,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .whereType<String>()
          .join(' | '),
    );
    expect(
      find.textContaining('Không thể tạo hóa đơn:'),
      findsNothing,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .whereType<String>()
          .join(' | '),
    );
    navigator.pushNamed(AppRoutes.bills);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Danh sách hóa đơn'), findsOneWidget);

    final invoiceId =
        '${roomId}_${start.year}${start.month.toString().padLeft(2, '0')}';
    await seed('TestFixtures/shared-owner-invoice', {
      'invoice_id': string(invoiceId),
      'tenant_email': string(paymentTenantEmail),
      'owner_email': string(email),
      'owner_user_id': string(uid),
      'contract_id': string(contractId),
      'property_id': string(propertyId),
      'room_id': string(roomId),
      'tenant_profile_id': string(tenantId),
      'tenant_user_document_id': string(tenantUserDocumentId),
    });
    final persisted = await firestore
        .collection('Invoices')
        .doc(invoiceId)
        .get();
    expect(persisted.data()?['total_amount'], 1356567);
    expect(persisted.data()?['contract_id'], contractId);
    expect(persisted.data()?['tenant_user_id'], tenantUserDocumentId);
    final lineSnapshots = await firestore
        .collection('InvoiceDetails')
        .where('invoice_id', isEqualTo: invoiceId)
        .get();
    final lineItems = lineSnapshots.docs.map((doc) => doc.data()).toList();
    expect(lineItems, hasLength(4));
    expect(
      lineItems.any(
        (line) =>
            line['previous_reading'] == 105 &&
            line['current_reading'] == 115 &&
            line['amount'] == 35000,
      ),
      isTrue,
    );
    expect(
      lineItems.any(
        (line) =>
            line['previous_reading'] == 51 &&
            line['current_reading'] == 55 &&
            line['amount'] == 60000,
      ),
      isTrue,
    );
    expect(
      (await firestore
              .collection('UtilityReadings')
              .doc(electricityReadingId)
              .get())
          .data()?['current_reading'],
      115,
    );
    expect(
      (await firestore
              .collection('UtilityReadingAdjustments')
              .doc('${electricityReadingId}_edit_000001')
              .get())
          .exists,
      isTrue,
      reason:
          'Editing an already-confirmed current-period reading must be audited',
    );
    expect(
      (await firestore
              .collection('UtilityReadingAdjustments')
              .doc('${waterReadingId}_edit_000001')
              .get())
          .exists,
      isTrue,
    );
    expect(lineSnapshots.docs, hasLength(4));

    // Reproduce January 2027 from the real invoice wizard: enter both meter
    // pairs directly, issue, then confirm the meter snapshots and invoice in
    // Firestore. No separate Room page or repository call is involved.
    navigator.pushNamed(
      AppRoutes.billCreate,
      arguments: InvoiceCreationRouteArguments(
        propertyId: propertyId,
        roomId: directRoomId,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final periodButton = find.text('Kỳ thanh toán');
    for (var attempt = 0; attempt < 30; attempt++) {
      await tester.pump(const Duration(milliseconds: 300));
      if (periodButton.evaluate().isNotEmpty) break;
    }
    expect(
      periodButton,
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .whereType<String>()
          .join(' | '),
    );
    await tapVisible(periodButton);
    final nextMonth = find.byTooltip('Next month');
    expect(nextMonth, findsOneWidget);
    await tester.tap(nextMonth);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tapVisible(find.text('Tiếp tục').last);
    final initialReadingFields = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số ban đầu',
    );
    final currentReadingFields = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Chỉ số kỳ này',
    );
    expect(initialReadingFields, findsNWidgets(2));
    expect(currentReadingFields, findsNWidgets(2));
    await tester.ensureVisible(initialReadingFields.first);
    await tester.enterText(initialReadingFields.first, '125');
    await tester.enterText(currentReadingFields.first, '200');
    await tester.ensureVisible(initialReadingFields.last);
    await tester.enterText(initialReadingFields.last, '10');
    await tester.enterText(currentReadingFields.last, '15');
    await tester.pumpAndSettle();
    await tapVisible(find.text('Tiếp tục').last);
    await tester.tap(find.text('Internet').last);
    await tester.pumpAndSettle();
    await tapVisible(find.text('Tiếp tục').last);
    expect(find.textContaining('Hóa đơn tháng 01/2027'), findsOneWidget);
    final januaryIssueButton = find.ancestor(
      of: find.text('Tạo hóa đơn'),
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );
    await tapVisible(januaryIssueButton.last);
    final januaryInvoiceId = '${directRoomId}_202701';
    final januaryPersisted = await firestore
        .collection('Invoices')
        .doc(januaryInvoiceId)
        .get();
    expect(januaryPersisted.exists, isTrue);
    expect(januaryPersisted.data()?['total_amount'], 7060000);
    final januaryCharges = await firestore
        .collection('InvoiceDetails')
        .where('invoice_id', isEqualTo: januaryInvoiceId)
        .get();
    expect(
      januaryCharges.docs.map((doc) => doc.data()['amount']).toSet(),
      containsAll([6500000, 285000, 100000, 175000]),
    );
    expect(
      januaryCharges.docs.any((doc) => doc.data().containsKey('charge_kind')),
      isFalse,
      reason: 'One-off December surcharge and discount must not recur.',
    );
    final januaryElectricity = await firestore
        .collection('UtilityReadings')
        .doc('${directRoomId}_202701_ELECTRICITY')
        .get();
    final januaryWater = await firestore
        .collection('UtilityReadings')
        .doc('${directRoomId}_202701_WATER')
        .get();
    expect(januaryElectricity.data()?['billing_period'], '01/2027');
    expect(januaryElectricity.data()?['reading_status'], 'CONFIRMED');
    expect(januaryElectricity.data()?['previous_reading'], 125);
    expect(januaryElectricity.data()?['current_reading'], 200);
    expect(januaryWater.data()?['billing_period'], '01/2027');
    expect(januaryWater.data()?['reading_status'], 'CONFIRMED');
    expect(januaryWater.data()?['previous_reading'], 10);
    expect(januaryWater.data()?['current_reading'], 15);
    await expectLater(
      repository.recordUtilityReadings(
        roomId: directRoomId,
        periodStart: DateTime.utc(2027, 1),
        electricityPreviousReading: 125,
        electricityCurrentReading: 200,
        waterPreviousReading: 10,
        waterCurrentReading: 15,
      ),
      completes,
      reason:
          'An exact retry is idempotent and must not create duplicate meter documents.',
    );
    await expectLater(
      repository.recordUtilityReadings(
        roomId: directRoomId,
        periodStart: DateTime.utc(2027, 1),
        electricityPreviousReading: 125,
        electricityCurrentReading: 201,
        waterPreviousReading: 10,
        waterCurrentReading: 15,
      ),
      throwsA(isA<FirebaseException>()),
      reason:
          'Firestore Rules must reject changing a confirmed reading after invoice issuance.',
    );

    // Delete through the production AppRouter page, then recreate the same
    // room/period. The archive preserves the original invoice and line data,
    // while the deterministic active invoice ID becomes available again.
    await tester.tap(find.text(invoiceId.toUpperCase()).first);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Chi tiết hóa đơn'), findsOneWidget);
    await tapVisible(find.text('Xóa hóa đơn'));
    expect(find.text('Xác nhận xóa hóa đơn?'), findsOneWidget);
    await tester.tap(find.text('Xác nhận xóa'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      find.text('Danh sách hóa đơn'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .whereType<String>()
          .toSet()
          .join(' | '),
    );
    expect(find.text(invoiceId.toUpperCase()), findsNothing);
    expect(await adminGetStatus('Invoices/$invoiceId'), 404);
    expect(await adminGetStatus('InvoiceDetails/${invoiceId}_0'), 404);
    expect(await adminGetStatus('Notifications/${invoiceId}_OWNER'), 404);
    expect(await adminGetStatus('Notifications/${invoiceId}_TENANT'), 404);
    expect(
      (await firestore
              .collection('UtilityReadings')
              .doc(electricityReadingId)
              .get())
          .exists,
      isTrue,
    );
    final deletionAudit = await adminQuery(
      'InvoiceDeletionAudits',
      'invoice_id',
      invoiceId,
    );
    expect(
      deletionAudit.where((row) => row.containsKey('document')),
      hasLength(1),
    );

    final recreated = await repository.createInvoice(
      InvoiceCreationRequest(
        roomId: roomId,
        propertyId: propertyId,
        billingPeriod: period,
        dueDate: DateTime.utc(start.year, start.month + 1, 5),
        serviceQuantities: {serviceId: 1},
        electricityUnitPrice: 3500,
        waterUnitPrice: 15000,
      ),
    );
    expect(recreated.id, invoiceId);
    expect(await adminGetStatus('Invoices/$invoiceId'), 200);
    expect(await adminGetStatus('Notifications/${invoiceId}_TENANT'), 200);

    await seed('Tenants/$tenantId', {
      'tenant_id': string(tenantId),
      'owner_id': string(uid),
      'full_name': string('Changed Tenant Name'),
      'phone_number': string('0901234567'),
      'email': string(''),
      'user_id': string(tenantUserDocumentId),
      'link_status': string('LINKED'),
    });
    await seed('UtilityRates/$electricityRateId', {
      'property_id': string(propertyId),
      'utility_type': string('ELECTRICITY'),
      'unit': string('kWh'),
      'unit_price': integer(99000),
      'effective_from': timestamp(DateTime.utc(2020)),
      'effective_to': {'nullValue': null},
      'created_by': string(uid),
    });
    await seed('Services/$serviceId', {
      'owner_id': string(uid),
      'created_by': string(uid),
      'service_name': string('Internet'),
      'pricing_type': string('FIXED'),
      'price': integer(99000),
      'unit': string('tháng'),
      'description': string(''),
      'service_status': string('ACTIVE'),
      'scope_type': string('SELECTED_ROOMS'),
      'property_ids': {
        'arrayValue': {'values': []},
      },
      'room_ids': {
        'arrayValue': {
          'values': [string(roomId)],
        },
      },
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.now()),
    });
    final invoice = await repository.getInvoice(invoiceId);
    expect(invoice?.total, 1356567);
    expect(invoice?.tenantName, 'Tenant Invoice Emulator');
    expect(
      invoice?.lines.singleWhere((line) => line.serviceId == serviceId).amount,
      27000,
    );
    final serviceLine = lineItems.singleWhere(
      (line) => line['service_id'] == serviceId,
    );
    expect(serviceLine['applied_service_id'], serviceApplicationId);
    expect(serviceLine['unit_price'], 27000);
    expect(
      invoice?.lines
          .singleWhere((line) => line.feeType.name == 'electricity')
          .unitPrice,
      3500,
    );

    final concurrentPropertyId = 'invoice-concurrent-home-$suffix';
    final concurrentRoomId = 'invoice-concurrent-room-$suffix';
    final concurrentTenantId = 'invoice-concurrent-tenant-$suffix';
    final concurrentContractId = 'invoice-concurrent-contract-$suffix';
    await seed('Properties/$concurrentPropertyId', {
      'owner_id': string(uid),
      'property_name': string('Invoice Concurrent Home'),
      'address': string('Emulator'),
      'contact_info': {
        'mapValue': {'fields': {}},
      },
      'note': string(''),
      'property_status': string('ACTIVE'),
      'floor_count': integer(2),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seed('Rooms/$concurrentRoomId', {
      'property_id': string(concurrentPropertyId),
      'room_number': string('INV-B01'),
      'floor': integer(1),
      'area': {'doubleValue': 25.0},
      'base_rent': integer(888888),
      'room_status': string('OCCUPIED'),
      'note': string(''),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    final concurrentReadingPeriodKey =
        '${start.year}${start.month.toString().padLeft(2, '0')}';
    await seed(
      'UtilityReadings/${concurrentRoomId}_${concurrentReadingPeriodKey}_ELECTRICITY',
      {
        'room_id': string(concurrentRoomId),
        'property_id': string(concurrentPropertyId),
        'billing_period': string(period),
        'utility_type': string('ELECTRICITY'),
        'unit': string('kWh'),
        'reading_status': string('CONFIRMED'),
        'previous_reading': integer(10),
        'current_reading': integer(12),
        'recorded_at': timestamp(DateTime.utc(2020)),
        'recorded_by': string(uid),
        'confirmed_by': string(uid),
      },
    );
    await seed(
      'UtilityReadings/${concurrentRoomId}_${concurrentReadingPeriodKey}_WATER',
      {
        'room_id': string(concurrentRoomId),
        'property_id': string(concurrentPropertyId),
        'billing_period': string(period),
        'utility_type': string('WATER'),
        'unit': string('m³'),
        'reading_status': string('CONFIRMED'),
        'previous_reading': integer(2),
        'current_reading': integer(3),
        'recorded_at': timestamp(DateTime.utc(2020)),
        'recorded_by': string(uid),
        'confirmed_by': string(uid),
      },
    );
    for (final utility in [
      ('ELECTRICITY', 'kWh', 3500),
      ('WATER', 'm³', 12000),
    ]) {
      await seed(
        'UtilityRates/concurrent-${utility.$1.toLowerCase()}-$suffix',
        {
          'property_id': string(concurrentPropertyId),
          'utility_type': string(utility.$1),
          'unit': string(utility.$2),
          'unit_price': integer(utility.$3),
          'effective_from': timestamp(DateTime.utc(2020)),
          'effective_to': {'nullValue': null},
          'created_by': string(uid),
        },
      );
    }
    await seed('Tenants/$concurrentTenantId', {
      'tenant_id': string(concurrentTenantId),
      'owner_id': string(uid),
      'full_name': string('Concurrent Invoice Tenant'),
      'phone_number': string('0901234568'),
      'email': string(''),
      'user_id': string(tenantUserDocumentId),
      'link_status': string('LINKED'),
    });
    await seed('Contracts/$concurrentContractId', {
      'owner_id': string(uid),
      'property_id': string(concurrentPropertyId),
      'room_id': string(concurrentRoomId),
      'tenant_id': string(concurrentTenantId),
      'representative_tenant_id': string(concurrentTenantId),
      'contract_status': string('ACTIVE'),
      'start_date': timestamp(DateTime.utc(2020)),
      'move_in_date': timestamp(DateTime.utc(2020)),
      'end_date': timestamp(DateTime.utc(2035)),
      'move_out_date': {'nullValue': null},
      'monthly_rent': integer(888888),
      'deposit_amount': integer(300000),
      'note': string(''),
      'created_by': string(uid),
      'signed_at': timestamp(DateTime.utc(2020)),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    await seedBillingSummary(concurrentContractId);
    Future<bool> createConcurrentInvoice() async {
      try {
        await repository.createInvoice(
          InvoiceCreationRequest(
            roomId: concurrentRoomId,
            billingPeriod: period,
            dueDate: DateTime(start.year, start.month + 1, 5),
            serviceQuantities: const {},
            propertyId: concurrentPropertyId,
          ),
        );
        return true;
      } on StateError catch (error) {
        if (error.message != 'Phòng đã có hóa đơn trong kỳ này.') rethrow;
        return false;
      }
    }

    final concurrentResults = await Future.wait([
      createConcurrentInvoice(),
      createConcurrentInvoice(),
    ]);
    // The Backend API treats an identical concurrent retry as idempotent and
    // returns the same committed invoice to both callers. The legacy direct
    // Firestore path reports one successful create and one duplicate error.
    expect(
      concurrentResults.where((created) => created),
      hasLength(FirebaseEnvironment.useHybridBillingApi ? 2 : 1),
    );
    final concurrentInvoiceId =
        '${concurrentRoomId}_${start.year}${start.month.toString().padLeft(2, '0')}';
    expect(
      (await firestore.collection('Invoices').doc(concurrentInvoiceId).get())
          .data()?['detail_count'],
      3,
    );

    navigator.pushNamed(AppRoutes.billDetails, arguments: invoiceId);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text(invoiceId.toUpperCase()), findsNothing);
    expect(
      find.textContaining('1.356.567'),
      findsWidgets,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? text.textSpan?.toPlainText() ?? '')
          .join(' | '),
    );
    expect(find.textContaining('105 → 115'), findsOneWidget);
    expect(find.text('Xác nhận thanh toán'), findsOneWidget);

    // Exercise payment on the actual source invoice. Reusing a copied invoice
    // with the same contract/period would correctly block final settlement as
    // a duplicate, so the shared Tenant listener observes this same document.
    final paymentInvoiceId = invoiceId;
    Map<String, dynamic>? paidInvoiceSnapshot;

    final tenantBillRepository = FirestoreTenantBillRepository(
      tenantFirestore,
      tenantAuth,
    );
    final tenantPaid = Completer<void>();
    final tenantBillSubscription = tenantBillRepository
        .watchInvoices(tenantUserDocumentId)
        .listen((invoices) {
          final invoice = invoices.where((item) => item.id == paymentInvoiceId);
          if (invoice.isNotEmpty &&
              invoice.first.paidAmount == 300000 &&
              invoice.first.remaining ==
                  (persisted.data()!['total_amount'] as int) - 300000 &&
              !tenantPaid.isCompleted) {
            tenantPaid.complete();
          }
        });
    final tenantPaymentNotice = Completer<void>();
    final tenantNoticeSubscription =
        FirestoreNotificationRepository(
          tenantFirestore,
          tenantAuth,
        ).watchNotifications().listen((notifications) {
          if (notifications.any(
                (item) =>
                    item.type == InAppNotificationType.invoicePaymentReceived &&
                    item.invoiceId == paymentInvoiceId,
              ) &&
              !tenantPaymentNotice.isCompleted) {
            tenantPaymentNotice.complete();
          }
        });
    // Wait for initial snapshot delivery before recording the first payment.
    await tenantBillRepository
        .watchInvoices(tenantUserDocumentId)
        .first
        .timeout(const Duration(seconds: 15));

    navigator.pushNamed(AppRoutes.billDetails, arguments: paymentInvoiceId);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('Xác nhận thanh toán'));
    await tester.tap(find.text('Xác nhận thanh toán'));
    await tester.pumpAndSettle();
    final paymentAmountField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Số tiền đã nhận (đ)',
    );
    await tester.enterText(paymentAmountField, '300000');
    await tester.tap(find.text('Xác nhận đã nhận tiền'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tenantPaid.future.timeout(const Duration(seconds: 20));
    await tenantPaymentNotice.future.timeout(const Duration(seconds: 20));
    expect(find.textContaining('300.000'), findsWidgets);
    expect(find.text('Xác nhận thanh toán'), findsOneWidget);

    await tester.ensureVisible(find.text('Xác nhận thanh toán'));
    await tester.tap(find.text('Xác nhận thanh toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận đã nhận tiền'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final fullyPaidTenant = await tenantBillRepository
        .getInvoices(tenantUserDocumentId)
        .timeout(const Duration(seconds: 15));
    final fullyPaidInvoice = fullyPaidTenant.singleWhere(
      (item) => item.id == paymentInvoiceId,
    );
    expect(fullyPaidInvoice.paidAmount, persisted.data()!['total_amount']);
    expect(fullyPaidInvoice.remaining, 0);
    expect(fullyPaidInvoice.payments, hasLength(2));
    expect(fullyPaidInvoice.total, persisted.data()!['total_amount']);
    paidInvoiceSnapshot =
        (await firestore.collection('Invoices').doc(paymentInvoiceId).get())
            .data();
    expect(paidInvoiceSnapshot?['remaining_amount'], 0);
    expect(find.text('Xác nhận thanh toán'), findsNothing);
    await tenantBillSubscription.cancel();
    await tenantNoticeSubscription.cancel();
    await tenantAuth.signOut();
    await tenantApp.delete();
    navigator.pop();
    await tester.pumpAndSettle();

    navigator.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo hóa đơn'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('INV-A01').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Tạo hóa đơn'),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(
      find.textContaining('Phòng đã có hóa đơn trong kỳ này.'),
      findsOneWidget,
    );
    expect(
      (await firestore
              .collection('Invoices')
              .where('room_id', isEqualTo: roomId)
              .get())
          .docs,
      hasLength(1),
      reason:
          'The deterministic regular invoice remains the only record for this room/period.',
    );
    navigator.pop(); // Cancel leaves the saved invoice untouched.
    await tester.pumpAndSettle();
    scaffoldMessenger.hideCurrentSnackBar();
    await tester.pumpAndSettle();

    final sourceInvoiceData = persisted.data()!;
    final moveOutDate = DateTime(now.year, now.month, now.day);
    final finalInvoiceId = '${roomId}_FINAL_$contractId';
    final finalInvoiceRoute = navigator.pushNamed<String>(
      AppRoutes.billCreate,
      arguments: InvoiceCreationRouteArguments(
        propertyId: propertyId,
        roomId: roomId,
        contractId: contractId,
        tenantId: tenantId,
        finalSettlementMoveOutDate: moveOutDate,
        finalSettlementSourceInvoiceId: invoiceId,
        finalSettlementSourceInvoiceTotal:
            sourceInvoiceData['total_amount'] as int,
        finalSettlementSourceInvoicePaid:
            sourceInvoiceData['paid_amount'] as int? ?? 0,
        finalSettlementSourceInvoiceRemaining:
            sourceInvoiceData['remaining_amount'] as int? ??
            sourceInvoiceData['total_amount'] as int,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Hóa đơn tất toán bổ sung'), findsOneWidget);
    for (var step = 0; step < 2; step++) {
      final continueButton = find.byKey(
        const ValueKey('invoice_creation_continue_button'),
      );
      await tester.ensureVisible(continueButton);
      await tapVisible(continueButton);
      await tester.pumpAndSettle();
    }
    final addCharge = find.byKey(const ValueKey('invoice_add_charge_button'));
    await tester.ensureVisible(addCharge);
    await tapVisible(addCharge);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Phụ phí phát sinh'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Điện phát sinh cuối kỳ',
    );
    await tester.enterText(find.byType(TextFormField).last, '190000');
    await tester.tap(find.text('Lưu khoản tiền'));
    await tester.pumpAndSettle();
    expect(find.text('Phụ phí · Điện phát sinh cuối kỳ'), findsOneWidget);
    final continueToPreview = find.byKey(
      const ValueKey('invoice_creation_continue_button'),
    );
    await tester.ensureVisible(continueToPreview);
    await tapVisible(continueToPreview);
    await tester.pumpAndSettle();
    final acknowledgement = find.byKey(
      const ValueKey('final_settlement_no_duplicate_confirmation'),
    );
    await tester.ensureVisible(acknowledgement);
    await tapVisible(acknowledgement);
    await tester.pumpAndSettle();
    final finalSettlementIssueButton = find.byKey(
      const ValueKey('invoice_creation_issue_button'),
    );
    await tester.ensureVisible(finalSettlementIssueButton);
    await tapVisible(finalSettlementIssueButton);
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(await finalInvoiceRoute, finalInvoiceId);
    final finalInvoice = await firestore
        .collection('Invoices')
        .doc(finalInvoiceId)
        .get();
    expect(finalInvoice.exists, isTrue);
    expect(finalInvoice.data()?['invoice_type'], 'FINAL_SETTLEMENT');
    expect(
      finalInvoice.data()?['final_settlement_prior_invoice_id'],
      invoiceId,
    );
    expect(finalInvoice.data()?['created_by'], uid);
    expect(finalInvoice.data()?['total_amount'], 190000);
    final finalDetails = await firestore
        .collection('InvoiceDetails')
        .where('invoice_id', isEqualTo: finalInvoiceId)
        .get();
    expect(finalDetails.docs, hasLength(1));
    expect(finalDetails.docs.single.data()['fee_type'], 'OTHER');
    expect(
      finalDetails.docs.single.data()['description'],
      'Điện phát sinh cuối kỳ',
    );
    expect(finalDetails.docs.single.data()['amount'], 190000);

    final finalTenantApp = await Firebase.initializeApp(
      name: 'tenant-final-settlement-$suffix',
      options: FirebaseEnvironment.app.options,
    );
    final finalTenantAuth = FirebaseAuth.instanceFor(app: finalTenantApp)
      ..useAuthEmulator('127.0.0.1', authPort);
    final finalTenantFirestore = FirebaseFirestore.instanceFor(
      app: finalTenantApp,
    )..useFirestoreEmulator('127.0.0.1', firestorePort);
    await finalTenantAuth.signInWithEmailAndPassword(
      email: paymentTenantEmail,
      password: paymentTenantPassword,
    );
    final finalTenantBills = FirestoreTenantBillRepository(
      finalTenantFirestore,
      finalTenantAuth,
    );
    final finalSettlementPaid = Completer<void>();
    final finalSettlementPaymentNotice = Completer<void>();
    final finalTenantBillSubscription = finalTenantBills
        .watchInvoices(tenantUserDocumentId)
        .listen((items) {
          final item = items.where((value) => value.id == finalInvoiceId);
          if (item.isNotEmpty &&
              item.first.paidAmount == 190000 &&
              !finalSettlementPaid.isCompleted) {
            finalSettlementPaid.complete();
          }
        });
    final finalTenantNotificationSubscription =
        FirestoreNotificationRepository(
          finalTenantFirestore,
          finalTenantAuth,
        ).watchNotifications().listen((items) {
          if (items.any(
                (item) =>
                    item.type == InAppNotificationType.invoicePaymentReceived &&
                    item.invoiceId == finalInvoiceId,
              ) &&
              !finalSettlementPaymentNotice.isCompleted) {
            finalSettlementPaymentNotice.complete();
          }
        });
    navigator.pushNamed(AppRoutes.billDetails, arguments: finalInvoiceId);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tapVisible(find.text('Xác nhận thanh toán'));
    await tester.pumpAndSettle();
    await tapVisible(find.text('Xác nhận đã nhận tiền'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await finalSettlementPaid.future.timeout(const Duration(seconds: 20));
    await finalSettlementPaymentNotice.future.timeout(
      const Duration(seconds: 20),
    );
    final paidFinalInvoice = (await finalTenantBills.getInvoices(
      tenantUserDocumentId,
    )).singleWhere((item) => item.id == finalInvoiceId);
    expect(paidFinalInvoice.total, 190000);
    expect(paidFinalInvoice.paidAmount, 190000);
    expect(paidFinalInvoice.remaining, 0);
    expect(paidFinalInvoice.payments, hasLength(1));
    final settlementSummary =
        (await firestore
                .collection('ContractBillingSummaries')
                .doc(contractId)
                .get())
            .data();
    expect(settlementSummary?['unpaid_invoice_count'], 0);
    expect(settlementSummary?['last_operation_type'], 'PAYMENT_RECORDED');
    expect(
      settlementSummary?['last_invoice_id'],
      finalInvoiceId,
      reason:
          'The summary schema tracks counts and the latest operation, not paid totals.',
    );
    await seed('TestFixtures/shared-owner-invoice', {
      'invoice_id': string(invoiceId),
      'tenant_email': string(paymentTenantEmail),
      'owner_email': string(email),
      'owner_user_id': string(uid),
      'contract_id': string(contractId),
      'property_id': string(propertyId),
      'room_id': string(roomId),
      'tenant_profile_id': string(tenantId),
      'tenant_user_document_id': string(tenantUserDocumentId),
      'final_invoice_id': string(finalInvoiceId),
    });

    // Cover the separate final-settlement path where the billing period has
    // no regular invoice. This must issue the rent/meter/service snapshots
    // through the real four-step AppRouter wizard, not the repository alone.
    final noSourceRoomId = 'invoice-final-no-source-room-$suffix';
    final noSourceContractId = 'invoice-final-no-source-contract-$suffix';
    final noSourceServiceId = 'invoice-final-no-source-service-$suffix';
    final noSourceApplicationId = 'invoice-final-no-source-application-$suffix';
    final noSourceElectricityId =
        '${noSourceRoomId}_${readingPeriodKey}_ELECTRICITY';
    final noSourceWaterId = '${noSourceRoomId}_${readingPeriodKey}_WATER';
    final noSourceInvoiceId = '${noSourceRoomId}_FINAL_$noSourceContractId';
    await seed('Rooms/$noSourceRoomId', {
      'property_id': string(propertyId),
      'room_number': string('INV-FINAL-NO-SOURCE'),
      'floor': integer(1),
      'area': {'doubleValue': 28.0},
      'base_rent': integer(900000),
      'room_status': string('OCCUPIED'),
      'note': string(''),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(now),
    });
    await seed('Contracts/$noSourceContractId', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(noSourceRoomId),
      'tenant_id': string(tenantId),
      'representative_tenant_id': string(tenantId),
      'contract_status': string('ACTIVE'),
      'start_date': timestamp(DateTime.utc(2020)),
      'move_in_date': timestamp(DateTime.utc(2020)),
      'end_date': timestamp(DateTime.utc(2035)),
      'move_out_date': nullValue(),
      'monthly_rent': integer(900000),
      'deposit_amount': integer(300000),
      'note': string(''),
      'created_by': string(uid),
      'signed_at': timestamp(DateTime.utc(2020)),
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(now),
    });
    await seedBillingSummary(noSourceContractId);
    await seed('ContractRoomLocks/$noSourceRoomId', {
      'owner_id': string(uid),
      'property_id': string(propertyId),
      'room_id': string(noSourceRoomId),
      'contract_id': string(noSourceContractId),
      'updated_at': timestamp(now),
    });
    for (final entry in [
      (
        id: noSourceElectricityId,
        type: 'ELECTRICITY',
        unit: 'kWh',
        previous: 125,
        current: 200,
      ),
      (
        id: noSourceWaterId,
        type: 'WATER',
        unit: 'm³',
        previous: 10,
        current: 15,
      ),
    ]) {
      await seed('UtilityReadings/${entry.id}', {
        'room_id': string(noSourceRoomId),
        'property_id': string(propertyId),
        'billing_period': string(period),
        'period_month': string(start.month.toString().padLeft(2, '0')),
        'period_year': string('${start.year}'),
        'period_start': timestamp(DateTime.utc(start.year, start.month)),
        'utility_type': string(entry.type),
        'unit': string(entry.unit),
        'reading_status': string('CONFIRMED'),
        'previous_reading': integer(entry.previous),
        'current_reading': integer(entry.current),
        'previous_reading_id': nullValue(),
        'recorded_at': timestamp(now),
        'recorded_by': string(uid),
        'confirmed_by': string(uid),
      });
      await seed('UtilityReadingLocks/${noSourceRoomId}_${entry.type}', {
        'owner_id': string(uid),
        'property_id': string(propertyId),
        'room_id': string(noSourceRoomId),
        'utility_type': string(entry.type),
        'current_reading_id': string(entry.id),
        'updated_at': timestamp(now),
      });
    }
    await seed('Services/$noSourceServiceId', {
      'owner_id': string(uid),
      'created_by': string(uid),
      'service_name': string('Internet tất toán test'),
      'pricing_type': string('FIXED'),
      'price': integer(45000),
      'unit': string('tháng'),
      'description': string(''),
      'service_status': string('ACTIVE'),
      'scope_type': string('SELECTED_ROOMS'),
      'property_ids': {
        'arrayValue': {'values': []},
      },
      'room_ids': {
        'arrayValue': {
          'values': [string(noSourceRoomId)],
        },
      },
      'created_at': timestamp(now),
      'updated_at': timestamp(now),
    });
    await seed('AppliedServices/$noSourceApplicationId', {
      'service_id': string(noSourceServiceId),
      'property_id': string(propertyId),
      'room_id': string(noSourceRoomId),
      'price': integer(45000),
      'effective_from': timestamp(start),
      'effective_to': nullValue(),
    });

    final noSourceRoute = navigator.pushNamed<String>(
      AppRoutes.billCreate,
      arguments: InvoiceCreationRouteArguments(
        propertyId: propertyId,
        roomId: noSourceRoomId,
        contractId: noSourceContractId,
        tenantId: tenantId,
        finalSettlementMoveOutDate: moveOutDate,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var step = 0; step < 2; step++) {
      final continueButton = find.byKey(
        const ValueKey('invoice_creation_continue_button'),
      );
      await tester.ensureVisible(continueButton);
      await tapVisible(continueButton);
      await tester.pumpAndSettle();
    }
    expect(find.text('Internet tất toán test'), findsOneWidget);
    await tapVisible(find.text('Internet tất toán test'));
    final noSourcePreviewContinue = find.byKey(
      const ValueKey('invoice_creation_continue_button'),
    );
    await tester.ensureVisible(noSourcePreviewContinue);
    await tapVisible(noSourcePreviewContinue);
    expect(find.textContaining('Hóa đơn tháng $period'), findsOneWidget);
    final noSourceIssueButton = find.byKey(
      const ValueKey('invoice_creation_issue_button'),
    );
    await tester.ensureVisible(noSourceIssueButton);
    await tapVisible(noSourceIssueButton);
    expect(await noSourceRoute, noSourceInvoiceId);
    final noSourceInvoice = await firestore
        .collection('Invoices')
        .doc(noSourceInvoiceId)
        .get();
    expect(noSourceInvoice.exists, isTrue);
    expect(noSourceInvoice.data()?['invoice_type'], 'FINAL_SETTLEMENT');
    expect(noSourceInvoice.data()?['contract_id'], noSourceContractId);
    expect(
      noSourceInvoice.data()?['final_settlement_prior_invoice_id'],
      isNull,
    );
    expect(noSourceInvoice.data()?['total_amount'], greaterThan(0));
    final noSourceDetails = await firestore
        .collection('InvoiceDetails')
        .where('invoice_id', isEqualTo: noSourceInvoiceId)
        .get();
    expect(
      noSourceDetails.docs.any((line) => line.data()['fee_type'] == 'RENT'),
      isTrue,
    );
    expect(
      noSourceDetails.docs.any(
        (line) => line.data()['fee_type'] == 'ELECTRICITY',
      ),
      isTrue,
    );
    expect(
      noSourceDetails.docs.any((line) => line.data()['fee_type'] == 'WATER'),
      isTrue,
    );
    expect(
      noSourceDetails.docs.any(
        (line) => line.data()['service_id'] == noSourceServiceId,
      ),
      isTrue,
    );
    final noSourceTenantInvoices = await finalTenantBills.getInvoices(
      tenantUserDocumentId,
    );
    expect(
      noSourceTenantInvoices.any((invoice) => invoice.id == noSourceInvoiceId),
      isTrue,
      reason: 'Tenant must read the exact non-supplemental final invoice.',
    );
    expect(
      (await firestore.collection('Invoices').doc(invoiceId).get())
          .data()?['total_amount'],
      sourceInvoiceData['total_amount'],
      reason: 'Settlement issuance/payment must not change the source invoice.',
    );
    await finalTenantBillSubscription.cancel();
    await finalTenantNotificationSubscription.cancel();
    await finalTenantAuth.signOut();
    await finalTenantApp.delete();

    Future<void> clearInvoiceForAttackTests() async {
      final request = await http.postUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents:commit',
        ),
      );
      request.headers.set('Authorization', 'Bearer owner');
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'writes': [
            for (final path in [
              'Invoices/$invoiceId',
              'InvoiceDetails/${invoiceId}_0',
              'InvoiceDetails/${invoiceId}_ELECTRICITY',
              'InvoiceDetails/${invoiceId}_WATER',
              'InvoiceDetails/${invoiceId}_SERVICE_$serviceId',
              'Notifications/${invoiceId}_OWNER',
              'Notifications/${invoiceId}_TENANT',
            ])
              {
                'delete':
                    'projects/demo-rentflow/databases/(default)/documents/$path',
              },
          ],
        }),
      );
      final response = await request.close();
      expect(
        response.statusCode,
        200,
        reason: await utf8.decodeStream(response),
      );
      final verifyRequest = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/Invoices/$invoiceId',
        ),
      );
      verifyRequest.headers.set('Authorization', 'Bearer owner');
      final verifyResponse = await verifyRequest.close();
      expect(verifyResponse.statusCode, 404);
      await verifyResponse.drain<void>();
      for (final detailId in [
        '${invoiceId}_0',
        '${invoiceId}_ELECTRICITY',
        '${invoiceId}_WATER',
        '${invoiceId}_SERVICE_$serviceId',
      ]) {
        final detailRequest = await http.getUrl(
          Uri.parse(
            'http://127.0.0.1:$firestorePort/v1/projects/demo-rentflow/databases/(default)/documents/InvoiceDetails/$detailId',
          ),
        );
        detailRequest.headers.set('Authorization', 'Bearer owner');
        final detailResponse = await detailRequest.close();
        expect(detailResponse.statusCode, 404);
        await detailResponse.drain<void>();
      }
    }

    Map<String, Object?> attackInvoice(int totalAmount) => {
      'invoice_id': invoiceId,
      'room_id': roomId,
      'contract_id': contractId,
      'tenant_id': tenantId,
      'tenant_name': 'Tenant Invoice Emulator',
      'billing_period': period,
      'period_start': Timestamp.fromDate(start),
      'period_end': Timestamp.fromDate(DateTime(start.year, start.month + 1)),
      'total_amount': totalAmount,
      'created_by': uid,
      'created_at': FieldValue.serverTimestamp(),
      'issued_at': FieldValue.serverTimestamp(),
      'due_date': Timestamp.fromDate(DateTime(start.year, start.month + 1, 5)),
      'invoice_status': 'UNPAID',
      'cancellation_reason': null,
      'confirmed_by': null,
    };

    Map<String, Object?> attackLine(
      String detailId, {
      String type = 'RENT',
      int quantity = 1,
      int unitPrice = 1234567,
      int amount = 1234567,
      String unit = 'tháng',
      String? readingId,
      String? rateId,
      int? previousReading,
      int? currentReading,
    }) => {
      'invoice_detail_id': detailId,
      'invoice_id': invoiceId,
      'contract_id': contractId,
      'tenant_id': tenantId,
      'billing_period': period,
      'fee_type': type,
      'description': type == 'RENT' ? 'Rent' : 'Electricity',
      'quantity': quantity,
      'unit_price': unitPrice,
      'amount': amount,
      'service_id': null,
      'applied_service_id': null,
      'utility_reading_id': readingId,
      'utility_rate_id': rateId,
      'previous_reading': previousReading,
      'current_reading': currentReading,
      'unit': unit,
    };

    await seed('UtilityRates/$electricityRateId', {
      'property_id': string(propertyId),
      'utility_type': string('ELECTRICITY'),
      'unit': string('kWh'),
      'unit_price': integer(3500),
      'effective_from': timestamp(DateTime.utc(2020)),
      'effective_to': {'nullValue': null},
      'created_by': string(uid),
    });

    Future<String> clientInvoiceWriteOutcome({
      required int totalAmount,
      required List<Map<String, Object?>> lines,
      Map<String, Object?>? parentData,
    }) async {
      await clearInvoiceForAttackTests();
      final batch = firestore.batch();
      final invoiceData =
          Map<String, Object?>.from(parentData ?? attackInvoice(totalAmount))
            ..['total_amount'] = totalAmount
            ..['detail_count'] = lines.length
            ..['detail_ids'] = lines
                .map((line) => line['invoice_detail_id'])
                .toList();
      batch.set(firestore.collection('Invoices').doc(invoiceId), invoiceData);
      for (final line in lines) {
        batch.set(
          firestore
              .collection('InvoiceDetails')
              .doc(line['invoice_detail_id'] as String),
          {
            ...line,
            'invoice_id': invoiceId,
            'contract_id': invoiceData['contract_id'],
            'tenant_id': invoiceData['tenant_id'],
            'tenant_user_id': invoiceData['tenant_user_id'],
            'owner_id': uid,
            'property_id': invoiceData['property_id'],
            'billing_period': invoiceData['billing_period'],
          },
        );
      }
      try {
        await batch.commit();
        return 'ALLOWED';
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') rethrow;
        return 'DENIED: ${error.message}';
      } finally {
        await clearInvoiceForAttackTests();
      }
    }

    final rent = attackLine('${invoiceId}_0');
    final electricity = attackLine(
      '${invoiceId}_1',
      type: 'ELECTRICITY',
      quantity: 10,
      unitPrice: 3500,
      amount: 35000,
      unit: 'kWh',
      readingId: electricityReadingId,
      rateId: electricityRateId,
      previousReading: 100,
      currentReading: 110,
    );

    // The earlier snapshot regression checks deliberately changed these
    // source documents. Restore their original values so the valid SDK
    // control and attack cases are evaluated against a valid current fixture.
    await seed('Tenants/$tenantId', {
      'tenant_id': string(tenantId),
      'owner_id': string(uid),
      'full_name': string('Tenant Invoice Emulator'),
      'phone_number': string('0901234567'),
      'email': string(''),
      'user_id': string(tenantUserDocumentId),
      'link_status': string('LINKED'),
    });
    await seed('Services/$serviceId', {
      'owner_id': string(uid),
      'created_by': string(uid),
      'service_name': string('Internet'),
      'pricing_type': string('FIXED'),
      'price': integer(25000),
      'unit': string('tháng'),
      'description': string(''),
      'service_status': string('ACTIVE'),
      'scope_type': string('SELECTED_ROOMS'),
      'property_ids': {
        'arrayValue': {'values': []},
      },
      'room_ids': {
        'arrayValue': {
          'values': [string(roomId)],
        },
      },
      'created_at': timestamp(DateTime.utc(2020)),
      'updated_at': timestamp(DateTime.utc(2020)),
    });
    final validSnapshotParent = Map<String, Object?>.from(persisted.data()!)
      ..['created_at'] = FieldValue.serverTimestamp()
      ..['issued_at'] = FieldValue.serverTimestamp();
    final validSnapshotDocuments = lineItems
        .map((line) => Map<String, Object?>.from(line))
        .toList();

    // The route-driven create above is the positive Firestore SDK control;
    // the client payload cases below exercise only forged/unauthorized writes.
    final validControl =
        persisted.exists &&
            persisted.data()?['total_amount'] == 1356567 &&
            validSnapshotDocuments.length == 4
        ? 'ALLOWED'
        : 'DENIED';

    Future<String> createVerifiedRoleAccount({
      required String role,
      required String emailLabel,
    }) async {
      if (role == 'TENANT') return paymentTenantEmail;
      await auth.signOut();
      final roleEmail = 'invoice-$emailLabel-$suffix@example.invalid';
      final rolePassword = password;
      await auth.createUserWithEmailAndPassword(
        email: roleEmail,
        password: rolePassword,
      );
      await auth.currentUser!.sendEmailVerification();
      final roleCodesRequest = await http.getUrl(
        Uri.parse(
          'http://127.0.0.1:$authPort/emulator/v1/projects/demo-rentflow/oobCodes',
        ),
      );
      final roleCodesResponse = await roleCodesRequest.close();
      expect(roleCodesResponse.statusCode, 200);
      final roleCodes =
          (jsonDecode(await utf8.decodeStream(roleCodesResponse))
                  as Map<String, dynamic>)['oobCodes']
              as List<dynamic>;
      final roleCode =
          roleCodes.cast<Map<String, dynamic>>().lastWhere(
                (item) => item['email'] == roleEmail,
              )['oobCode']
              as String;
      await auth.applyActionCode(roleCode);
      await auth.currentUser!.reload();
      await auth.currentUser!.getIdToken(true);
      final roleUid = auth.currentUser!.uid;
      final userDocumentId = role == 'TENANT' ? tenantUserDocumentId : roleUid;
      await seed('Users/$userDocumentId', {
        'user_id': string(userDocumentId),
        'firebase_uid': string(roleUid),
        'email': string(roleEmail),
        'full_name': string('Invoice $role'),
        'phone_number': string(''),
        'role': string(role),
        'account_status': string('ACTIVE'),
      });
      await seed('AuthUidMappings/$roleUid', {
        'user_document_id': string(userDocumentId),
        'user_id': string(userDocumentId),
      });
      return roleEmail;
    }

    final otherOwnerEmail = await createVerifiedRoleAccount(
      role: 'OWNER',
      emailLabel: 'other-owner',
    );
    final tenantEmail = await createVerifiedRoleAccount(
      role: 'TENANT',
      emailLabel: 'tenant',
    );
    await auth.signOut();
    await auth.signInWithEmailAndPassword(
      email: tenantEmail,
      password: paymentTenantPassword,
    );
    final tenantNotification = await firestore
        .collection('Notifications')
        .doc('${invoiceId}_TENANT')
        .get();
    final savedTenantNotification = tenantNotification.data()!;
    expect(
      tenantNotification.data()?['recipient_user_id'],
      tenantUserDocumentId,
    );
    final tenantVisibleInvoice = await firestore
        .collection('Invoices')
        .doc(invoiceId)
        .get();
    expect(
      tenantVisibleInvoice.data()?['tenant_user_id'],
      tenantUserDocumentId,
    );
    final tenantInvoices = await FirestoreTenantBillRepository(
      firestore,
      auth,
    ).getInvoices(tenantUserDocumentId);
    final deliveredInvoice = tenantInvoices.singleWhere(
      (item) => item.id == invoiceId,
    );
    expect(deliveredInvoice.total, 1356567);
    expect(deliveredInvoice.lines, hasLength(4));
    final deliveredFinalSettlement = tenantInvoices.singleWhere(
      (item) => item.id == finalInvoiceId,
    );
    expect(deliveredFinalSettlement.total, 190000);
    expect(deliveredFinalSettlement.lines, hasLength(1));
    final tenantNotifications =
        await FirestoreNotificationRepository(firestore, auth)
            .watchNotifications()
            .firstWhere(
              (items) => items.any((item) => item.invoiceId == finalInvoiceId),
            )
            .timeout(const Duration(seconds: 10));
    expect(
      tenantNotifications.any((item) => item.invoiceId == invoiceId),
      isTrue,
      reason: 'Tenant receives the same Owner-created invoice notification.',
    );
    expect(
      tenantNotifications.any((item) => item.invoiceId == finalInvoiceId),
      isTrue,
      reason:
          'Tenant receives the issued final-settlement invoice notification.',
    );
    await auth.signInWithEmailAndPassword(email: email, password: password);
    final sdkAttackResults = <String, String>{
      'valid snapshot control': validControl,
      'mismatched total': await clientInvoiceWriteOutcome(
        totalAmount: 1,
        lines: [rent, electricity],
      ),
      'omitted confirmed utility lines': await clientInvoiceWriteOutcome(
        totalAmount: 1234567,
        lines: [rent],
      ),
      'duplicate rent line': await clientInvoiceWriteOutcome(
        totalAmount: 1234567,
        lines: [rent, attackLine('${invoiceId}_1')],
      ),
      'duplicate electricity line': await clientInvoiceWriteOutcome(
        totalAmount: 1304567,
        lines: [
          rent,
          electricity,
          attackLine(
            '${invoiceId}_2',
            type: 'ELECTRICITY',
            quantity: 10,
            unitPrice: 3500,
            amount: 35000,
            unit: 'kWh',
            readingId: electricityReadingId,
            rateId: electricityRateId,
            previousReading: 100,
            currentReading: 110,
          ),
        ],
      ),
    };
    for (final account in [
      (role: 'other Owner', email: otherOwnerEmail),
      (role: 'Tenant', email: tenantEmail),
    ]) {
      await auth.signOut();
      await auth.signInWithEmailAndPassword(
        email: account.email,
        password: account.role == 'Tenant' ? paymentTenantPassword : password,
      );
      sdkAttackResults['${account.role} creates Owner invoice'] =
          await clientInvoiceWriteOutcome(
            totalAmount: persisted.data()!['total_amount'] as int,
            parentData: validSnapshotParent,
            lines: validSnapshotDocuments,
          );
    }
    debugPrint('Invoice Client SDK attack outcomes: $sdkAttackResults');
    expect(sdkAttackResults['valid snapshot control'], 'ALLOWED');
    expect(
      sdkAttackResults.entries
          .where((entry) => entry.key != 'valid snapshot control')
          .where((entry) => entry.value == 'ALLOWED'),
      isEmpty,
      reason: 'Invoice rules accepted these client attacks: $sdkAttackResults',
    );

    // Keep the verified Owner-created invoice in the shared emulator for the
    // Tenant Simulator integration that runs next.
    await seed('Invoices/$invoiceId', {
      for (final entry in paidInvoiceSnapshot!.entries)
        entry.key: _restValue(entry.value),
    });
    for (final line in lineItems) {
      final detailId = line['invoice_detail_id'] as String;
      await seed('InvoiceDetails/$detailId', {
        for (final entry in line.entries) entry.key: _restValue(entry.value),
      });
    }
    await seed('Notifications/${invoiceId}_TENANT', {
      for (final entry in savedTenantNotification.entries)
        entry.key: _restValue(entry.value),
    });
  });
}
