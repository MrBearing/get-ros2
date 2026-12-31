# Generated dispatcher: the feature layer calls only pkg_* and
# setup_repository, so the package manager is selected by detect_platform
# (PKG_MGR) rather than hard-coded. The arms come from the os_row table in
# config/platforms.yaml; each forwards to the <mgr>_* adapter under
# scripts/pkgmgr/<mgr>/.
#@pkg_dispatch@
#@pkg_repository_dispatch@
