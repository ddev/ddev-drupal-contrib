load helpers/bats-support/load.bash
load helpers/bats-assert/load.bash

setup_file() {
  if [ -n "$TEST_DRUPAL_CORE" ] && [ "$TEST_DRUPAL_CORE" != "default" ]; then
    skip "TEST_DRUPAL_CORE=$TEST_DRUPAL_CORE not handled by this test suite" >&2
  fi
  load '_common.bash'
  _common_setup
  ddev start
  _common_test_poser
  ddev drush -y site:install standard
}

teardown_file() {
  load '_common.bash'
  _common_teardown
}

teardown() {
  # Reset the config file between tests.
  rm -f .ddev/.env.ddev-drupal-contrib

  # Reset permissions hardening between tests.
  chmod +w web/sites/default
  chmod +w web/sites/default/*
}

@test "reset-test-env with no customizations" {
  # Setup: Get an old site identifier.
  OLD_CRON_KEY=$(ddev drush state:get 'system.cron_key')

  # SUT: Run reset-test-env; assert we exit successfully.
  run ddev reset-test-env

  # Assert: If we reinstalled Drupal, the site identifier should be different.
  NEW_CRON_KEY=$(ddev drush state:get 'system.cron_key')
  assert_not_equal $OLD_CRON_KEY $NEW_CRON_KEY

  # Assert: We default to the 'standard' install profile.
  INSTALL_PROFILE=$(ddev drush -y core:status --fields=install-profile --format=string)
  assert_equal $INSTALL_PROFILE 'standard'
}

@test "reset-test-env with install profile" {
  # Setup: Get an old install profile.
  INSTALL_PROFILE=$(ddev drush -y core:status --fields=install-profile --format=string)
  assert_equal $INSTALL_PROFILE 'standard'

  # Setup: Say we want a minimal install in the config file instead.
  echo "DDEV_DRUPAL_CONTRIB_RESET_PROFILE=minimal" > .ddev/.env.ddev-drupal-contrib

  # SUT: Run reset-test-env; assert we exit successfully.
  run ddev reset-test-env

  # Assert: The site should have been installed with the 'minimal' install profile.
  INSTALL_PROFILE=$(ddev drush -y core:status --fields=install-profile --format=string)
  assert_equal $INSTALL_PROFILE 'minimal'
}

@test "reset-test-env with modules" {
  # Setup: Ensure the 'language' module is disabled.
  # Note Drush doesn't seem to be able to show us the status of the
  # 'language_test' module, even when extension_discovery_scan_tests = TRUE.
  OLD_LANGUAGE_STATE=$(ddev drush -y pm:list --filter=language --format=string --fields=status)
  assert_equal $OLD_LANGUAGE_STATE 'Disabled'

  # Setup: Ensure the 'syslog' module is disabled.
  OLD_SYSLOG_STATE=$(ddev drush -y pm:list --filter=syslog --format=string --fields=status)
  assert_equal $OLD_SYSLOG_STATE 'Disabled'

  # Setup: Say we want the language, language_test, and syslog modules enabled
  # when we reset the test environment.
  echo "DDEV_DRUPAL_CONTRIB_RESET_EXTENSIONS=language,language_test,syslog" > .ddev/.env.ddev-drupal-contrib

  # SUT: Run reset-test-env; assert we exit successfully. Note that if setting
  # extension_discovery_scan_tests = TRUE regresses, then we should get an error
  # from Drush when trying to enable the 'language_test' module.
  run ddev reset-test-env

  # Assert: The 'language' module should now be enabled.
  # Note Drush doesn't seem to be able to show us the status of the
  # 'language_test' module, even when extension_discovery_scan_tests = TRUE.
  NEW_LANGUAGE_STATE=$(ddev drush -y pm:list --filter=language --format=string --fields=status)
  assert_equal $NEW_LANGUAGE_STATE 'Enabled'

  # Assert: The 'syslog' module should now be enabled.
  NEW_SYSLOG_STATE=$(ddev drush -y pm:list --filter=syslog --format=string --fields=status)
  assert_equal $NEW_SYSLOG_STATE 'Enabled'
}
