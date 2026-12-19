<!-- Generated: 2025-06-15 12:00:00 UTC -->

# Kingfisher Build System Documentation

## Overview

Kingfisher uses Swift Package Manager for distribution and Fastlane for test, build and release automation. CocoaPods is no longer supported: 8.16.0 is the last version on CocoaPods.

### Primary Build Tools

- **Swift Package Manager** (`Package.swift`) - Modern dependency management and building
- **Fastlane** (`fastlane/Fastfile`) - Automated testing, building, and release workflows
- **GitHub Actions** (`.github/workflows/`) - Continuous integration and testing

### Key Configuration Files

```
.
├── Package.swift                    # Swift Package Manager configuration
├── Gemfile                         # Ruby dependencies for Fastlane
├── fastlane/
│   ├── Fastfile                    # Fastlane automation workflows
│   ├── test_runner.rb              # Simulator startup and test execution
│   └── actions/                    # Custom Fastlane actions
└── .github/workflows/
    ├── build.yaml                  # CI build workflow
    └── test.yaml                   # CI test workflow
```

## Build Workflows

### Building with Swift Package Manager

```bash
# Build for default platform
swift build

# Build with specific Swift version
swift build -Xswiftc -swift-version -Xswiftc 5

# Build for release
swift build -c release

# Build and run tests
swift test

# Generate Xcode project (if needed)
swift package generate-xcodeproj
```

### Building with Fastlane

First, install dependencies:
```bash
# Install Ruby dependencies
bundle install
```

Common build commands:
```bash
# Run all platform tests (iOS, macOS, tvOS, watchOS)
bundle exec fastlane tests

# Build for CI with specific destination
DESTINATION="platform=iOS Simulator,name=iPhone 15,OS=17.5" bundle exec fastlane build_ci

# Test for CI with specific destination  
DESTINATION="platform=macOS" bundle exec fastlane test_ci

# Build specific platform
bundle exec fastlane build destination:"platform=iOS Simulator,name=iPhone 15"

# Lint the Swift package
bundle exec fastlane lint
```

### Release Process

The release workflow automates versioning, tagging, and distribution:

```bash
# Full release (tests, lint, version bump, GitHub release)
bundle exec fastlane release version:X.X.X

# Skip tests during release
bundle exec fastlane release version:X.X.X skip_tests:true

# Create XCFramework for distribution
bundle exec fastlane xcframework version:X.X.X
```

Release steps performed:
1. Ensures clean git state and correct branch
2. Runs all tests (unless skipped)
3. Lints the Swift package
4. Updates version in all configuration files
5. Extracts and updates changelog
6. Creates signed git tag
7. Builds XCFramework for all platforms
8. Creates GitHub release with assets

## Platform-specific Setup

### Toolchain

Xcode 26.0+ and the Swift 6.2+ compiler are required. The package and Xcode
project use Swift 5 language mode by default. Compiler versions and language
modes are separate settings; `SWIFT_VERSION` selects the language mode.

### Supported Platforms

From `Package.swift`:
- **iOS**: 15.0+
- **macOS**: 12.0+
- **tvOS**: 15.0+
- **watchOS**: 9.0+
- **visionOS**: 1.0+

### CI Test Matrix

Both pull requests and pushes to `master` run the full [test suite](../.github/workflows/test.yaml) on macOS, iOS, and tvOS. Xcode 26.6 uses the preinstalled iOS and tvOS 26.5 runtimes. Xcode 27.3 uses the preinstalled 27.2 runtimes to avoid a runtime download on each job.

| [Framework builds](../.github/workflows/build.yaml) | Pull request | Push to `master` |
| --- | --- | --- |
| macOS, iOS, tvOS, watchOS | Xcode 26.0.1 and 27.0 | Xcode 26.0.1, 26.5, 27.0, and 27.1 |
| watchOS only | Xcode 26.6 and 27.3 | Xcode 26.6 and 27.3 |

Each compatibility job builds two SDKs on one runner. Building the target directly also works when the matching simulator runtime is missing. Both events include a SwiftPM build and a privacy manifest check in a consumer app. In total, pull requests run 13 jobs and pushes to `master` run 17.

The [Xcode setup action](../.github/actions/setup-xcode/action.yml) selects the toolchain for the job. It caches only `CompilationCache.noindex` for that Xcode version and target. Xcode checks the compiler inputs on each build. A cache hit in Actions means the archive was restored. Check the compilation cache line in the job summary for the number of tasks Xcode reused.

To measure a cold build, use a new `DERIVED_DATA_PATH`. To simulate a hosted cache hit, keep only its `CompilationCache.noindex` directory and use the same path on the next run. A normal local rerun can also reuse the build products.

### Reading CI logs

[ci-log.rb](../Scripts/ci-log.rb) prints progress and adds a summary to each job. It lists retries and up to five tests that took at least two seconds. The runner's preinstalled `xcbeautify` reports source locations in GitHub annotations. A test that passes on retry produces a warning. The original command sets the exit status.

On failure, expand the last 40 lines in the job log for context. To see the full output, rerun the job with debug logging enabled. Local Fastlane and Xcode commands keep their usual output.

### Platform Build Commands

```bash
# macOS
bundle exec fastlane test destination:"platform=macOS"

# iOS Simulator
bundle exec fastlane test destination:"platform=iOS Simulator,name=iPhone 15,OS=17.5"

# tvOS Simulator  
bundle exec fastlane test destination:"platform=tvOS Simulator,name=Apple TV,OS=17.5"

# watchOS Simulator (build only, no test)
bundle exec fastlane build destination:"platform=watchOS Simulator,name=Apple Watch Series 9 (41mm),OS=10.5"
```

## Reference

### Build Targets

From `Package.swift`:
- **Library**: `Kingfisher` (single library product)
- **Target**: `Kingfisher` (sources in `Sources/` directory)

### Fastlane Lanes

Available lanes in `fastlane/Fastfile`:

| Lane | Description | Parameters |
|------|-------------|------------|
| `tests` | Run tests on all platforms | None |
| `test` | Run tests on specific platform | `destination` |
| `build` | Build for specific platform | `destination` |
| `test_ci` | Run Fastlane tests with an environment destination (build watchOS) | Uses `ENV["DESTINATION"]` |
| `build_ci` | Run a Fastlane build with an environment destination | Uses `ENV["DESTINATION"]` |
| `lint` | Lint the Swift package | None |
| `release` | Full release workflow | `version`, `skip_tests` (optional) |
| `xcframework` | Build XCFramework | `version`, `swift_version`, `xcode_version` |

### Environment Variables

| Variable | Description | Used By |
|----------|-------------|---------|
| `DESTINATION` | Build/test destination | CI workflows |
| `XCODE_VERSION` | Xcode version to use | CI workflows, Fastlane |
| `GITHUB_TOKEN` | GitHub API token | Release workflow |

### Custom Fastlane Actions

Located in `fastlane/actions/`:
- `extract_current_change_log.rb` - Extract changelog for version
- `git_commit_all.rb` - Commit all changes
- `sync_build_number_to_git.rb` - Sync build number with git
- `update_change_log.rb` - Update changelog file

### Troubleshooting

#### Common Issues

1. **Bundle install fails**
   ```bash
   # Update bundler
   gem install bundler
   
   # Install with specific bundler version
   bundle _2.x.x_ install
   ```

2. **Xcode version mismatch**
   ```bash
   # Set Xcode version explicitly
   XCODE_VERSION=26.0 bundle exec fastlane build destination:"platform=macOS"
   
   # Or use xcode-select
   sudo xcode-select -s /Applications/Xcode.app
   ```

3. **Simulator not found**
   ```bash
   # List available simulators
   xcrun simctl list devices
   
   # Update destination string accordingly
   ```

4. **Swift version issues**
   ```bash
   # Use Swift 6 language mode
   bundle exec fastlane build xcargs:"SWIFT_VERSION=6.0"
   ```

### Build Settings

Key build settings used:
- `BUILD_LIBRARY_FOR_DISTRIBUTION`: YES (for XCFramework)
- `SKIP_INSTALL`: NO (for archiving)
- `SWIFT_VERSION`: 5.0 (default, can be overridden)

### Distribution Artifacts

Release builds generate:
- `Kingfisher-{version}.xcframework.zip` - All platforms XCFramework
- `Kingfisher-iOS-{version}.xcframework.zip` - iOS-only XCFramework

Both are code-signed with Apple Distribution certificate and uploaded to GitHub releases.
