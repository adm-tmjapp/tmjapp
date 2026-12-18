import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/features/destination_search/domain/entities/route_location.dart';
import 'package:tmjapp/features/home/domain/entities/home_location.dart';
import 'package:tmjapp/features/home/presentation/widgets/home_ride_continuation_card.dart';
import 'package:tmjapp/features/ride_request/data/datasources/ride_confirmation_draft_local_datasource.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_request_args.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const draft = RideRequestArgs(
    userId: 'user-1',
    origin: RouteLocation(
      title: 'Rua de Origem, 10',
      subtitle: 'Recife - PE',
      latitude: -8.01,
      longitude: -34.90,
    ),
    destination: RouteLocation(
      title: 'Rua de Destino, 20',
      subtitle: 'Recife - PE',
      latitude: -8.02,
      longitude: -34.91,
    ),
    routePoints: [
      HomeLocation(latitude: -8.01, longitude: -34.90),
      HomeLocation(latitude: -8.02, longitude: -34.91),
    ],
    friendSelection: 'test-ticket',
    friendDriverName: 'Carlos Amigo',
  );

  test('persists and restores a confirmation draft', () async {
    final dataSource = RideConfirmationDraftLocalDataSource();

    await dataSource.save(draft);
    final restored = await dataSource.load();

    expect(restored?.userId, draft.userId);
    expect(restored?.origin.title, draft.origin.title);
    expect(restored?.destination.title, draft.destination.title);
    expect(restored?.routePoints, hasLength(2));
    expect(restored?.isFriendRide, isTrue);
    expect(restored?.friendSelection, isNull);
    expect(restored?.friendDriverName, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ride_request.confirmation_draft'),
        isNot(contains('test-ticket')));

    await dataSource.clear();
    expect(await dataSource.load(), isNull);
  });

  test('scrubs a legacy friend phone and preserves the route for a new lookup',
      () async {
    const key = 'ride_request.confirmation_draft';
    SharedPreferences.setMockInitialValues({
      key: jsonEncode({
        'userId': draft.userId,
        'origin': draft.origin.toJson(),
        'destination': draft.destination.toJson(),
        'friendDriverId': 'legacy-driver',
        'friendDriverName': 'Legacy person',
        'friendDriverPhone': '81900000000',
      }),
    });
    final restored = await RideConfirmationDraftLocalDataSource().load();
    expect(restored?.isFriendRide, true);
    expect(restored?.friendSelection, isNull);
    expect(restored?.origin.title, draft.origin.title);
    expect(restored?.destination.title, draft.destination.title);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(key), isNot(contains('81900000000')));
    expect(prefs.getString(key), isNot(contains('Legacy person')));
  });

  testWidgets('shows the confirmation continuation card on Dashboard',
      (tester) async {
    var didTap = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeRideContinuationCard(
            draft: draft,
            onTap: () => didTap = true,
          ),
        ),
      ),
    );

    expect(find.text('Continue de onde parou'), findsOneWidget);
    expect(find.text(draft.destination.title), findsOneWidget);
    expect(find.text('CONTINUAR CORRIDA'), findsOneWidget);

    await tester.tap(find.text('CONTINUAR CORRIDA'));
    expect(didTap, isTrue);
  });
}
