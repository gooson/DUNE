#!/bin/bash
# Standard iOS build check for DUNE.
# - Regenerates project from xcodegen (unless --no-regen)
# - Builds generic iOS by default to avoid runtime-specific simulator failures
# - Prints concise failure summary

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"
source "$ROOT_DIR/scripts/lib/regen-project.sh"
source "$ROOT_DIR/scripts/lib/xcodebuild-resources.sh"
configure_xcodebuild_resources build

PROJECT_SPEC="DUNE/project.yml"
PROJECT_FILE="DUNE/DUNE.xcodeproj"
SCHEME="DUNE"
DESTINATION="${DAILVE_IOS_DESTINATION:-generic/platform=iOS}"
DERIVED_DATA_DIR="${DAILVE_BUILD_DERIVED_DATA_DIR:-.deriveddata/build-ios}"
LOG_DIR=".xcodebuild"
LOG_FILE="$LOG_DIR/ios-build.log"
REGENERATE=1
ARCHIVE_PATH=""
ALLOW_PROVISIONING_UPDATES=0
XCODEBUILD_SETTINGS=(
    CODE_SIGNING_ALLOWED=NO
    CODE_SIGNING_REQUIRED=NO
)

if [[ "${DAILVE_FAST_LOCAL_BUILD:-0}" == "1" ]]; then
    XCODEBUILD_SETTINGS+=(
        ONLY_ACTIVE_ARCH=YES
        COMPILER_INDEX_STORE_ENABLE=NO
    )
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-regen)
            REGENERATE=0
            shift
            ;;
        --log-file)
            if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
                echo "--log-file requires a path" >&2
                exit 2
            fi
            LOG_FILE="$2"
            shift 2
            ;;
        --allow-provisioning-updates)
            ALLOW_PROVISIONING_UPDATES=1
            shift
            ;;
        --archive-path)
            if [[ $# -lt 2 || -z "$2" || "$2" == -* ]]; then
                echo "--archive-path requires a new .xcarchive path" >&2
                exit 2
            fi
            ARCHIVE_PATH="$2"
            shift 2
            ;;
        *)
            echo "Unknown option: $1"
            echo "Usage: $0 [--no-regen] [--log-file <path>] [--archive-path <path>] [--allow-provisioning-updates]"
            exit 2
            ;;
    esac
done

if [[ -n "$ARCHIVE_PATH" && ( "$ARCHIVE_PATH" != *.xcarchive || -e "$ARCHIVE_PATH" || -L "$ARCHIVE_PATH" ) ]]; then
    echo "Choose a new path ending in .xcarchive: $ARCHIVE_PATH" >&2
    exit 2
fi

if [[ "$ALLOW_PROVISIONING_UPDATES" -eq 1 && -z "$ARCHIVE_PATH" ]]; then
    echo "--allow-provisioning-updates requires --archive-path" >&2
    exit 2
fi

mkdir -p "$LOG_DIR" "$(dirname "$LOG_FILE")" "$DERIVED_DATA_DIR"
regen_project

echo "Checking string catalog format and manual extraction state..."
swift scripts/format-xcstrings.swift --check --check-manual

if [[ -n "$ARCHIVE_PATH" ]]; then
    echo "Creating Release archive for '$SCHEME'..."
    ACTION_LABEL="Archive"
    XCODEBUILD_ACTION=(-configuration Release -archivePath "$ARCHIVE_PATH" archive)
else
    echo "Building scheme '$SCHEME' for destination '$DESTINATION'..."
    ACTION_LABEL="Build"
    XCODEBUILD_ACTION=("${XCODEBUILD_SETTINGS[@]}" build)
fi

build_cmd=(
    xcodebuild
    -project "$PROJECT_FILE"
    -scheme "$SCHEME"
    -destination "$DESTINATION"
    -derivedDataPath "$DERIVED_DATA_DIR"
    ${XCODEBUILD_RESOURCE_ARGS[@]+"${XCODEBUILD_RESOURCE_ARGS[@]}"}
)
if [[ "$ALLOW_PROVISIONING_UPDATES" -eq 1 ]]; then
    build_cmd+=(-allowProvisioningUpdates)
fi
build_cmd+=("${XCODEBUILD_ACTION[@]}")

if "${build_cmd[@]}" >"$LOG_FILE" 2>&1; then
    echo "$ACTION_LABEL succeeded."
    grep -a -n -E "(BUILD|ARCHIVE) SUCCEEDED" "$LOG_FILE" | tail -n 20 || true
else
    BUILD_EXIT=$?
    echo ""
    echo "$ACTION_LABEL failed. Summary:"
    grep -a -n -E "(BUILD|ARCHIVE) FAILED|error:" "$LOG_FILE" | tail -n 120 || true
    echo ""
    echo "Full log: $LOG_FILE"
    exit "$BUILD_EXIT"
fi

# Xcode may discover missing Swift or Info.plist keys while building.
# Preserve that evidence and fail validation until the entries are reviewed.
if ! swift scripts/format-xcstrings.swift --check --check-manual; then
    echo "String catalogs changed during the build. Register new keys as manual, review translations, format, and rebuild."
    exit 1
fi
