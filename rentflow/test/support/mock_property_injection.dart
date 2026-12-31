import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rentflow/features/contract/data/repositories/mock_owner_contract_repository.dart';
import 'package:rentflow/features/contract/domain/repositories/owner_contract_repository.dart';
import 'package:rentflow/features/property/data/repositories/mock_property_repository.dart';
import 'package:rentflow/features/property/domain/repositories/property_repository.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';
import 'package:rentflow/features/room/domain/repositories/room_repository.dart';

PropertyRepository mockPropertyRepository(BuildContext context) =>
    MockPropertyRepository(dataSource: context.read<MockRoomDataSource>());

RoomRepository mockRoomRepository(BuildContext context) =>
    context.read<RoomRepository>();

OwnerContractRepository mockContractRepository(BuildContext context) =>
    context.read<MockOwnerContractRepository>();
