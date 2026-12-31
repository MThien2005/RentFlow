import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/renter_records.dart';
import '../../domain/usecases/get_renter_directory.dart';

sealed class RenterListState {
  const RenterListState();
}

final class RenterListLoading extends RenterListState {
  const RenterListLoading();
}

final class RenterListFailure extends RenterListState {
  const RenterListFailure(this.message);

  final String message;
}

final class RenterListLoaded extends RenterListState {
  const RenterListLoaded({
    required this.directory,
    this.query = '',
    this.status,
    this.propertyId,
  });

  final RenterDirectory directory;
  final String query;
  final RenterStatus? status;
  final String? propertyId;

  List<RenterProfile> get scoped => directory.renters
      .where(
        (renter) =>
            propertyId == null ||
            renter.propertyId == propertyId ||
            renter.propertyIds.contains(propertyId),
      )
      .toList();

  int countOf(RenterStatus? filter) => filter == null
      ? scoped.length
      : scoped.where((renter) => renter.status == filter).length;

  List<RenterProfile> get visible {
    final text = query.trim().toLowerCase();
    final digits = text.replaceAll(RegExp(r'\D'), '');
    return scoped.where((renter) {
      final phone = renter.phone.replaceAll(RegExp(r'\D'), '');
      final roomCodes = renter.roomCodes.isEmpty
          ? [renter.roomCode]
          : renter.roomCodes;
      final matchesText =
          text.isEmpty ||
          renter.fullName.toLowerCase().contains(text) ||
          (digits.isNotEmpty && phone.contains(digits)) ||
          roomCodes.any((roomCode) => roomCode.toLowerCase().contains(text));
      return matchesText && (status == null || renter.status == status);
    }).toList();
  }

  RenterListLoaded copyWith({
    RenterDirectory? directory,
    String? query,
    RenterStatus? status,
    bool clearStatus = false,
    String? propertyId,
    bool clearProperty = false,
  }) => RenterListLoaded(
    directory: directory ?? this.directory,
    query: query ?? this.query,
    status: clearStatus ? null : status ?? this.status,
    propertyId: clearProperty ? null : propertyId ?? this.propertyId,
  );
}

class RenterListCubit extends Cubit<RenterListState> {
  RenterListCubit(this._getDirectory) : super(const RenterListLoading());

  final GetRenterDirectory _getDirectory;

  Future<void> load() async {
    final RenterDirectory directory;
    try {
      directory = await _getDirectory();
    } catch (error) {
      if (!isClosed) {
        emit(RenterListFailure('Không thể tải danh sách người thuê: $error'));
      }
      return;
    }

    if (isClosed) return;
    final current = state;
    emit(
      current is RenterListLoaded
          ? current.copyWith(directory: directory)
          : RenterListLoaded(directory: directory),
    );
  }

  void search(String value) {
    final current = state;
    if (current is RenterListLoaded) emit(current.copyWith(query: value));
  }

  void filterByStatus(RenterStatus? status) {
    final current = state;
    if (current is RenterListLoaded) {
      emit(
        status == null
            ? current.copyWith(clearStatus: true)
            : current.copyWith(status: status),
      );
    }
  }

  void filterByProperty(String? propertyId) {
    final current = state;
    if (current is RenterListLoaded) {
      emit(
        propertyId == null
            ? current.copyWith(clearProperty: true)
            : current.copyWith(propertyId: propertyId),
      );
    }
  }
}
