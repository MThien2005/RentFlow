import 'package:flutter/material.dart';

import '../../../room/presentation/widgets/room_ui.dart';
import '../../domain/entities/owner_contract.dart';

String ownerContractStateLabel(OwnerContractState state) => switch (state) {
  OwnerContractState.active => 'Đang hiệu lực',
  OwnerContractState.expiring => 'Sắp hết hạn',
  OwnerContractState.expired => 'Đã hết hạn',
};

Color ownerContractStateColor(RoomPalette palette, OwnerContractState state) =>
    switch (state) {
      OwnerContractState.active => palette.green,
      OwnerContractState.expiring => palette.amber,
      OwnerContractState.expired => palette.red,
    };

String ownerContractTerm(OwnerContract contract) =>
    '${formatDate(contract.moveInDate)} - ${formatDate(contract.endDate)}';
