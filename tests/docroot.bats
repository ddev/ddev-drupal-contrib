load helpers/bats-support/load.bash
load helpers/bats-assert/load.bash

# Docroots other than the default "web", see https://github.com/ddev/ddev-drupal-contrib/issues/188

setup_file() {
  if [ -n "$TEST_DRUPAL_CORE" ] && [ "$TEST_DRUPAL_CORE" != "default" ]; then
    skip "TEST_DRUPAL_CORE=$TEST_DRUPAL_CORE not handled by this test suite" >&2
  fi
  load '_common.bash'
  _common_setup
  # The fixture's composer.json hardcodes "web", so let expand-composer-json generate one.
  rm -f composer.json
  ddev config --docroot=docroot
  ddev start
  ddev poser
  ddev mutagen sync
}

teardown_file() {
  load '_common.bash'
  _common_teardown
}

@test "ddev symlink-project with a custom docroot" {
  export MODULE_DIR=docroot/modules/custom/${PROJNAME//-/_}
  rm -f .gitignore
  ddev mutagen sync
  run -0 ddev symlink-project
  ddev mutagen sync
  # The symlinks point to container paths, so check them inside the container.
  run -0 ddev exec test -e "$MODULE_DIR/test_drupal_contrib.info.yml"
  run ! ddev exec "test -e $MODULE_DIR/docroot || test -L $MODULE_DIR/docroot"
  run -0 grep -Fx "/docroot/" .gitignore
  run -0 grep -Fx "/vendor/" .gitignore

  run ddev phpstan --no-progress
  refute_output --partial "Too many levels of symbolic links"
  assert_output --partial "Using configuration file"
  assert_success
}

@test "ddev symlink-project with a nested docroot and a trailing slash" {
  export MODULE_DIR=foo/web/modules/custom/${PROJNAME//-/_}
  # Drupal stays in the previous docroot, which the autoloader refers to.
  mkdir -p foo/web
  ddev config --docroot=foo/web/
  ddev restart
  rm -f .gitignore
  ddev mutagen sync
  run -0 ddev symlink-project
  ddev mutagen sync
  run -0 ddev exec test -e "$MODULE_DIR/test_drupal_contrib.info.yml"
  run ! ddev exec "test -e $MODULE_DIR/foo || test -L $MODULE_DIR/foo"
  run -0 grep -Fx "/foo/web/" .gitignore
  # Walk the module directory, following symlinks, to detect a loop.
  run -0 ddev exec find -L "$MODULE_DIR" -name test_drupal_contrib.info.yml
  refute_output --partial "loop"
}
