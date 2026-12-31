load helpers/bats-support/load.bash
load helpers/bats-assert/load.bash

setup_file() {
  if [ -n "$TEST_DRUPAL_CORE" ] && [ "$TEST_DRUPAL_CORE" != "10" ] && [ "$TEST_DRUPAL_CORE" != "11" ] && [ "$TEST_DRUPAL_CORE" != "12" ]; then
    skip "TEST_DRUPAL_CORE=$TEST_DRUPAL_CORE not handled by this test suite" >&2
  fi
  load '_common.bash'
  _common_setup
  if [ "$TEST_DRUPAL_CORE" = "10" ]; then
    # Test D10 with older PHP version and corepack-disabled
    ddev config --php-version=8.2 --corepack-enable=false
  fi
  ddev start
}

teardown_file() {
  load '_common.bash'
  _common_teardown
}

@test "ddev poser with composer.json" {
  load '_common.bash'
  _common_test_poser
}

@test "ddev symlink-project" {
  ddev symlink-project
  ddev mutagen sync
  ls -la web/modules/custom/test_drupal_contrib/test_drupal_contrib.info.yml
}

@test "ddev symlink-project creates gitignore only when missing" {
  rm -f .gitignore
  ddev mutagen sync
  run -0 ddev symlink-project
  ddev mutagen sync
  run -0 grep -Fx "/vendor/" .gitignore
  run -0 grep -Fx "/web/" .gitignore
  run -0 grep -Fx "/recipes/" .gitignore

  echo "/custom/" > .gitignore
  ddev mutagen sync
  run -0 ddev symlink-project
  ddev mutagen sync
  run -0 cat .gitignore
  assert_output "/custom/"
}

@test "php tools availability" {
  ddev phpcs --version
  ddev phpstan --version
  ddev phpunit --version
}

@test "ddev phpcs and phpcbf scan only the given paths" {
  mkdir phpcs_test
  printf '<?php\n$one=1;\n' > phpcs_test/one.php
  printf '<?php\n$two=2;\n' > phpcs_test/two.php
  ddev symlink-project
  ddev mutagen sync

  run ddev phpcs
  assert_output --partial "/one.php"
  assert_output --partial "/two.php"

  run ddev phpcs -n
  assert_output --partial "/one.php"
  assert_output --partial "/two.php"

  run ddev phpcs -n phpcs_test/one.php
  assert_output --partial "/one.php"
  refute_output --partial "/two.php"

  run ddev phpcbf phpcs_test/one.php
  ddev mutagen sync
  run -0 grep -F '$one = 1;' phpcs_test/one.php
  run -0 grep -F '$two=2;' phpcs_test/two.php

  rm -r phpcs_test web/modules/custom/test_drupal_contrib/phpcs_test
  ddev mutagen sync
}

@test "phpstan removes the files it generates" {
  rm -f phpstan.neon phpstan-baseline.neon
  ddev mutagen sync
  run ddev phpstan --no-progress
  assert_output --partial "Using configuration file"
  ddev mutagen sync
  for dir in . web/modules/custom/test_drupal_contrib; do
    for file in phpstan.neon phpstan-baseline.neon; do
      run ! ddev exec "test -e $dir/$file || test -L $dir/$file"
    done
  done

  # A generated baseline is kept, and the exit code of PHPStan is preserved.
  printf '<?php\nphpstan_test_undefined();\n' > phpstan_test.php
  ddev symlink-project
  ddev mutagen sync
  run ! ddev phpstan --no-progress
  assert_output --partial "phpstan_test_undefined"
  run -0 ddev phpstan --no-progress --generate-baseline
  run ! ddev exec test -e phpstan.neon
  run -0 ddev exec grep phpstan_test_undefined phpstan-baseline.neon
  run -0 ddev phpstan --no-progress
  run -0 ddev exec test -s phpstan-baseline.neon

  ddev exec rm phpstan_test.php phpstan-baseline.neon web/modules/custom/test_drupal_contrib/phpstan_test.php web/modules/custom/test_drupal_contrib/phpstan-baseline.neon
  ddev mutagen sync
}

@test "phpstan uses the project root configuration" {
  # Existing files must survive the run.
  printf 'parameters:\n  level: 0\n' > phpstan.neon
  touch phpstan-baseline.neon
  ddev mutagen sync
  # Simulate the broken relative link created by earlier versions.
  ddev exec ln -sfn web/phpstan.neon web/modules/custom/test_drupal_contrib/phpstan.neon
  run ddev phpstan --no-progress
  assert_output --partial "Using configuration file"
  run -0 ddev exec readlink web/modules/custom/test_drupal_contrib/phpstan.neon
  assert_output "/var/www/html/phpstan.neon"
  run -0 ddev exec readlink web/modules/custom/test_drupal_contrib/phpstan-baseline.neon
  assert_output "/var/www/html/phpstan-baseline.neon"
}

@test "ddev phpunit runs a test path given after an option once" {
  run -0 ddev phpunit -c web/core/phpunit.xml.dist tests/src
  assert_output --partial "OK (1 test, 1 assertion)"
}

@test "ddev phpunit does not take an option value for a test path" {
  mkdir phpunit_include
  ddev mutagen sync
  run -0 ddev phpunit -c web/core/phpunit.xml.dist --include-path phpunit_include
  assert_output --partial "OK (1 test, 1 assertion)"
  rm -r phpunit_include
  ddev mutagen sync
}

@test "drupal core version" {
  run -0 ddev exec 'drush st --fields=drupal-version --format=string | cut -d. -f1'
  # Default core version is ^11.
  assert_output "${TEST_DRUPAL_CORE:-11}"
}

@test "ddev stylelint is available" {
  ddev exec "cd web/core && yarn install"
  ddev exec touch web/core/.env
  ddev mutagen sync
  ddev stylelint --version
}

@test "ddev eslint links .prettierignore on the first run and preserves an existing file" {
  local ignore=web/modules/custom/test_drupal_contrib/.prettierignore
  printf 'dependencies: {  }\n' > eslint_test.yml
  ddev mutagen sync
  ddev symlink-project
  ddev mutagen sync

  # Lint the fixture first because --version also creates .prettierignore.
  run -0 ddev eslint
  run -0 ddev exec readlink "$ignore"
  assert_output "/var/www/html/.prettierignore"

  # Verify that ESLint still reports duplicate YAML keys.
  printf 'name: One\nname: Two\n' > eslint_test.yml
  ddev mutagen sync
  run ! ddev eslint
  assert_output --partial "eslint_test.yml"

  ddev exec "rm $ignore && echo 'eslint_test.yml' > $ignore"
  ddev eslint --version
  run -0 ddev exec cat "$ignore"
  assert_output "eslint_test.yml"

  ddev exec rm "$ignore" eslint_test.yml web/modules/custom/test_drupal_contrib/eslint_test.yml
  ddev mutagen sync
}

@test "ddev eslint lints files in symlinked directories" {
  mkdir js
  printf 'debugger;\n' > js/eslint_test.js
  ddev mutagen sync
  ddev symlink-project
  ddev mutagen sync

  run ! ddev eslint
  assert_output --partial "js/eslint_test.js"

  rm -r js web/modules/custom/test_drupal_contrib/js
  ddev mutagen sync
}
