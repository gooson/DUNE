#!/bin/bash
# Shared xcodegen project regeneration logic.
# Sourced by build and test scripts — not executed directly.
#
# Required variables (set by caller):
#   PROJECT_SPEC  — path to project.yml
#   PROJECT_FILE  — path to .xcodeproj
#   REGENERATE    — 1 to regenerate, 0 to skip

ensure_tooling_path() {
    local candidates=(
        "/opt/homebrew/bin"
        "/usr/local/bin"
        "$HOME/.homebrew/bin"
    )

    for candidate in "${candidates[@]}"; do
        if [[ -d "$candidate" && ":$PATH:" != *":$candidate:"* ]]; then
            PATH="$candidate:$PATH"
        fi
    done
    export PATH
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
    exec "$ROOT_DIR/scripts/build-ios.sh" "$@"
fi

normalize_watch_xcscheme() {
    local scheme_file="$1"
    # Xcode selects the archive version from the features used by the scheme.
    # The current Watch schemes use the base format or reference test plans.
    perl -0pi -e '
        my $uses_test_plans = /<TestPlans>/;
        if ($uses_test_plans) {
            s{(<Scheme\b[^>]*?\bversion = ")1\.3(")}{${1}1.7$2};
        } elsif (!/<(?:PathRunnable|InstallAction|LocationScenarioReference|DeviceAppDataReference|ExecutionAction)\b/) {
            s{(<Scheme\b[^>]*?\bversion = ")1\.7(")}{${1}1.3$2};
        }
        s{(<BuildAction\b[^>]*>)}{
            my $tag = $1;
            $tag =~ s/\n[ \t]+runPostActionsOnFailure = "NO"//g;
            # Xcode 27.3 writes the default architecture policy explicitly.
            # Older generated schemes may omit it; keep explicit alternatives.
            if ($tag !~ /\bbuildArchitectures\s*=/) {
                $tag =~ s{(\n[ \t]+buildImplicitDependencies = "[^"]+")}{${1}\n      buildArchitectures = "Automatic"};
            }
            $tag;
        }ge;
        s{(<TestAction\b[^>]*>)}{
            my $tag = $1;
            $tag =~ s/\n[ \t]+onlyGenerateCoverageForSpecifiedTargets = "NO"//;
            $tag;
        }ge;
        if ($uses_test_plans) {
            s{(<TestableReference\b[^>]*?)\n[ \t]+parallelizable = "NO"([^>]*>)}{$1$2}g;
        } else {
            s{(<TestableReference\b[^>]*skipped = "NO")>}{$1\n            parallelizable = "NO">}g;
        }
        s{\n[ \t]+<CommandLineArguments>\s*</CommandLineArguments>}{}g;
    ' "$scheme_file"
}

# Preserve the established defaults for non-Watch schemes.
normalize_legacy_xcscheme_defaults() {
    local scheme_file="$1"

    sed -i '' 's/version = "1.3"/version = "1.7"/' "$scheme_file"
    if ! grep -q 'runPostActionsOnFailure' "$scheme_file"; then
        sed -i '' 's/buildImplicitDependencies = "YES">/buildImplicitDependencies = "YES"\
      runPostActionsOnFailure = "NO">/' "$scheme_file"
    fi
    if ! grep -q 'onlyGenerateCoverageForSpecifiedTargets' "$scheme_file"; then
        sed -i '' 's/shouldUseLaunchSchemeArgsEnv = "YES">/shouldUseLaunchSchemeArgsEnv = "YES"\
      onlyGenerateCoverageForSpecifiedTargets = "NO">/' "$scheme_file"
    fi
    if ! grep -q 'parallelizable' "$scheme_file"; then
        sed -i '' 's/skipped = "NO">/skipped = "NO"\
            parallelizable = "NO">/' "$scheme_file"
    fi
    if ! grep -q 'CommandLineArguments' "$scheme_file" && grep -q 'TestableReference' "$scheme_file"; then
        sed -i '' 's|      </Testables>|      </Testables>\
      <CommandLineArguments>\
      </CommandLineArguments>|' "$scheme_file"
    fi
}

# Normalize a single xcscheme file to match the tracked Xcode format.
normalize_xcscheme() {
    local scheme_file="$1"
    [ -f "$scheme_file" ] || return 0

    if perl -0ne 'exit !m{<BuildableProductRunnable\b[^>]*>\s*<BuildableReference\b[^>]*\bBuildableName = "DUNEWatch\.app"}' "$scheme_file"; then
        normalize_watch_xcscheme "$scheme_file"
    else
        normalize_legacy_xcscheme_defaults "$scheme_file"
    fi
    # Xcode omits the Watch app's display name in launch/profile runnable
    # references. Preserve names in build/test references and MacroExpansion.
    perl -0pi -e 's{(<BuildableProductRunnable\b[^>]*>)(.*?)(</BuildableProductRunnable>)}{
        my ($open, $body, $close) = ($1, $2, $3);
        if ($body =~ /BuildableName = "DUNEWatch\.app"/) {
            $body =~ s/^\h*BlueprintName = "DUNEWatch"\n//mg;
        }
        "$open$body$close"
    }sge' "$scheme_file"
    # Xcode rewrites the watch UI test scheme with MacroExpansion before TestPlans.
    if grep -q 'BuildableName = "DUNEWatch.app"' "$scheme_file" \
        && grep -q 'BuildableName = "DUNEWatchUITests.xctest"' "$scheme_file"; then
        perl -0pi -e 's{(<TestAction\b[^>]*>\s*)(<TestPlans>.*?</TestPlans>\s*)(<MacroExpansion>.*?</MacroExpansion>\s*)}{$1$3$2}sg' "$scheme_file"
        perl -0pi -e 's{<TestPlanReference\s+default = "YES"\s+reference = "([^"]+)">}{<TestPlanReference\n            reference = "$1"\n            default = "YES">}sg' "$scheme_file"
    fi
}

# Normalize all xcscheme files under a given .xcodeproj directory.
normalize_all_xcschemes() {
    local project_dir="$1"
    for scheme_file in "$project_dir"/xcshareddata/xcschemes/*.xcscheme; do
        normalize_xcscheme "$scheme_file"
    done
}

regen_project() {
    ensure_tooling_path

    if [[ "$REGENERATE" -eq 1 || ! -d "$PROJECT_FILE" ]]; then
        if ! command -v xcodegen >/dev/null 2>&1; then
            echo "error: xcodegen is required. Install with: brew install xcodegen"
            exit 1
        fi
        echo "Generating Xcode project from $PROJECT_SPEC..."
        xcodegen generate --spec "$PROJECT_SPEC" >/tmp/dune-xcodegen.log 2>&1

        # Post-process: xcodegen doesn't support Xcode 16.3 format (objectVersion 90)
        local pbxproj="$PROJECT_FILE/project.pbxproj"
        sed -i '' 's/objectVersion = 77;/objectVersion = 90;/' "$pbxproj"
        sed -i '' 's/compatibilityVersion = "Xcode 14.0";/compatibilityVersion = "Xcode 16.3";/' "$pbxproj"
        # XcodeGen 2.45 still assigns .icon the legacy wrapper type. Xcode must
        # compile Icon Composer documents with actool, rather than copy them.
        sed -i '' '/\.icon \*\/ = {isa = PBXFileReference;/s/lastKnownFileType = wrapper\.icon;/lastKnownFileType = folder.iconcomposer.icon;/' "$pbxproj"

        # Post-process xcschemes to match Xcode 26 format
        normalize_all_xcschemes "$PROJECT_FILE"
    fi
}
