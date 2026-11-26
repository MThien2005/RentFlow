import '../../../room/domain/entities/room_records.dart';
import '../../domain/entities/renter_records.dart';
import '../models/renter_extra_model.dart';

/// Mock-only extras and former tenants layered over [MockRoomDataSource].
class MockRenterDataSource {
  MockRenterDataSource() {
    final now = DateTime.now();
    _formerTenants.addAll(const [
      TenantRecord(
        id: 'tenant-left-a102',
        fullName: 'Đỗ Đức Anh',
        phone: '0912 480 215',
        roomId: 'room-a102',
      ),
      TenantRecord(
        id: 'tenant-left-b103',
        fullName: 'Lương Hoàng Nam',
        phone: '0903 771 346',
        roomId: 'room-b103',
      ),
    ]);
    for (final tenant in _formerTenants) {
      final code = tenant.roomId.replaceFirst('room-', '').toUpperCase();
      final contractId = 'HD-$code-000';
      _formerContracts.add(
        ContractRecord(
          id: contractId,
          roomId: tenant.roomId,
          tenantId: tenant.id,
          startDate: now.subtract(const Duration(days: 420)),
          endDate: now.subtract(const Duration(days: 45)),
          depositVnd: 5000000,
        ),
      );
      for (var month = 0; month < 2; month++) {
        final due = now.subtract(Duration(days: 75 + month * 30));
        _formerInvoices.add(
          InvoiceRecord(
            id: 'INV-$code-${due.month.toString().padLeft(2, '0')}',
            roomId: tenant.roomId,
            contractId: contractId,
            amountVnd: 2750000,
            billingPeriod:
                '${due.month.toString().padLeft(2, '0')}/${due.year}',
            dueDate: due,
            status: InvoiceStatus.paid,
          ),
        );
      }
    }
  }

  static const _femaleGivenNames = {
    'Châu',
    'Hà',
    'Lan',
    'Nga',
    'Vy',
    'Mai',
    'Linh',
    'Trân',
  };

  static const _hometowns = [
    'Nghệ An',
    'Thanh Hóa',
    'Hà Tĩnh',
    'Quảng Ngãi',
    'Nam Định',
    'Thái Bình',
    'Bình Định',
    'Đồng Tháp',
  ];

  final List<TenantRecord> _formerTenants = [];
  final List<ContractRecord> _formerContracts = [];
  final List<InvoiceRecord> _formerInvoices = [];
  final Map<String, RenterExtraModel> _extras = {};

  List<TenantRecord> get formerTenants => List.unmodifiable(_formerTenants);
  List<ContractRecord> get formerContracts =>
      List.unmodifiable(_formerContracts);
  List<InvoiceRecord> get formerInvoices => List.unmodifiable(_formerInvoices);

  bool isFormer(String tenantId) =>
      _formerTenants.any((tenant) => tenant.id == tenantId);

  RenterExtraModel extraFor(TenantRecord tenant) =>
      _extras[tenant.id] ?? _derive(tenant);

  void saveExtra(String tenantId, RenterExtraModel extra) =>
      _extras[tenantId] = extra;

  RenterExtraModel _derive(TenantRecord tenant) {
    final seed = tenant.id.codeUnits.fold<int>(0, (sum, unit) => sum + unit);
    final parts = tenant.fullName.split(' ');
    final female =
        parts.contains('Thị') || _femaleGivenNames.contains(parts.last);
    return RenterExtraModel(
      email: '${_slug(tenant.fullName)}@gmail.com',
      birthDate: DateTime(1994 + seed % 11, 1 + seed % 12, 1 + seed % 27),
      gender: female ? RenterGender.female : RenterGender.male,
      nationalId:
          '${(79 + seed % 16).toString().padLeft(3, '0')}'
          '${(200000000 + seed * 7919 % 800000000).toString().padLeft(9, '0')}',
      hometown: _hometowns[seed % _hometowns.length],
    );
  }

  static String _slug(String value) {
    const from =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
    const to =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    final buffer = StringBuffer();
    for (final rune in value.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      final index = from.indexOf(char);
      if (index >= 0) {
        buffer.write(to[index]);
      } else if (RegExp(r'[a-z0-9]').hasMatch(char)) {
        buffer.write(char);
      }
    }
    return buffer.toString();
  }
}
