import 'package:flutter_test/flutter_test.dart';
import '../lib/widgets/manager_navigation.dart';

void main() {
  test('shared navigation contains each destination and keeps primary tools first', () {
    expect(managerNavigationOrder, hasLength(ManagerDestination.values.length));
    expect(managerNavigationOrder.toSet(), ManagerDestination.values.toSet());
    expect(managerNavigationOrder.first, ManagerDestination.dashboard);
    expect(managerNavigationOrder[1], ManagerDestination.trips);
    expect(managerNavigationOrder[2], ManagerDestination.departureManagement);
  });
}
