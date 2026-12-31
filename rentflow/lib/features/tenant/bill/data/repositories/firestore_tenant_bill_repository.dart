import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../../core/utils/vn_format.dart';
import '../../../../../core/utils/payment_method_label.dart';
import '../../domain/entities/tenant_bill_invoice.dart';
import '../../domain/repositories/tenant_bill_repository.dart';

/// Loads invoices addressed to every business tenant profile linked to the
/// signed-in Tenant account. It never falls back when Firestore is unavailable.
class FirestoreTenantBillRepository implements TenantBillRepository {
  FirestoreTenantBillRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  static const _server = GetOptions(source: Source.server);

  String _verifiedUid() {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('Vui lòng đăng nhập và xác minh email trước.');
    }
    return user.uid;
  }

  void _checkSession(String uid) {
    final user = _auth.currentUser;
    if (user == null || user.uid != uid || !user.emailVerified) {
      throw StateError('Phiên đăng nhập đã thay đổi. Vui lòng thử lại.');
    }
  }

  Future<
    ({String uid, List<QueryDocumentSnapshot<Map<String, dynamic>>> profiles})
  >
  _linkedProfiles(String userDocumentId) async {
    final uid = _verifiedUid();
    if (userDocumentId.isEmpty || userDocumentId.contains('/')) {
      throw const FormatException('Tài khoản Tenant không hợp lệ.');
    }

    final mappingSnapshot = await _db
        .collection('AuthUidMappings')
        .doc(uid)
        .get(_server);
    _checkSession(uid);
    final mapping = mappingSnapshot.data();
    if (mapping == null ||
        mapping['user_document_id'] != userDocumentId ||
        mapping['user_id'] is! String ||
        (mapping['user_id'] as String).isEmpty) {
      throw StateError('Không thể xác minh hồ sơ tài khoản Tenant.');
    }
    final accountSnapshot = await _db
        .collection('Users')
        .doc(userDocumentId)
        .get(_server);
    _checkSession(uid);
    final account = accountSnapshot.data();
    if (account == null ||
        account['firebase_uid'] != uid ||
        account['user_id'] != mapping['user_id'] ||
        account['role'] != 'TENANT' ||
        account['account_status'] != 'ACTIVE' ||
        account['email'] != _auth.currentUser?.email) {
      throw StateError('Tài khoản hiện tại không có quyền xem hóa đơn Tenant.');
    }

    final profileSnapshot = await _db
        .collection('Tenants')
        .where('user_id', isEqualTo: userDocumentId)
        .where('link_status', isEqualTo: 'LINKED')
        .get(_server);
    _checkSession(uid);
    return (uid: uid, profiles: profileSnapshot.docs);
  }

  bool _isLinkedBusinessProfile(
    QueryDocumentSnapshot<Map<String, dynamic>> profile,
    String uid,
    String userDocumentId,
  ) {
    final data = profile.data();
    // Registration-era placeholders used account identifiers as their ID.
    // Owner-created business profiles have independent Firestore IDs.
    return profile.id != uid &&
        profile.id != userDocumentId &&
        data['tenant_id'] == profile.id &&
        data['user_id'] == userDocumentId &&
        data['link_status'] == 'LINKED' &&
        data['owner_id'] is String &&
        (data['owner_id'] as String).isNotEmpty;
  }

  @override
  Future<List<TenantBillInvoice>> getInvoices(String userDocumentId) async {
    final linked = await _linkedProfiles(userDocumentId);
    final uid = linked.uid;

    final invoicesById = <String, TenantBillInvoice>{};
    for (final profile in linked.profiles) {
      final profileData = profile.data();
      if (!_isLinkedBusinessProfile(profile, uid, userDocumentId)) continue;

      for (final linkedUserId in <String?>[userDocumentId, null]) {
        final invoiceSnapshot = await _db
            .collection('Invoices')
            .where('tenant_id', isEqualTo: profile.id)
            .where('owner_id', isEqualTo: profileData['owner_id'])
            .where('tenant_user_id', isEqualTo: linkedUserId)
            .where(
              'invoice_status',
              whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID'],
            )
            .get(_server);
        _checkSession(uid);
        for (final invoiceDoc in invoiceSnapshot.docs) {
          try {
            final invoice = await _loadInvoice(
              invoiceDoc,
              userDocumentId: userDocumentId,
              profile: profile,
              uid: uid,
            );
            invoicesById[invoice.id] = invoice;
          } on FormatException {
            // A malformed legacy invoice must not hide other independently
            // valid invoices addressed to this Tenant. _loadInvoice performs
            // strict ownership and detail checks before this point, so an
            // invalid row is excluded rather than exposed or repaired here.
            continue;
          }
        }
      }
    }

    final invoices = invoicesById.values.toList()
      ..sort((a, b) {
        final byPeriod = b.period.compareTo(a.period);
        return byPeriod != 0 ? byPeriod : b.createdAt.compareTo(a.createdAt);
      });
    return List.unmodifiable(invoices);
  }

  @override
  Stream<List<TenantBillInvoice>> watchInvoices(String userDocumentId) {
    final controller = StreamController<List<TenantBillInvoice>>(sync: true);
    final subscriptions = <StreamSubscription<dynamic>>[];
    final invoicesByProfile = <String, Map<String, TenantBillInvoice>>{};
    final initializedBranches = <String>{};
    StreamSubscription<User?>? authSubscription;
    var stopped = false;
    String? expectedUid;

    Future<void> stop() async {
      if (stopped) return;
      stopped = true;
      await authSubscription?.cancel();
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      subscriptions.clear();
    }

    void fail(Object error, StackTrace stackTrace) {
      if (stopped || controller.isClosed) return;
      controller.addError(error, stackTrace);
      unawaited(() async {
        await stop();
        if (!controller.isClosed) await controller.close();
      }());
    }

    void publishIfReady(int profileCount) {
      if (stopped || initializedBranches.length != profileCount * 2) return;
      final combined = <String, TenantBillInvoice>{};
      for (final profileInvoices in invoicesByProfile.values) {
        combined.addAll(profileInvoices);
      }
      final values = combined.values.toList()
        ..sort((a, b) {
          final byPeriod = b.period.compareTo(a.period);
          return byPeriod != 0 ? byPeriod : b.createdAt.compareTo(a.createdAt);
        });
      controller.add(List.unmodifiable(values));
    }

    Future<void> start() async {
      try {
        expectedUid = _verifiedUid();
        authSubscription = _auth.authStateChanges().listen((user) {
          if (!stopped && user?.uid != expectedUid) {
            fail(
              StateError('Phiên đăng nhập đã kết thúc.'),
              StackTrace.current,
            );
          }
        }, onError: fail);

        final linked = await _linkedProfiles(userDocumentId);
        if (stopped) return;
        if (linked.uid != expectedUid) {
          throw StateError('Phiên đăng nhập đã thay đổi.');
        }
        final profiles = linked.profiles
            .where(
              (profile) =>
                  _isLinkedBusinessProfile(profile, linked.uid, userDocumentId),
            )
            .toList(growable: false);
        if (profiles.isEmpty) {
          controller.add(const []);
          return;
        }

        for (final profile in profiles) {
          final profileData = profile.data();
          final cache = <String, TenantBillInvoice>{};
          invoicesByProfile[profile.id] = cache;
          for (final linkedUserId in <String?>[userDocumentId, null]) {
            final branchKey = '${profile.id}:${linkedUserId ?? '<unlinked>'}';
            var queue = Future<void>.value();
            final subscription = _db
                .collection('Invoices')
                .where('tenant_id', isEqualTo: profile.id)
                .where('owner_id', isEqualTo: profileData['owner_id'])
                .where('tenant_user_id', isEqualTo: linkedUserId)
                .where(
                  'invoice_status',
                  whereIn: const ['UNPAID', 'PARTIALLY_PAID', 'PAID'],
                )
                .snapshots()
                .listen((snapshot) {
                  queue = queue
                      .then((_) async {
                        if (stopped) return;
                        _checkSession(linked.uid);
                        for (final change in snapshot.docChanges) {
                          if (change.type == DocumentChangeType.removed) {
                            cache.remove(change.doc.id);
                            continue;
                          }
                          TenantBillInvoice invoice;
                          try {
                            invoice = await _loadInvoice(
                              change.doc,
                              userDocumentId: userDocumentId,
                              profile: profile,
                              uid: linked.uid,
                            );
                          } on FormatException {
                            // Do not fail the entire real-time list because a
                            // single legacy row is malformed. It remains
                            // hidden until repaired through an authorized
                            // business workflow; no data is mutated here.
                            cache.remove(change.doc.id);
                            continue;
                          }
                          if (stopped) return;
                          cache[invoice.id] = invoice;
                        }
                        initializedBranches.add(branchKey);
                        publishIfReady(profiles.length);
                      })
                      .catchError((Object error, StackTrace stackTrace) {
                        fail(error, stackTrace);
                      });
                }, onError: fail);
            subscriptions.add(subscription);
          }
        }
      } catch (error, stackTrace) {
        fail(error, stackTrace);
      }
    }

    controller.onListen = () => unawaited(start());
    controller.onCancel = stop;
    return controller.stream;
  }

  Future<TenantBillInvoice> _loadInvoice(
    DocumentSnapshot<Map<String, dynamic>> invoiceDoc, {
    required String userDocumentId,
    required QueryDocumentSnapshot<Map<String, dynamic>> profile,
    required String uid,
  }) async {
    // The indexed list query uses recipient metadata so Firestore can
    // authorize it. Re-read each parent by document ID; this applies the
    // stricter relationship checks against the linked Tenant and Contract.
    final checkedInvoice = await _db
        .collection('Invoices')
        .doc(invoiceDoc.id)
        .get(_server);
    _checkSession(uid);
    final data = checkedInvoice.data();
    if (data == null) {
      throw StateError('Hóa đơn ${invoiceDoc.id} đã thay đổi khi đang tải.');
    }
    final tenantProfileId = profile.id;
    if (data['invoice_id'] != invoiceDoc.id ||
        data['tenant_id'] != tenantProfileId) {
      throw FormatException('Hóa đơn ${invoiceDoc.id} không hợp lệ.');
    }
    final embeddedLines = data['line_items'];
    final hasEmbeddedLines = embeddedLines is List && embeddedLines.isNotEmpty;
    final details = hasEmbeddedLines
        ? embeddedLines
              .whereType<Map>()
              .map((line) => Map<String, dynamic>.from(line))
              .toList()
        : await _legacyDetails(
            invoiceDoc.id,
            data,
            userDocumentId,
            uid,
            tenantProfileId,
          );
    var paymentHistoryAvailable = true;
    var paymentDocuments =
        const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    try {
      final byId = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
      for (final linkedUserId in <String?>[userDocumentId, null]) {
        final paymentSnapshot = await _db
            .collection('PaymentTransactions')
            .where('invoice_id', isEqualTo: invoiceDoc.id)
            .where('tenant_id', isEqualTo: profile.id)
            .where('owner_id', isEqualTo: profile.data()['owner_id'])
            .where('tenant_user_id', isEqualTo: linkedUserId)
            .get(_server);
        for (final document in paymentSnapshot.docs) {
          byId[document.id] = document;
        }
      }
      paymentDocuments = byId.values.toList(growable: false);
    } on FirebaseException catch (error) {
      // Older deployed Rules may allow a Tenant to read the invoice itself
      // while still denying PaymentTransactions. That optional history query
      // must not hide the invoice. The invoice's own paid/remaining snapshots
      // remain authoritative; other Firestore errors still fail the load.
      if (error.code != 'permission-denied') rethrow;
      paymentHistoryAvailable = false;
    }
    _checkSession(uid);
    return _mapInvoice(
      invoiceDoc.id,
      data,
      details,
      embeddedDetails: hasEmbeddedLines,
      paymentDocuments: paymentDocuments,
      paymentHistoryAvailable: paymentHistoryAvailable,
      userDocumentId: userDocumentId,
      tenantProfileId: tenantProfileId,
      profileOwnerId: profile.data()['owner_id'] as String,
    );
  }

  Future<List<Map<String, dynamic>>> _legacyDetails(
    String invoiceId,
    Map<String, dynamic> invoice,
    String userDocumentId,
    String uid,
    String tenantProfileId,
  ) async {
    final declaredIds = invoice['detail_ids'];
    final detailCount = invoice['detail_count'];
    final ids = declaredIds is List && declaredIds.every((id) => id is String)
        ? declaredIds.cast<String>()
        : detailCount is int && detailCount > 0 && detailCount <= 20
        ? List.generate(detailCount, (index) => '${invoiceId}_$index')
        : const <String>[];
    if (ids.isNotEmpty) {
      final documents = await Future.wait(
        ids.map((id) => _db.collection('InvoiceDetails').doc(id).get(_server)),
      );
      _checkSession(uid);
      if (documents.any((document) => !document.exists)) {
        throw FormatException(
          'Không tìm thấy đầy đủ chi tiết hóa đơn $invoiceId.',
        );
      }
      return documents
          .map((document) => document.data()!)
          .toList(growable: false);
    }

    // Legacy invoices may not carry detail IDs. Retain the scoped query for
    // that schema; current Hybrid invoices always include detail_ids.
    final byId = <String, Map<String, dynamic>>{};
    for (final linkedUserId in <String?>[userDocumentId, null]) {
      final snapshot = await _db
          .collection('InvoiceDetails')
          .where('invoice_id', isEqualTo: invoiceId)
          .where('tenant_id', isEqualTo: tenantProfileId)
          .where('owner_id', isEqualTo: invoice['owner_id'])
          .where('tenant_user_id', isEqualTo: linkedUserId)
          .get(_server);
      _checkSession(uid);
      for (final document in snapshot.docs) {
        byId[document.id] = document.data();
      }
    }
    return byId.values.toList(growable: false);
  }

  bool _accountScopeMatches(Object? storedUserId, String currentUserId) =>
      storedUserId == null || storedUserId == currentUserId;

  TenantBillInvoice _mapInvoice(
    String id,
    Map<String, dynamic> data,
    List<Map<String, dynamic>> details, {
    required bool embeddedDetails,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> paymentDocuments,
    required bool paymentHistoryAvailable,
    required String userDocumentId,
    required String tenantProfileId,
    required String profileOwnerId,
  }) {
    final billingPeriod = data['billing_period'];
    final period = _period(data['period_start'], billingPeriod);
    // Invoices issued before the unified snapshot schema stored issued_at.
    // Keep those historical invoices readable without changing their data.
    final createdAt = _date(data['created_at']) ?? _date(data['issued_at']);
    final dueDate = _date(data['due_date']);
    final total = data['total_amount'];
    final contractId = data['contract_id'];
    final storedStatus = data['invoice_status'];
    if (!['PAID', 'PARTIALLY_PAID', 'UNPAID'].contains(storedStatus)) {
      throw FormatException('Trạng thái hóa đơn không hợp lệ: $storedStatus');
    }
    if (data['tenant_id'] != tenantProfileId ||
        !_accountScopeMatches(data['tenant_user_id'], userDocumentId) ||
        data['owner_id'] != profileOwnerId ||
        (data['property_id'] != null && data['property_id'] is! String) ||
        (data['property_name'] != null && data['property_name'] is! String) ||
        (data['room_code'] != null && data['room_code'] is! String) ||
        contractId is! String ||
        contractId.isEmpty ||
        total is! int ||
        total < 0 ||
        createdAt == null ||
        dueDate == null) {
      throw FormatException('Thông tin hóa đơn $id không đầy đủ.');
    }

    final lines = <TenantBillLine>[];
    for (final item in details) {
      if (!embeddedDetails &&
          item['invoice_detail_id'] is String &&
          item['invoice_id'] != null &&
          (item['invoice_id'] != id ||
              !_accountScopeMatches(item['tenant_user_id'], userDocumentId) ||
              item['owner_id'] != profileOwnerId ||
              item['tenant_id'] != tenantProfileId ||
              item['contract_id'] != contractId ||
              item['billing_period'] != billingPeriod)) {
        // Embedded line snapshots intentionally carry no duplicate account
        // metadata. Legacy InvoiceDetails still must match the relationship.
        throw FormatException('Chi tiết hóa đơn $id không khớp hồ sơ thuê.');
      }
      lines.add(_mapLine(item));
    }
    if (lines.isEmpty ||
        lines.fold<int>(
              0,
              (runningTotal, line) => runningTotal + line.amount,
            ) !=
            total) {
      throw FormatException('Tổng tiền hóa đơn $id không khớp chi tiết.');
    }

    final payments = <TenantBillPayment>[];
    for (final doc in paymentDocuments) {
      final payment = doc.data();
      final paidAt =
          _date(payment['paid_at']) ?? _date(payment['confirmed_at']);
      if (payment['transaction_status'] != 'SUCCESS' ||
          payment['invoice_id'] != id ||
          !_accountScopeMatches(payment['tenant_user_id'], userDocumentId) ||
          payment['tenant_id'] != tenantProfileId ||
          payment['owner_id'] != profileOwnerId ||
          payment['amount'] is! int ||
          paidAt == null) {
        continue;
      }
      payments.add(
        TenantBillPayment(
          amount: payment['amount'] as int,
          method: paymentMethodLabel(payment['payment_method'] as String?),
          paidAt: paidAt,
          confirmedBy: 'Chủ nhà',
          note: payment['note'] is String ? payment['note'] as String : '',
          paymentMethod: payment['payment_method'] as String?,
          providerOrderCode: payment['provider_order_code'] is int
              ? payment['provider_order_code'] as int
              : null,
        ),
      );
    }
    payments.sort((a, b) => b.paidAt.compareTo(a.paidAt));
    final paidFromPayments = payments.fold<int>(
      0,
      (runningTotal, item) => runningTotal + item.amount,
    );
    final paidAmount = storedStatus == 'PAID' && paymentDocuments.isEmpty
        ? total
        : ((data['paid_amount'] as int?) ?? paidFromPayments);
    final remainingAmount =
        ((data['remaining_amount'] as int?) ?? (total - paidAmount)).clamp(
          0,
          total,
        );
    final today = DateTime.now();
    final status = remainingAmount == 0
        ? TenantBillStatus.paid
        : dueDate.isBefore(DateTime(today.year, today.month, today.day))
        ? TenantBillStatus.overdue
        : paidAmount > 0
        ? TenantBillStatus.partiallyPaid
        : TenantBillStatus.unpaid;

    final propertyId = data['property_id'];
    final propertyName = data['property_name'];
    final roomCode = data['room_code'];
    return TenantBillInvoice(
      id: id,
      code: id.toUpperCase(),
      tenantId: userDocumentId,
      tenantProfileId: tenantProfileId,
      period: period,
      // Rules validate property_id against the trusted Contract on the
      // document read. Labels are used only when that checked snapshot exists;
      // Tenant does not need read permission for Rooms or Properties.
      roomCode:
          propertyId is String &&
              roomCode is String &&
              roomCode.trim().isNotEmpty
          ? roomCode
          : 'Phòng',
      propertyName:
          propertyId is String &&
              propertyName is String &&
              propertyName.trim().isNotEmpty
          ? propertyName
          : 'Nhà trọ',
      createdAt: createdAt,
      dueDate: dueDate,
      status: status,
      lines: List.unmodifiable(lines),
      totalAmountSnapshot: total,
      paidAmountSnapshot: paidAmount.clamp(0, total),
      remainingAmountSnapshot: remainingAmount,
      payments: List.unmodifiable(payments),
      paymentHistoryAvailable: paymentHistoryAvailable,
    );
  }

  TenantBillLine _mapLine(Map<String, dynamic> data) {
    final utilityType = data['utility_type'];
    final kind = switch (utilityType ?? data['fee_type']) {
      'ELECTRICITY' => TenantBillLineKind.electricity,
      'WATER' => TenantBillLineKind.water,
      'RENT' => TenantBillLineKind.rent,
      'SERVICE' => TenantBillLineKind.service,
      'OTHER' => TenantBillLineKind.other,
      final value => throw FormatException('Loại chi phí không hợp lệ: $value'),
    };
    // Legacy InvoiceDetails used `name`; current embedded snapshots use
    // `description`. Both are immutable invoice-time labels.
    final label = data['description'] ?? data['name'];
    final quantity = data['quantity'];
    final unitPrice = data['unit_price'];
    final amount = data['amount'];
    final chargeKind = data['charge_kind'];
    final validAmount =
        quantity is int &&
        unitPrice is int &&
        amount is int &&
        (chargeKind == 'DISCOUNT'
            ? amount == -(quantity * unitPrice)
            : amount == quantity * unitPrice);
    if (label is! String ||
        label.trim().isEmpty ||
        quantity is! int ||
        quantity < 0 ||
        unitPrice is! int ||
        unitPrice < 0 ||
        amount is! int ||
        !validAmount ||
        (chargeKind != null &&
            (kind != TenantBillLineKind.other ||
                chargeKind != 'SURCHARGE' && chargeKind != 'DISCOUNT'))) {
      throw const FormatException('Dòng chi tiết hóa đơn không hợp lệ.');
    }

    String? detail;
    if (chargeKind == 'SURCHARGE' || chargeKind == 'DISCOUNT') {
      detail = 'Chỉ áp dụng cho kỳ hóa đơn này';
    } else if (kind == TenantBillLineKind.rent) {
      final method = data['rent_calculation_method'];
      final monthlyRent = data['monthly_rent_snapshot'];
      final days = data['rent_days'];
      final periodDays = data['rent_period_days'];
      final start = _date(data['rent_start_date']);
      final end = _date(data['rent_end_date']);
      if (method is String &&
          monthlyRent is int &&
          start != null &&
          end != null) {
        final range = '${formatDate(start)}–${formatDate(end)}';
        if (method == 'FULL_MONTH') {
          detail =
              'Tính trọn tháng · Giá hợp đồng ${formatVnd(monthlyRent)}/tháng · Thời gian thuê $range';
        } else if (method == 'ACTUAL_DAYS' &&
            days is int &&
            periodDays is int) {
          detail =
              'Theo ngày thuê thực tế · Giá hợp đồng ${formatVnd(monthlyRent)}/tháng · $range · $days/$periodDays ngày · ${formatVnd(monthlyRent)} × $days ÷ $periodDays';
        }
      }
    } else if (kind == TenantBillLineKind.electricity ||
        kind == TenantBillLineKind.water) {
      final previous = data['previous_reading'];
      final current = data['current_reading'];
      final unit = data['unit'];
      final mode = data['utility_billing_mode'];
      final personCount = data['person_count'];
      if (mode == 'BY_KWH' || mode == 'BY_M3') {
        if (previous is! int ||
            current is! int ||
            current < previous ||
            unit is! String) {
          throw const FormatException(
            'Chỉ số điện nước trên hóa đơn không hợp lệ.',
          );
        }
        detail =
            'Theo ${mode == 'BY_KWH' ? 'kWh' : 'm³'} · Chỉ số $previous → $current $unit · $quantity × ${formatVnd(unitPrice)}/$unit';
      } else if (mode == 'BY_PERSON') {
        if (personCount is! int || personCount < 1) {
          throw const FormatException('Số người trên hóa đơn không hợp lệ.');
        }
        detail =
            'Theo đầu người · $personCount người × ${formatVnd(unitPrice)}/người';
      } else if (mode == 'FIXED_PER_ROOM') {
        detail = 'Cố định theo phòng · ${formatVnd(unitPrice)}';
      } else if (previous is int &&
          current is int &&
          current >= previous &&
          unit is String) {
        detail = 'Chỉ số $previous → $current $unit';
      } else {
        throw const FormatException(
          'Phương thức tính điện nước trên hóa đơn không hợp lệ.',
        );
      }
    }
    return TenantBillLine(
      kind: kind,
      label: data['charge_kind'] == 'DISCOUNT'
          ? 'Giảm giá · $label'
          : data['charge_kind'] == 'SURCHARGE'
          ? 'Phụ phí · $label'
          : label,
      detail: detail,
      amount: amount,
      chargeKind: data['charge_kind'] as String?,
    );
  }

  static DateTime _period(Object? value, Object? billingPeriod) {
    final periodStart = _date(value);
    if (periodStart != null) {
      return DateTime(periodStart.year, periodStart.month);
    }
    if (billingPeriod is String) {
      final match = RegExp(
        r'^(0[1-9]|1[0-2])/(19|20)\d{2}$',
      ).firstMatch(billingPeriod);
      if (match != null) {
        final parts = billingPeriod.split('/');
        return DateTime(int.parse(parts[1]), int.parse(parts[0]));
      }
    }
    throw const FormatException('Kỳ thanh toán của hóa đơn không hợp lệ.');
  }

  static DateTime? _date(Object? value) => switch (value) {
    Timestamp timestamp => timestamp.toDate(),
    DateTime date => date,
    _ => null,
  };
}
