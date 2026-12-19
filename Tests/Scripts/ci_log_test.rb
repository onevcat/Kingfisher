# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tempfile"

class CILogTest < Minitest::Test
  SCRIPT = File.expand_path("../../Scripts/ci-log.rb", __dir__)

  def replay(log, code: 0, env: {})
    Tempfile.create("summary") do |summary|
      settings = { "GITHUB_STEP_SUMMARY" => summary.path, "GITHUB_WORKSPACE" => "/project", "RUNNER_DEBUG" => nil }
      output, status = Open3.capture2e(
        settings.merge(env), RbConfig.ruby, SCRIPT, "Example",
        "/bin/bash", "-c", 'printf "%s" "$1" >&2; exit "$2"', "fixture", log, code.to_s
      )
      assert_equal code, status.exitstatus, output
      [output, summary.read]
    end
  end

  def test_retry_does_not_turn_a_successful_run_into_a_failure
    output, summary = replay(<<~LOG)
      note: 10 hits / 10 cacheable tasks (100%)
      Test Suite 'All tests' started at 2026-12-19 00:00:00.000.
      Test Case '-[ExampleTests.Cache testLoad]' started (Iteration 1 of 3).
      /project/Tests/Cache.swift:42: error: -[ExampleTests.Cache testLoad] : Expected an image
      Test Case '-[ExampleTests.Cache testLoad]' failed (3.000 seconds).
      Test Case '-[ExampleTests.Cache testLoad]' started (Iteration 2 of 3).
      Test Case '-[ExampleTests.Cache testLoad]' passed (0.005 seconds).
      Test Suite 'All tests' failed at 2026-12-19 00:00:03.005.
        Executed 3 tests, with 1 test skipped and 1 failure (0 unexpected) in 3.005 (3.006) seconds
      ** TEST SUCCEEDED **
    LOG
    assert_includes output, "::warning file=Tests/Cache.swift,line=42::Tests/Cache.swift:42"
    assert_includes summary, "warning  Tests/Cache.swift:42"
    refute_includes output, "::error"
    assert_includes summary, "PASS"
    assert_includes summary, "2 tests, 1 skipped, 1 retry"
    assert_includes summary, "10 hits / 10 cacheable tasks"
    assert_includes summary, "3.0s"
    assert_includes summary, "testLoad"
    refute_includes summary, "error  "
  end

  def test_failure_keeps_the_exit_status_and_source_location
    output, summary = replay("/project/Sources/Image.swift:7:9: error: Missing type\n", code: 65)
    assert_includes output, "::error file=Sources/Image.swift,line=7,col=9::Sources/Image.swift:7:9"
    assert_includes summary, "FAIL"
    assert_includes summary, "Missing type"
  end

  def test_missing_formatter_keeps_the_original_output
    output, summary = replay("Original build output\n", env: { "PATH" => "/usr/bin:/bin" })
    assert_includes output, "Original build output"
    assert_includes summary, "PASS"
  end

  def test_unknown_failure_keeps_context_after_a_successful_build
    output, summary = replay("** BUILD SUCCEEDED **\nNo privacy manifest was embedded\n", code: 1)
    assert_includes output, "No privacy manifest was embedded"
    assert_includes summary, "FAIL"
  end
end
