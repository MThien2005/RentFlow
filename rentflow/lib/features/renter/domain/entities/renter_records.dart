enum RenterStatus { renting, expiring, left, archived, unknown }

enum RenterGender { male, female }

enum RenterContractState { active, ended }

enum RenterHistoryKind { contract, moveIn, payment, overdue, moveOut }

class RenterContract {
  const RenterContract({
    required this.id,
    required this.state,
    required this.signedAt,
    required this.startDate,
    required this.endDate,
    required this.monthlyRentVnd,
    required this.depositVnd,
  });

  final String id;
  final RenterContractState state;
  final DateTime signedAt;
  final DateTime startDate;
  final DateTime endDate;
  final int monthlyRentVnd;
  final int depositVnd;

  int get daysRemaining => endDate.difference(DateTime.now()).inDays;
}

class RenterInvoice {
  const RenterInvoice({
    required this.id,
    required this.billingPeriod,
    required this.amountVnd,
    required this.dueDate,
    required this.paid,
  });

  final String id;
  final String billingPeriod;
  final int amountVnd;
  final DateTime dueDate;
  final bool paid;
}

class RenterHistoryEntry {
  const RenterHistoryEntry({
    required this.date,
    required this.title,
    required this.kind,
    this.description,
    this.amountVnd,
  });

  final DateTime date;
  final String title;
  final String? description;
  final int? amountVnd;
  final RenterHistoryKind kind;
}

class RenterProfile {
  const RenterProfile({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.email,
    required this.birthDate,
    required this.gender,
    required this.nationalId,
    required this.hometown,
    required this.status,
    required this.roomId,
    required this.roomCode,
    required this.propertyId,
    required this.propertyName,
    required this.moveInDate,
    this.roomCodes = const [],
    this.propertyIds = const [],
    this.contract,
  });

  final String id;
  final String fullName;
  final String phone;
  final String email;
  final DateTime? birthDate;
  final RenterGender? gender;
  final String nationalId;
  final String hometown;
  final RenterStatus status;
  final String roomId;
  final String roomCode;
  final String propertyId;
  final String propertyName;
  final DateTime? moveInDate;
  final List<String> roomCodes;
  final List<String> propertyIds;
  final RenterContract? contract;

  String get roomLabel => roomCode.isEmpty || propertyName.isEmpty
      ? 'Chưa cập nhật'
      : '$roomCode · $propertyName';

  int? get age {
    final birthDate = this.birthDate;
    if (birthDate == null) return null;
    final now = DateTime.now();
    var years = now.year - birthDate.year;
    final hadBirthday =
        now.month > birthDate.month ||
        (now.month == birthDate.month && now.day >= birthDate.day);
    if (!hadBirthday) years--;
    return years;
  }
}

class RenterRoomOption {
  const RenterRoomOption({
    required this.roomId,
    required this.label,
    required this.rentVnd,
  });

  final String roomId;
  final String label;
  final int rentVnd;
}

class RenterDirectory {
  const RenterDirectory({
    required this.renters,
    required this.properties,
    required this.vacantRooms,
  });

  final List<RenterProfile> renters;
  final List<RenterPropertyOption> properties;
  final List<RenterRoomOption> vacantRooms;

  int countOf(RenterStatus status) =>
      renters.where((renter) => renter.status == status).length;
}

class RenterPropertyOption {
  const RenterPropertyOption({required this.id, required this.name});

  final String id;
  final String name;
}

class RenterDetail {
  const RenterDetail({
    required this.profile,
    required this.invoices,
    required this.history,
  });

  final RenterProfile profile;
  final List<RenterInvoice> invoices;
  final List<RenterHistoryEntry> history;

  int get paidTotalVnd => invoices
      .where((invoice) => invoice.paid)
      .fold(0, (sum, invoice) => sum + invoice.amountVnd);

  int get unpaidTotalVnd => invoices
      .where((invoice) => !invoice.paid)
      .fold(0, (sum, invoice) => sum + invoice.amountVnd);
}

class RenterDraft {
  const RenterDraft({
    required this.fullName,
    required this.phone,
    required this.email,
    required this.birthDate,
    required this.gender,
    required this.nationalId,
    required this.hometown,
    this.roomId,
    this.depositVnd = 0,
  });

  final String fullName;
  final String phone;
  final String email;
  final DateTime? birthDate;
  final RenterGender? gender;
  final String nationalId;
  final String hometown;
  final String? roomId;
  final int depositVnd;
}

class RenterException implements Exception {
  const RenterException(this.message);

  final String message;

  @override
  String toString() => message;
}
