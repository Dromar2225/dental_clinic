import 'package:flutter_test/flutter_test.dart';
import 'package:dental_clinic/features/home/workspace_navigation.dart';

void main() {
  test('back returns from a more subpage to its menu', () {
    expect(
      workspaceBackTarget(section: 5, moreView: 9),
      WorkspaceBackTarget.moreMenu,
    );
  });
  test('back from a workspace section returns to the dashboard', () {
    for (final section in [1, 2, 3, 4, 5]) {
      expect(
        workspaceBackTarget(section: section, moreView: 0),
        WorkspaceBackTarget.dashboard,
      );
    }
  });
  test('dashboard requires explicit exit confirmation', () {
    expect(
      workspaceBackTarget(section: 0, moreView: 0),
      WorkspaceBackTarget.confirmExit,
    );
  });
}
