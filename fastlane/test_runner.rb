# frozen_string_literal: true

require "open3"
require_relative "simulator_destination"

# Shared by Fastlane and the standalone CI command.
module TestRunner
  module_function

  # Replaces a simulator destination with an available device. See `SimulatorDestination` for why and how.
  def resolve_destination(destination)
    return destination unless destination.to_s.include?(" Simulator")

    output, status = Open3.capture2("xcrun", "simctl", "list", "devices", "available", "--json")
    raise "Cannot list available simulators" unless status.success?

    devices = JSON.parse(output).fetch("devices")
    resolution = SimulatorDestination.resolve(destination, devices)
    return destination if resolution.nil?

    description = "#{resolution.device_name} (#{resolution.os}), #{resolution.destination}"
    if resolution.exact
      puts("Destination '#{destination}' resolved to #{description}.")
    else
      warn("Destination '#{destination}' is not available. Using #{description} instead.")
    end
    resolution.destination
  end

  # A local Fastlane run keeps the simulator booted for the next invocation. On a fresh CI runner,
  # let xcodebuild handle the first boot to avoid starting a new build process during simulator startup.
  def run(destination, derived_data, keep_booted: false)
    destination = resolve_destination(destination)
    udid = destination[/(?:^|,)id=([^,]+)/, 1] if destination.include?(" Simulator")
    return yield destination unless udid

    system("xcrun", "simctl", "bootstatus", udid, "-b", exception: true) if keep_booted
    started_at = Time.now - 1
    begin
      with_suspended_runner_watchdog(udid) { yield destination }
    rescue StandardError
      raise unless test_runner_failed_to_start?(derived_data, started_at)

      warn "The test runner did not start. Rebooting the simulator and trying once more."
      system("xcrun", "simctl", "shutdown", udid)
      system("xcrun", "simctl", "bootstatus", udid, "-b", exception: true)
      with_suspended_runner_watchdog(udid) { yield destination }
    end
  end

  # Runs the block while watching for a test runner left suspended on the simulator. `xcodebuild` launches `xctest`
  # suspended and expects DTServiceHub to resume it. When that hand-off fails ("failed to bless service hub"), the
  # runner stays stopped until the run fails with "The test runner hung before establishing connection". A runner
  # that has been stopped for longer than `grace` seconds is resumed with SIGCONT, which lets the tests run.
  def with_suspended_runner_watchdog(udid, grace: 60, interval: 5)
    watchdog = Thread.new do
      stopped_since = {}
      loop do
        sleep interval
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        pids = suspended_runner_pids(udid)
        stopped_since.select! { |pid, _| pids.include?(pid) }
        pids.each do |pid|
          stopped_since[pid] ||= now
          next if now - stopped_since[pid] < grace

          warn("Test runner #{pid} stayed suspended for #{grace}s. Resuming it with SIGCONT.")
          Process.kill("CONT", pid) rescue nil
          stopped_since.delete(pid)
        end
      end
    end

    begin
      yield
    ensure
      watchdog.kill.join
    end
  end

  # Process IDs of stopped `xctest` processes started by the `launchd_sim` of the simulator with `udid`.
  def suspended_runner_pids(udid)
    processes = `ps -axo pid=,ppid=,stat=,command=`.lines.map do |line|
      pid, ppid, stat, command = line.strip.split(/\s+/, 4)
      { pid: pid.to_i, ppid: ppid.to_i, stat: stat.to_s, command: command.to_s }
    end
    launchd_pids = processes
      .select { |p| p[:command].start_with?("launchd_sim ") && p[:command].include?(udid) }
      .map { |p| p[:pid] }
    processes
      .select { |p| launchd_pids.include?(p[:ppid]) && p[:stat].start_with?("T") }
      .select { |p| File.basename(p[:command].split(" ").first.to_s) == "xctest" }
      .map { |p| p[:pid] }
  end

  # Read the result bundle because Fastlane does not always capture the launch error on stderr.
  def test_runner_failed_to_start?(derived_data_path, started_at)
    results = Dir.glob(File.join(derived_data_path, "Logs", "Test", "*.xcresult"))
      .select { |path| File.mtime(path) >= started_at }
    results.any? do |path|
      output, status = Open3.capture2("xcrun", "xcresulttool", "get", "test-results", "summary", "--path", path)
      next false unless status.success?

      summary = JSON.parse(output)
      next false if summary["passedTests"].to_i > 0

      (summary["testFailures"] || []).any? do |failure|
        failure["failureText"].to_s.include?("The test runner hung before establishing connection")
      end
    rescue JSON::ParserError
      false
    end
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  derived_data = ENV.fetch("DERIVED_DATA_PATH", "build/DerivedData")
  TestRunner.run(ENV.fetch("DESTINATION"), derived_data) do |destination|
    # Keep XCTest failures in the log. CI does not upload the simulator sysdiagnose or the index.
    system(
      "xcodebuild", "-project", "Kingfisher.xcodeproj", "-scheme", "Kingfisher",
      "-derivedDataPath", derived_data, "-destination", destination,
      "-retry-tests-on-failure", "-test-iterations", "3", "-collect-test-diagnostics", "never",
      "COMPILER_INDEX_STORE_ENABLE=NO", "COMPILATION_CACHE_ENABLE_CACHING=YES", "test",
      exception: true
    )
  end
end
