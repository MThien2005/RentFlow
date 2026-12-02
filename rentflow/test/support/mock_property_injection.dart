import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rentflow/features/property/data/repositories/mock_property_repository.dart';
import 'package:rentflow/features/property/domain/repositories/property_repository.dart';
import 'package:rentflow/features/room/data/datasources/mock_room_data_source.dart';

PropertyRepository mockPropertyRepository(BuildContext context) =>
    MockPropertyRepository(dataSource: context.read<MockRoomDataSource>());
