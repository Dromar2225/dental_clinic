enum WorkspaceBackTarget { moreMenu, dashboard, confirmExit }

WorkspaceBackTarget workspaceBackTarget({
  required int section,
  required int moreView,
}) {
  if (section == 5 && moreView != 0) return WorkspaceBackTarget.moreMenu;
  if (section != 0) return WorkspaceBackTarget.dashboard;
  return WorkspaceBackTarget.confirmExit;
}
