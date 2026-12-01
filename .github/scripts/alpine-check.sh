#!/bin/sh
# Run the repository suites inside the Alpine Linux container image.
#
# The Alpine base image ships busybox ash only, so this entry point installs bash
# and shellcheck with apk and then hands the suite over to bash. The workspace is
# mounted read-only, matching every other target OS workflow.
set -eu

apk add --no-cache --quiet bash shellcheck expect jq curl ca-certificates \
    diffutils findutils grep gawk tar gzip coreutils shadow util-linux sudo python3 py3-pip time

if [ "${INSTALLER_SOURCE:-repository}" = published ]; then
    bash tests/fetch-installer.sh /tmp/setup-source-under-test.sh setup-source.sh
else
    cp setup-source.sh /tmp/setup-source-under-test.sh
fi

shellcheck --shell=sh install.sh
shellcheck --shell=sh /tmp/setup-source-under-test.sh
shellcheck --shell=sh setup-source.sh
shellcheck --shell=sh build.sh
shellcheck --shell=bash tests/*.sh .github/scripts/*.sh

sh build.sh --check
bash tests/build-scripts.sh
bash tests/release-deploy.sh
bash tests/release-assets.sh
bash tests/verify-download.sh
bash tests/parallelism.sh
bash tests/source-build-driver.sh
bash tests/cache-keys.sh
bash tests/source-setup.sh
bash tests/environment.sh
bash tests/regression.sh
# tests/errors.sh and tests/run.sh exercise install.sh against the host OS,
# which Alpine Linux rejects before any package-manager step.
bash tests/fetch.sh setup-source.sh setup-source.sh

cp /tmp/setup-source-under-test.sh /artifacts/setup-source.sh
