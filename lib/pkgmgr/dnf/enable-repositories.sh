# RHEL 8/9/10 need EPEL for dependencies and CodeReady Builder (CRB, named
# PowerTools on 8) for development libraries. Both are documented prerequisites.
enable_rhel_repositories() {
    dnf_install 'Install prerequisite packages' dnf-plugins-core
    run_root 'Enable the EPEL repository' dnf -y install \
        "https://dl.fedoraproject.org/pub/epel/epel-release-latest-${RHEL_MAJOR}.noarch.rpm"
    run_root 'Enable the CodeReady Builder repository' env FORCE_DNF=1 crb enable
}

