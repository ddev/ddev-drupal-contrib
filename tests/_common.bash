#!/usr/bin/env bash

_common_setup() {
  bats_require_minimum_version 1.5.0
  export DIR="$( cd "$( dirname "$BATS_TEST_FILENAME" )" >/dev/null 2>&1 && pwd )/.."
  export PROJNAME=test-drupal-contrib
  export TESTDIR=~/tmp/${PROJNAME}
  mkdir -p $TESTDIR
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  export CI=true
  ddev delete -Oy ${PROJNAME} >/dev/null 2>&1 || true
  cp -R ${DIR}/tests/testdata/test_drupal_contrib/* ${TESTDIR}
  cd ${TESTDIR}
  # Drupal 12 requires a newer PHP version.
  local php_version=8.3
  if [ "$TEST_DRUPAL_CORE" = "12" ]; then
    php_version=8.5
  fi
  ddev config --project-name=${PROJNAME} --project-type=drupal --docroot=web --php-version=${php_version} --corepack-enable --web-environment-add=COMPOSER_NO_SECURITY_BLOCKING=1
  if [ -n "$TEST_DRUPAL_CORE" ] && [ "$TEST_DRUPAL_CORE" != "default" ]; then
    ddev dotenv set .ddev/.env.web --drupal-core "^${TEST_DRUPAL_CORE}"
  fi
  ddev add-on get ddev/ddev-selenium-standalone-chrome
  ddev add-on get ${DIR}
}

_common_teardown() {
  ddev delete -Oy ${PROJNAME} >/dev/null 2>&1
  [ "${TESTDIR}" != "" ] && rm -rf ${TESTDIR}
}

_common_test_poser() {
  ddev poser
  ddev mutagen sync
  ls -la web/core
  ls -la vendor/
  ls -la
}
