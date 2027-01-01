import 'dart:convert';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/network/firebase_environment.dart';
import '../../../room/data/datasources/firestore_room_data_source.dart';
import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/owner_contract.dart';
import '../../domain/repositories/owner_contract_repository.dart';

class ContractFirestoreOperationException implements Exception {
  const ContractFirestoreOperationException(this.operation, this.code);

  final String operation;
  final String code;

  @override
  String toString() => '$operation (Firestore: $code)';
}

class FirestoreOwnerContractRepository implements OwnerContractRepository {
  FirestoreOwnerContractRepository(this._firestore, this._auth, this._rooms);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirestoreRoomDataSource _rooms;
  static const _server = GetOptions(source: Source.server);

  Future<T> _firestoreStep<T>(
    String operation,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on FirebaseException catch (error) {
      developer.log('$operation: ${error.code}', name: 'rentflow.contract');
      throw ContractFirestoreOperationException(operation, error.code);
    }
  }

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw StateError('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.');
    }
    return uid;
  }

  void _checkSession(String uid) {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Phiên đăng nhập đã thay đổi. Vui lòng đăng nhập lại.');
    }
  }

  String _normalizePhone(String phone) {
    final normalized = phone.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^0\d{9}$').hasMatch(normalized)) {
      throw const FormatException(
        'Số điện thoại gồm 10 chữ số, bắt đầu bằng 0.',
      );
    }
    return normalized;
  }

  String _phoneHash(String phone) =>
      sha256.convert(utf8.encode(phone)).toString();

  DocumentReference<Map<String, dynamic>> _phoneIndex(
    String uid,
    String phone,
  ) => _firestore
      .collection('OwnerTenantPhoneIndexes')
      .doc(uid)
      .collection('phones')
      .doc(_phoneHash(phone));

  @override
  Future<ContractTenant?> findTenantByPhone(String phone) async {
    final uid = _uid();
    final normalized = _normalizePhone(phone);
    final index = await _firestoreStep(
      'Đọc chỉ mục người thuê',
      () => _phoneIndex(uid, normalized).get(_server),
    );
    _checkSession(uid);
    final ownedTenants = await _firestoreStep(
      'Kiểm tra hồ sơ người thuê trùng số điện thoại',
      () => _firestore
          .collection('Tenants')
          .where('owner_id', isEqualTo: uid)
          .get(_server),
    );
    _checkSession(uid);
    final matches = ownedTenants.docs.where((doc) {
      final phoneNumber = doc.data()['phone_number'];
      return phoneNumber is String &&
          phoneNumber.replaceAll(RegExp(r'\s'), '') == normalized;
    }).toList();
    if (!index.exists) {
      if (matches.isNotEmpty) {
        throw StateError(
          'Hồ sơ người thuê đã tồn tại nhưng chưa có chỉ mục. '
          'Cần đối soát trước khi tạo hợp đồng.',
        );
      }
      return null;
    }
    final id = index.data()?['tenant_id'];
    if (id is! String || id.isEmpty || id.contains('/')) {
      throw const FormatException('Chỉ mục người thuê không hợp lệ.');
    }
    final snapshot = await _firestoreStep(
      'Đọc hồ sơ người thuê',
      () => _firestore.collection('Tenants').doc(id).get(_server),
    );
    _checkSession(uid);
    final data = snapshot.data();
    if (data == null) {
      throw const FormatException(
        'Không tìm thấy hồ sơ trong chỉ mục người thuê.',
      );
    }
    if (data['owner_id'] != uid ||
        data['tenant_id'] != id ||
        data['profile_status'] == 'ARCHIVED' ||
        data['phone_number'] != normalized ||
        data['phone_index_hash'] != _phoneHash(normalized) ||
        data['full_name'] is! String) {
      throw const FormatException('Hồ sơ người thuê không hợp lệ.');
    }
    if (matches.length != 1 || matches.single.id != id) {
      throw StateError(
        'Hồ sơ người thuê trùng hoặc không khớp chỉ mục. '
        'Cần đối soát trước khi tạo hợp đồng.',
      );
    }
    return ContractTenant(
      id: id,
      name: data['full_name'] as String,
      phone: normalized,
    );
  }

  @override
  Future<String> createContract(ContractDraft draft) async {
    final uid = _uid();
    final phone = _normalizePhone(draft.tenantPhone);
    final name = draft.tenantName.trim();
    if (name.length < 2 ||
        name.length > 120 ||
        draft.monthlyRent < 0 ||
        draft.depositAmount < 0 ||
        draft.note.length > 2000 ||
        !draft.endDate.isAfter(DateTime.now())) {
      throw const FormatException('Thông tin hợp đồng không hợp lệ.');
    }
    final matchedTenant = await findTenantByPhone(phone);
    if (matchedTenant?.id != draft.reuseTenantId) {
      throw StateError('Người thuê đã thay đổi. Vui lòng xác nhận lại.');
    }
    _checkSession(uid);
    final inventory = await _firestoreStep(
      'Đọc nhà trọ và phòng',
      _rooms.getInventory,
    );
    _checkSession(uid);
    if (!inventory.properties.any(
          (item) =>
              item.id == draft.propertyId &&
              item.status == PropertyStatus.active,
        ) ||
        !inventory.rooms.any(
          (item) =>
              item.id == draft.roomId &&
              item.propertyId == draft.propertyId &&
              item.status == RoomStatus.vacant,
        )) {
      throw StateError(
        'Phòng không còn trống hoặc không thuộc nhà trọ đã chọn.',
      );
    }
    final existing = await _firestoreStep(
      'Kiểm tra hợp đồng hiện có',
      () => _firestore
          .collection('Contracts')
          .where('room_id', isEqualTo: draft.roomId)
          .get(_server),
    );
    _checkSession(uid);
    final now = DateTime.now();
    for (final doc in existing.docs) {
      final data = doc.data();
      if (data['contract_status'] is! String ||
          data['end_date'] is! Timestamp) {
        throw const FormatException('Không thể xác minh hợp đồng hiện có.');
      }
      if (data['contract_status'] == 'ACTIVE' &&
          (data['end_date'] as Timestamp).toDate().isAfter(now)) {
        throw StateError('Phòng đã có hợp đồng còn hiệu lực.');
      }
    }

    final indexRef = _phoneIndex(uid, phone);
    final newTenantRef = _firestore.collection('Tenants').doc();
    final propertyRef = _firestore
        .collection('Properties')
        .doc(draft.propertyId);
    final roomRef = _firestore.collection('Rooms').doc(draft.roomId);
    final lockRef = _firestore
        .collection('ContractRoomLocks')
        .doc(draft.roomId);
    final contractRef = _firestore.collection('Contracts').doc();
    final billingSummaryRef = _firestore
        .collection('ContractBillingSummaries')
        .doc(contractRef.id);
    try {
      await _firestoreStep(
        'Lưu transaction hợp đồng và phòng',
        () => _firestore.runTransaction((transaction) async {
          final property = await _firestoreStep(
            'Đọc nhà trọ trong transaction',
            () => transaction.get(propertyRef),
          );
          final room = await _firestoreStep(
            'Đọc phòng trong transaction',
            () => transaction.get(roomRef),
          );
          final index = await _firestoreStep(
            'Đọc chỉ mục người thuê trong transaction',
            () => transaction.get(indexRef),
          );
          final lock = await _firestoreStep(
            'Đọc khóa hợp đồng trong transaction',
            () => transaction.get(lockRef),
          );
          final existingTenantId = index.data()?['tenant_id'];
          if (index.exists &&
              (existingTenantId is! String ||
                  existingTenantId.isEmpty ||
                  existingTenantId.contains('/'))) {
            throw const FormatException('Chỉ mục người thuê không hợp lệ.');
          }
          final tenantRef = index.exists
              ? _firestore.collection('Tenants').doc(existingTenantId as String)
              : newTenantRef;
          final tenant = index.exists
              ? await _firestoreStep(
                  'Đọc người thuê trong transaction',
                  () => transaction.get(tenantRef),
                )
              : null;
          DocumentSnapshot<Map<String, dynamic>>? previousContract;
          final previousId = lock.data()?['contract_id'];
          if (!lock.exists ||
              lock.data()?['owner_id'] != uid ||
              lock.data()?['property_id'] != draft.propertyId ||
              lock.data()?['room_id'] != draft.roomId) {
            throw StateError('Phòng chưa được đối soát khóa hợp đồng.');
          }
          if (previousId != null) {
            if (previousId is! String ||
                previousId.isEmpty ||
                previousId.contains('/')) {
              throw const FormatException('Khóa hợp đồng không hợp lệ.');
            }
            previousContract = await _firestoreStep(
              'Đọc hợp đồng trước đó trong transaction',
              () => transaction.get(
                _firestore.collection('Contracts').doc(previousId),
              ),
            );
          }
          _checkSession(uid);
          if (property.data()?['owner_id'] != uid ||
              property.data()?['property_status'] == 'INACTIVE' ||
              room.data()?['property_id'] != draft.propertyId ||
              room.data()?['archived_at'] != null ||
              room.data()?['room_status'] != 'AVAILABLE') {
            throw StateError(
              'Phòng không còn trống hoặc không thuộc nhà trọ đã chọn.',
            );
          }
          if (previousContract != null) {
            final previous = previousContract.data();
            if (previous == null ||
                previous['end_date'] is! Timestamp ||
                previous['contract_status'] is! String) {
              throw const FormatException(
                'Không thể xác minh hợp đồng trước đó.',
              );
            }
            if (previous['contract_status'] == 'ACTIVE' &&
                (previous['end_date'] as Timestamp).toDate().isAfter(
                  DateTime.now(),
                )) {
              throw StateError('Phòng đã có hợp đồng còn hiệu lực.');
            }
          }
          if (index.exists) {
            final data = tenant?.data();
            if (data == null ||
                draft.reuseTenantId != tenantRef.id ||
                data['owner_id'] != uid ||
                data['profile_status'] == 'ARCHIVED' ||
                data['phone_number'] != phone ||
                data['phone_index_hash'] != _phoneHash(phone) ||
                data['tenant_id'] != tenantRef.id) {
              throw StateError('Người thuê đã tồn tại. Vui lòng xác nhận lại.');
            }
          } else {
            if (draft.reuseTenantId != null) {
              throw StateError(
                'Hồ sơ người thuê đã thay đổi. Vui lòng thử lại.',
              );
            }
            transaction.set(tenantRef, {
              'tenant_id': tenantRef.id,
              'owner_id': uid,
              'user_id': null,
              'link_status': 'UNLINKED',
              'linked_at': null,
              'linked_by': null,
              'full_name': name,
              'phone_number': phone,
              'phone_index_hash': _phoneHash(phone),
              'created_for_contract_id': contractRef.id,
              'email': '',
              'identity_info': <String, dynamic>{},
              'created_at': FieldValue.serverTimestamp(),
              'updated_at': FieldValue.serverTimestamp(),
            });
            transaction.set(indexRef, {
              'tenant_id': tenantRef.id,
              'created_at': FieldValue.serverTimestamp(),
            });
          }
          transaction.set(contractRef, {
            'owner_id': uid,
            'property_id': draft.propertyId,
            'room_id': draft.roomId,
            'tenant_id': tenantRef.id,
            'representative_tenant_id': tenantRef.id,
            'contract_status': 'ACTIVE',
            'start_date': FieldValue.serverTimestamp(),
            'move_in_date': FieldValue.serverTimestamp(),
            'end_date': Timestamp.fromDate(draft.endDate),
            'move_out_date': null,
            'monthly_rent': draft.monthlyRent,
            'deposit_amount': draft.depositAmount,
            'note': draft.note.trim(),
            'created_by': uid,
            'signed_at': FieldValue.serverTimestamp(),
            'created_at': FieldValue.serverTimestamp(),
            'updated_at': FieldValue.serverTimestamp(),
          });
          if (FirebaseEnvironment.useContractBillingSummaries) {
            transaction.set(billingSummaryRef, {
              'contract_id': contractRef.id,
              'owner_id': uid,
              'unpaid_invoice_count': 0,
              'initialized': true,
              'schema_version': 2,
              'updated_at': FieldValue.serverTimestamp(),
              'last_operation_type': 'CONTRACT_CREATED',
              'last_operation_id': contractRef.id,
              'last_invoice_id': '',
            });
          }
          transaction.set(lockRef, {
            'owner_id': uid,
            'property_id': draft.propertyId,
            'room_id': draft.roomId,
            'contract_id': contractRef.id,
            'updated_at': FieldValue.serverTimestamp(),
          });
          transaction.update(roomRef, {
            'room_status': 'OCCUPIED',
            'updated_at': FieldValue.serverTimestamp(),
          });
        }),
      );
    } on ContractFirestoreOperationException catch (error) {
      if (error.operation != 'Lưu transaction hợp đồng và phòng' ||
          error.code != 'permission-denied' ||
          draft.reuseTenantId != null) {
        rethrow;
      }
      _checkSession(uid);
      final currentTenant = await findTenantByPhone(phone);
      _checkSession(uid);
      if (currentTenant != null) {
        throw StateError(
          'Người thuê đã xuất hiện trong lúc lưu. Vui lòng xác nhận lại; '
          'nếu lỗi tiếp tục, kiểm tra quyền Firestore.',
        );
      }
      rethrow;
    }
    _checkSession(uid);
    return contractRef.id;
  }

  @override
  Future<void> terminateContract(ContractTerminationDraft draft) async {
    if (!FirebaseEnvironment.useContractBillingSummaries) {
      throw StateError(
        'Thanh lý hợp đồng đang tạm khóa trong phiên bản hiện tại.',
      );
    }
    final uid = _uid();
    final reason = draft.reason.trim();
    final note = draft.note.trim();
    final deductionReason = draft.depositDeductionReason.trim();
    final settlementNote = draft.settlementNote.trim();
    final finalInvoiceDecision = draft.finalInvoiceDecision;
    final finalInvoiceId = draft.finalInvoiceId?.trim();
    final actualDay = DateTime(
      draft.actualEndDate.year,
      draft.actualEndDate.month,
      draft.actualEndDate.day,
    );
    final today = DateTime.now();
    if (draft.contractId.isEmpty ||
        draft.contractId.contains('/') ||
        reason.length < 2 ||
        reason.length > 500 ||
        note.length > 2000 ||
        settlementNote.length > 2000 ||
        !const {
          'FINAL_INVOICE_ISSUED',
          'NO_ADDITIONAL_INVOICE',
        }.contains(finalInvoiceDecision) ||
        (finalInvoiceDecision == 'FINAL_INVOICE_ISSUED' &&
            (finalInvoiceId == null ||
                finalInvoiceId.isEmpty ||
                finalInvoiceId.contains('/'))) ||
        (finalInvoiceDecision == 'NO_ADDITIONAL_INVOICE' &&
            finalInvoiceId != null) ||
        draft.depositReceivedAmount < 0 ||
        draft.depositDeductionAmount < 0 ||
        draft.depositDeductionAmount > draft.depositReceivedAmount ||
        (draft.depositDeductionAmount > 0 && deductionReason.length < 2) ||
        (draft.refundAmount > 0 && !draft.depositRefundConfirmed) ||
        actualDay.isAfter(DateTime(today.year, today.month, today.day))) {
      throw const FormatException(
        'Thông tin thanh lý hoặc quyết toán không hợp lệ.',
      );
    }

    final contractRef = _firestore
        .collection('Contracts')
        .doc(draft.contractId);
    final initial = await _firestoreStep(
      'Đọc hợp đồng trước khi thanh lý',
      () => contractRef.get(_server),
    );
    _checkSession(uid);
    final initialData = initial.data();
    if (initialData == null ||
        initialData['owner_id'] != uid ||
        initialData['contract_status'] != 'ACTIVE') {
      throw StateError('Hợp đồng không thuộc Owner hoặc đã được kết thúc.');
    }
    final contractRoomId = initialData['room_id'];
    final propertyId = initialData['property_id'];
    final tenantId = initialData['tenant_id'];
    final depositAmount = initialData['deposit_amount'];
    if (contractRoomId is! String ||
        propertyId is! String ||
        tenantId is! String ||
        depositAmount is! int) {
      throw const FormatException('Dữ liệu hợp đồng không hợp lệ.');
    }
    final startDate =
        (initialData['move_in_date'] as Timestamp?)?.toDate() ??
        (initialData['start_date'] as Timestamp?)?.toDate();
    if (startDate == null ||
        actualDay.isBefore(
          DateTime(startDate.year, startDate.month, startDate.day),
        )) {
      throw const FormatException(
        'Ngày thanh lý không được trước ngày nhận phòng.',
      );
    }

    final roomRef = _firestore.collection('Rooms').doc(contractRoomId);
    final propertyRef = _firestore.collection('Properties').doc(propertyId);
    final lockRef = _firestore
        .collection('ContractRoomLocks')
        .doc(contractRoomId);
    final tenantRef = _firestore.collection('Tenants').doc(tenantId);
    final notificationId = '${draft.contractId}_CONTRACT_TERMINATED';
    final notificationRef = _firestore
        .collection('Notifications')
        .doc(notificationId);
    final billingSummaryRef = _firestore
        .collection('ContractBillingSummaries')
        .doc(draft.contractId);

    await _firestoreStep(
      'Lưu thanh lý hợp đồng và giải phóng phòng',
      () => _firestore.runTransaction((transaction) async {
        final contract = await transaction.get(contractRef);
        final room = await transaction.get(roomRef);
        final property = await transaction.get(propertyRef);
        final lock = await transaction.get(lockRef);
        final tenant = await transaction.get(tenantRef);
        final notification = await transaction.get(notificationRef);
        final billingSummary = await transaction.get(billingSummaryRef);
        // Re-run this query on each transaction attempt. Invoice issuance
        // reads this contract in its transaction, serializing issuance with
        // termination; a retry then sees a newly issued invoice.
        final invoiceQuery = await _firestoreStep(
          'Kiểm tra hóa đơn của hợp đồng',
          () => _firestore
              .collection('Invoices')
              .where('contract_id', isEqualTo: draft.contractId)
              .where('owner_id', isEqualTo: uid)
              .where('room_id', isEqualTo: contractRoomId)
              .get(_server),
        );
        final invoices = await Future.wait(
          invoiceQuery.docs.map(
            (invoice) => transaction.get(invoice.reference),
          ),
        );
        _checkSession(uid);

        final data = contract.data();
        final billingSummaryData = billingSummary.data();
        final roomData = room.data();
        final tenantData = tenant.data();
        if (data == null ||
            data['owner_id'] != uid ||
            data['property_id'] != propertyId ||
            data['room_id'] != contractRoomId ||
            data['tenant_id'] != tenantId ||
            data['contract_status'] != 'ACTIVE' ||
            property.data()?['owner_id'] != uid ||
            roomData?['property_id'] != propertyId ||
            !lock.exists ||
            lock.data()?['owner_id'] != uid ||
            lock.data()?['property_id'] != propertyId ||
            lock.data()?['room_id'] != contractRoomId ||
            lock.data()?['contract_id'] != draft.contractId) {
          throw StateError('Hợp đồng, phòng hoặc khóa phòng đã thay đổi.');
        }
        if (depositAmount < 0 || draft.depositReceivedAmount < 0) {
          throw const FormatException('Tiền cọc không hợp lệ.');
        }
        if (billingSummaryData == null ||
            billingSummaryData['contract_id'] != draft.contractId ||
            billingSummaryData['owner_id'] != uid ||
            billingSummaryData['initialized'] != true ||
            billingSummaryData['schema_version'] != 2 ||
            billingSummaryData['unpaid_invoice_count'] is! int) {
          throw StateError(
            'Sổ tổng hợp hóa đơn chưa được đối soát. Cần hoàn tất migration trước khi thanh lý.',
          );
        }
        if (billingSummaryData['unpaid_invoice_count'] != 0) {
          throw StateError(
            'Cần thanh toán đủ hóa đơn trước khi thanh lý hợp đồng.',
          );
        }
        for (var index = 0; index < invoices.length; index++) {
          final invoice = invoices[index].data();
          if (invoice == null || invoice['contract_id'] != draft.contractId) {
            throw const FormatException(
              'Không xác minh được hóa đơn của hợp đồng.',
            );
          }
          final total = invoice['total_amount'];
          final paid = invoice['paid_amount'] ?? 0;
          final remaining =
              invoice['remaining_amount'] ??
              (total is int && paid is int ? total - paid : null);
          if (total is! int ||
              paid is! int ||
              remaining is! int ||
              total < 0 ||
              paid < 0 ||
              remaining < 0 ||
              paid + remaining != total) {
            throw const FormatException('Dữ liệu số dư hóa đơn không hợp lệ.');
          }
          if (remaining > 0) {
            throw StateError(
              'Cần thanh toán đủ hóa đơn ${invoice['invoice_id'] ?? invoiceQuery.docs[index].id} trước khi thanh lý.',
            );
          }
        }
        if (finalInvoiceId != null) {
          final finalInvoice = invoices
              .where((snapshot) => snapshot.id == finalInvoiceId)
              .firstOrNull
              ?.data();
          if (finalInvoice == null ||
              finalInvoice['contract_id'] != draft.contractId ||
              finalInvoice['owner_id'] != uid ||
              finalInvoice['room_id'] != contractRoomId ||
              finalInvoice['invoice_status'] != 'PAID' ||
              finalInvoice['remaining_amount'] != 0) {
            throw const FormatException(
              'Hóa đơn tất toán chưa tồn tại hoặc chưa được thanh toán đủ.',
            );
          }
        }
        if (notification.exists) {
          throw StateError(
            'Thông báo thanh lý đã tồn tại; không thể ghi trùng.',
          );
        }
        final refund =
            draft.depositReceivedAmount - draft.depositDeductionAmount;
        if (refund > 0 && !draft.depositRefundConfirmed) {
          throw StateError('Hãy xác nhận đã hoàn trả tiền cọc thực tế.');
        }

        final now = FieldValue.serverTimestamp();
        transaction.update(contractRef, {
          'contract_status': 'ENDED',
          'move_out_date': Timestamp.fromDate(actualDay),
          'termination_reason': reason,
          'termination_note': note,
          'terminated_at': now,
          'terminated_by': uid,
          'deposit_settlement': {
            'deposit_received_amount': draft.depositReceivedAmount,
            'deduction_amount': draft.depositDeductionAmount,
            'deduction_reason': deductionReason,
            'refund_amount': refund,
            'refund_confirmed': draft.depositRefundConfirmed,
            'settlement_note': settlementNote,
            'final_invoice_decision': finalInvoiceDecision,
            'final_invoice_id': finalInvoiceId,
            'confirmed_by': uid,
            'confirmed_at': now,
          },
          'updated_at': now,
        });
        transaction.update(billingSummaryRef, {
          'updated_at': now,
          'last_operation_type': 'CONTRACT_TERMINATED',
          'last_operation_id': draft.contractId,
          'last_invoice_id': '',
        });
        transaction.update(roomRef, {
          'room_status': 'AVAILABLE',
          'updated_at': now,
        });
        transaction.update(lockRef, {'contract_id': null, 'updated_at': now});

        if (tenantData != null &&
            tenantData['owner_id'] == uid &&
            tenantData['link_status'] == 'LINKED' &&
            tenantData['user_id'] is String &&
            (tenantData['user_id'] as String).isNotEmpty) {
          transaction.set(notificationRef, {
            'notification_id': notificationId,
            'notification_type': 'CONTRACT_TERMINATED',
            'recipient_user_id': tenantData['user_id'],
            'recipient_role': 'TENANT',
            'owner_id': uid,
            'tenant_id': tenantId,
            'contract_id': draft.contractId,
            'title': 'Hợp đồng đã thanh lý',
            'body': 'Chủ nhà đã xác nhận thanh lý hợp đồng thuê của bạn.',
            'is_read': false,
            'read_at': null,
            'created_at': now,
          });
        }
      }),
    );
    _checkSession(uid);
  }

  @override
  Future<OwnerContractDirectory> getDirectory() async {
    final uid = _uid();
    final inventory = await _rooms.getInventory();
    final pages = await Future.wait(
      inventory.rooms.map(
        (room) => _firestore
            .collection('Contracts')
            .where('room_id', isEqualTo: room.id)
            .get(_server),
      ),
    );
    _checkSession(uid);
    final contracts = await Future.wait(
      pages
          .expand((page) => page.docs)
          .map((doc) => _mapContract(doc, inventory, uid)),
    );
    _checkSession(uid);
    contracts.sort((a, b) => b.moveInDate.compareTo(a.moveInDate));
    return OwnerContractDirectory(
      contracts: contracts,
      properties: [
        for (final property in inventory.properties)
          (id: property.id, name: property.name),
      ],
    );
  }

  Future<OwnerContractDirectory> getManagerDirectory({
    required String ownerId,
    required RoomInventory inventory,
    required bool canReadTenantProfile,
  }) async {
    final actorUid = _uid();
    final pages = await Future.wait(
      inventory.properties.map((property) {
        if (property.ownerId != ownerId) {
          throw const FormatException(
            'Nhà trọ được phân công không thuộc Owner của hợp đồng.',
          );
        }
        return _firestore
            .collection('Contracts')
            .where('property_id', isEqualTo: property.id)
            .get(_server);
      }),
    );
    _checkSession(actorUid);
    final rooms = {for (final room in inventory.rooms) room.id: room};
    final contracts = <OwnerContract>[];
    for (var index = 0; index < pages.length; index++) {
      final property = inventory.properties[index];
      for (final document in pages[index].docs) {
        final data = document.data();
        if (data['archived'] == true) continue;
        final roomId = data['room_id'];
        if (data['owner_id'] != ownerId ||
            data['property_id'] != property.id ||
            roomId is! String ||
            rooms[roomId]?.propertyId != property.id) {
          throw const FormatException(
            'Hợp đồng nằm ngoài phạm vi nhà trọ được giao.',
          );
        }
        contracts.add(
          await _mapContract(
            document,
            inventory,
            ownerId,
            sessionUid: actorUid,
            readTenantProfile: canReadTenantProfile,
          ),
        );
      }
    }
    _checkSession(actorUid);
    contracts.sort((a, b) => b.moveInDate.compareTo(a.moveInDate));
    return OwnerContractDirectory(
      contracts: List.unmodifiable(contracts),
      properties: [
        for (final property in inventory.properties)
          (id: property.id, name: property.name),
      ],
    );
  }

  Future<OwnerContract?> getManagerContract({
    required String contractId,
    required String ownerId,
    required RoomInventory inventory,
    required bool canReadTenantProfile,
  }) async {
    if (contractId.isEmpty || contractId.contains('/')) {
      throw const FormatException('Mã hợp đồng không hợp lệ.');
    }
    final actorUid = _uid();
    final document = await _firestore
        .collection('Contracts')
        .doc(contractId)
        .get(_server);
    _checkSession(actorUid);
    final data = document.data();
    if (data == null || data['owner_id'] != ownerId) return null;
    final roomId = data['room_id'];
    final propertyId = data['property_id'];
    if (roomId is! String || propertyId is! String) return null;
    if (!inventory.rooms.any(
          (room) => room.id == roomId && room.propertyId == propertyId,
        ) ||
        !inventory.properties.any(
          (property) =>
              property.id == propertyId && property.ownerId == ownerId,
        )) {
      return null;
    }
    return _mapContract(
      document,
      inventory,
      ownerId,
      sessionUid: actorUid,
      readTenantProfile: canReadTenantProfile,
    );
  }

  @override
  Future<OwnerContract?> getContract(String contractId) async {
    if (contractId.isEmpty || contractId.contains('/')) {
      throw const FormatException('Mã hợp đồng không hợp lệ.');
    }
    final uid = _uid();
    final doc = await _firestore
        .collection('Contracts')
        .doc(contractId)
        .get(_server);
    _checkSession(uid);
    if (!doc.exists) return null;
    final inventory = await _rooms.getInventory();
    _checkSession(uid);
    return _mapContract(doc, inventory, uid);
  }

  Future<OwnerContract> _mapContract(
    DocumentSnapshot<Map<String, dynamic>> doc,
    RoomInventory inventory,
    String uid, {
    String? sessionUid,
    bool readTenantProfile = true,
  }) async {
    final data = doc.data();
    if (data == null ||
        data['room_id'] is! String ||
        data['tenant_id'] is! String ||
        data['contract_status'] is! String ||
        data['end_date'] is! Timestamp ||
        data['start_date'] is! Timestamp ||
        data['move_in_date'] is! Timestamp ||
        data['signed_at'] is! Timestamp ||
        data['created_at'] is! Timestamp ||
        data['monthly_rent'] is! int ||
        data['deposit_amount'] is! int ||
        (data['move_out_date'] != null &&
            data['move_out_date'] is! Timestamp) ||
        (data['note'] != null && data['note'] is! String)) {
      throw const FormatException('Dữ liệu hợp đồng không hợp lệ.');
    }
    final rooms = inventory.rooms.where((item) => item.id == data['room_id']);
    if (rooms.isEmpty) throw StateError('Không tìm thấy phòng của hợp đồng.');
    final room = rooms.first;
    final properties = inventory.properties.where(
      (item) => item.id == room.propertyId,
    );
    if (properties.isEmpty) {
      throw StateError('Không tìm thấy nhà trọ của hợp đồng.');
    }
    final property = properties.first;
    final tenantId = data['tenant_id'] as String;
    if (data['owner_id'] != uid ||
        (data['property_id'] != null && data['property_id'] != property.id) ||
        tenantId.isEmpty ||
        tenantId.contains('/')) {
      throw const FormatException('Liên kết hợp đồng không hợp lệ.');
    }
    final tenant = readTenantProfile
        ? await _firestore.collection('Tenants').doc(tenantId).get(_server)
        : null;
    _checkSession(sessionUid ?? uid);
    final tenantData = tenant?.data();
    final tenantName = tenantData?['full_name'];
    final tenantPhone = tenantData?['phone_number'];
    if (readTenantProfile &&
        (tenantData == null ||
            tenantData['owner_id'] != uid ||
            tenantData['tenant_id'] != tenantId ||
            tenantName is! String ||
            tenantName.trim().isEmpty ||
            tenantPhone is! String)) {
      throw const FormatException(
        'Hồ sơ người thuê của hợp đồng không hợp lệ.',
      );
    }
    final status = data['contract_status'];
    if (status != 'ACTIVE' && status != 'ENDED' && status != 'EXPIRED' && status != 'CANCELLED' && status != 'TERMINATED') {
      throw const FormatException('Trạng thái hợp đồng không hợp lệ.');
    }
    return OwnerContract(
      contractId: doc.id,
      contractEnded: status != 'ACTIVE',
      archived: data['archived'] == true,
      createdAt: (data['created_at'] as Timestamp).toDate(),
      createdByName: data['created_by'] == uid
          ? 'Chủ sở hữu'
          : (data['created_by'] is String ? 'Quản lý viên' : 'Chưa xác định'),
      depositAmount: data['deposit_amount'] as int,
      endDate: (data['end_date'] as Timestamp).toDate(),
      monthlyRent: data['monthly_rent'] as int,
      moveInDate: (data['move_in_date'] as Timestamp).toDate(),
      startDate: (data['start_date'] as Timestamp).toDate(),
      moveOutDate: (data['move_out_date'] as Timestamp?)?.toDate(),
      note: data['note'] as String?,
      terminationReason: data['termination_reason'] as String?,
      terminationNote: data['termination_note'] as String?,
      terminatedAt: (data['terminated_at'] as Timestamp?)?.toDate(),
      terminatedBy: data['terminated_by'] as String?,
      depositReceivedAmount:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['deposit_received_amount']
              as int?,
      depositDeductionAmount:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['deduction_amount']
              as int?,
      depositDeductionReason:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['deduction_reason']
              as String?,
      depositRefundAmount:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['refund_amount']
              as int?,
      depositRefundConfirmed:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['refund_confirmed']
              as bool? ??
          false,
      finalInvoiceDecision:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['final_invoice_decision']
              as String?,
      finalInvoiceId:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['final_invoice_id']
              as String?,
      settlementNote:
          (data['deposit_settlement']
                  as Map<String, dynamic>?)?['settlement_note']
              as String?,
      representativeTenantId:
          data['representative_tenant_id'] as String? ?? tenantId,
      tenantName: tenantName is String
          ? tenantName
          : (data['tenant_name'] as String? ?? 'Người thuê'),
      tenantPhone: tenantPhone is String ? tenantPhone : '',
      roomId: room.id,
      roomCode: room.code,
      propertyId: property.id,
      propertyName: property.name,
      address: property.address,
      photoAsset: room.photoAsset,
      signedAt: (data['signed_at'] as Timestamp).toDate(),
    );
  }
}
