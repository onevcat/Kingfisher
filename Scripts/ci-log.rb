#!/usr/bin/env ruby
# frozen_string_literal: true

require "open3"

# Run one build or test command. Keep progress visible while Xcode starts the simulator.
label = ARGV.shift
abort "Usage: ci-log.rb LABEL COMMAND [ARGS...]" if ARGV.empty?
$stdout.sync = true
puts "Starting #{label}"

started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
log = String.new
retries = []
slow = {}
cache = nil

status = Open3.popen2e({ "NSUnbufferedIO" => "YES" }, *ARGV) do |input, output, process|
  input.close
  output.each_line do |line|
    line = line.scrub
    log << line
    case line
    when /\ADestination '.*' resolved to (.+), platform=/
      puts "Simulator  #{$1}"
    when /\A(Destination '|Test runner .* stayed suspended|The test runner did not start)/
      puts line
    when /\AVerified Kingfisher privacy manifest:/
      puts "Verified Kingfisher privacy manifest"
    when /\Anote: (\d+ hits \/ \d+ cacheable tasks .*)/
      cache = Regexp.last_match(1)
      puts "Compilation cache: #{cache}"
    when /\ATouch .*\.xctest \(in target/
      puts "Test bundle built. Waiting for the test runner."
    when /\ATest Suite '(?:All|Selected) tests' started/
      puts "Running XCTest"
    when /\ATest Case '(.+)' started \(Iteration (\d+) of (\d+)\)/
      next if $2 == "1"
      retries << "Retry  #{$1} (attempt #{$2} of #{$3})"
      puts retries.last
    when /\ATest Case '(.+)' (?:passed|failed) \(([\d.]+) seconds\)/
      seconds = $2.to_f
      slow[$1] = [seconds, slow[$1].to_f].max if seconds >= 2
    end
  end
  process.value
end

elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

# Both hosted images include xcbeautify. Keep all source locations but omit duplicate architecture diagnostics.
debug = ENV["RUNNER_DEBUG"] == "1"
annotations = []
begin
  formatted, result = Open3.capture2("xcbeautify", "--quiet", "--renderer", "github-actions", stdin_data: log)
  raise "xcbeautify exited with #{result}" unless result.success?
  formatted.lines.grep(/\A::(?:warning|error)\b/).uniq.each do |line|
    header, _, message = line.chomp.delete_prefix("::").partition("::")
    header = header.sub("file=#{ENV.fetch('GITHUB_WORKSPACE', Dir.pwd)}/", "file=")
    # A failed attempt can produce an error even if the test passes on retry.
    header = header.sub(/\Aerror/, "warning") if status.success?
    # GitHub strips the annotation header from downloaded logs, including the source location.
    location = header.match(/file=(.+?),line=(\d+)(?:,col=(\d+))?/)
    message = "#{location.captures.compact.join(':')}  #{message.lstrip}" if location
    annotations << "#{header.split.first}  #{message}"
    puts "::#{header}::#{message}"
  end
rescue SystemCallError, RuntimeError => error
  warn "Cannot format diagnostics (#{error}). Showing the original output."
  debug = true
end

if !status.success? || debug
  puts "::group::#{label} #{debug ? 'full output' : 'last 40 lines'}"
  puts debug ? log : log.lines.last(40).map { |line| line[0, 500] }
  puts "::endgroup::"
end

summary = ["#{status.success? ? 'PASS' : 'FAIL'}  #{label}  #{elapsed.round(1)}s"]
# XCTest counts each attempt. Only use the final suite totals, never a partial count after a crash.
totals = log[/^Test Suite '(?:All|Selected) tests' (?:passed|failed).*\n\s*(Executed .*)/, 1]
if totals && totals =~ /Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?.* in [\d.]+ \(([\d.]+)\) seconds/
  count = $1.to_i - retries.size
  summary << "#{count} #{count == 1 ? 'test' : 'tests'}, #{$2.to_i} skipped, " \
             "#{retries.size} #{retries.size == 1 ? 'retry' : 'retries'} (#{$3}s)"
end
slow.max_by(5) { |_, duration| duration }.each do |name, duration|
  summary << "Slow test  #{duration}s  #{name}"
end
puts summary
if ENV["GITHUB_STEP_SUMMARY"]
  File.open(ENV["GITHUB_STEP_SUMMARY"], "a") do |file|
    summary.concat(retries)
    summary << "Compilation cache: #{cache}" if cache
    summary.concat(annotations.first(5))
    summary.each { |line| file.puts "    #{line}" }
    file.puts
  end
end

exit(status.exitstatus || 128 + status.termsig)
