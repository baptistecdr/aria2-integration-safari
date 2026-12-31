#!/usr/bin/env bash
# Sends the AppStore folder to App Store Connect, with asc (https://github.com/rorkai/App-Store-Connect-CLI).
# Each step is done for iOS and macOS, which are two versions on the App Store.
#   preview x.y.z   shows what would change, and changes nothing
#   prepare x.y.z   creates the versions with their build, texts, screenshots and review notes. Doesn't submit them.
#   submit x.y.z    sends the prepared versions to App Review
set -euo pipefail

cd "$(dirname "$0")/.."

export ASC_APP_ID=6476014369
export ASC_TELEMETRY_DISABLED=1

action="${1:-}"
version="${2:-}"
if [[ ! "$action" =~ ^(preview|prepare|submit)$ || ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Usage: $0 preview|prepare|submit x.y.z" >&2
  exit 1
fi

# asc then refuses anything but reading, whatever the commands below ask for
if [[ "$action" == "preview" ]]; then
  export ASC_READ_ONLY=1
fi

platforms=(IOS MAC_OS)
locales=(en-US fr-FR)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

step() { printf '\n== %s\n' "$1"; }

# Folder of the screenshots : type of device on the App Store
screenshots_of() {
  case "$1" in
    IOS) echo "iphone:IPHONE_61 iphone-duo:IPHONE_DUO ipad:IPAD_PRO_3GEN_129" ;;
    MAC_OS) echo "mac:DESKTOP" ;;
  esac
}

review_notes_of() {
  case "$1" in
    IOS) echo "AppStore/en-US/text/review-notes-ios.txt" ;;
    MAC_OS) echo "AppStore/en-US/text/review-notes-macos.txt" ;;
  esac
}

# $1: the platform
read_versions() {
  mkdir -p "$work/$1"
  asc versions list --platform "$1" --paginate --output json > "$work/$1/versions.json"
}

# Prints the id and the state of a version, or nothing if it doesn't exist. $1: the platform, $2: the version
find_version() {
  jq -r --arg version "$2" \
    '.data[] | select(.attributes.versionString == $version) | "\(.id) \(.attributes.appVersionState)"' \
    "$work/$1/versions.json"
}

# Prints the id and the number of the version on the App Store. $1: the platform
find_live() {
  jq -r '[.data[] | select(.attributes.appVersionState == "READY_FOR_DISTRIBUTION")][0]
    | select(. != null) | "\(.id) \(.attributes.versionString)"' "$work/$1/versions.json"
}

is_editable() {
  case "$1" in
    PREPARE_FOR_SUBMISSION | DEVELOPER_REJECTED | REJECTED | METADATA_REJECTED | INVALID_BINARY) return 0 ;;
    *) return 1 ;;
  esac
}

# Keeps in "todo" the platforms where the version can still be changed. One may be live or in review while
# the other was rejected, or wasn't sent because of an error: only that one is left to do.
keep_editable() {
  local platform id state
  todo=()
  for platform in "${platforms[@]}"; do
    read -r id state <<< "$(find_version "$platform" "$version")" || true
    if [[ -z "$id" && "$action" == "submit" ]]; then
      echo "Version $version doesn't exist for $platform: prepare it first." >&2
      exit 1
    elif [[ -z "$id" ]] || is_editable "$state"; then
      todo+=("$platform")
    else
      echo "::warning::$platform is left as is: version $version is $state."
    fi
  done
  if [[ ${#todo[@]} -eq 0 ]]; then
    echo "Version $version can't be changed on any platform." >&2
    exit 1
  fi
}

# The files asc reads, made from the .txt files. $1: the platform, $2: the version they are for
write_metadata() {
  local locale text dir="$work/$1/metadata"
  mkdir -p "$dir/app-info" "$dir/version/$2"
  for locale in "${locales[@]}"; do
    text="AppStore/$locale/text"
    jq -n --rawfile name "$text/name.txt" --rawfile privacyPolicyUrl "$text/privacy-url.txt" \
      '$ARGS.named | map_values(sub("\\s+$"; ""))' > "$dir/app-info/$locale.json"
    jq -n --rawfile description "$text/description.txt" --rawfile keywords "$text/keywords.txt" \
      --rawfile promotionalText "$text/promotional-text.txt" --rawfile whatsNew "$text/whats-new.txt" \
      --rawfile supportUrl "$text/support-url.txt" --rawfile marketingUrl "$text/marketing-url.txt" \
      '$ARGS.named | map_values(sub("\\s+$"; ""))' > "$dir/version/$2/$locale.json"
  done
  # The contact details aren't here: App Store Connect copies them from the previous version
  jq -n --rawfile notes "$(review_notes_of "$1")" \
    '$ARGS.named | map_values(sub("\\s+$"; ""))' > "$work/$1/review.json"
}

# A version keeps the What's New of the previous one until AppStore/ is updated. $1: the platform
check_whats_new() {
  local live_id live_version locale
  read -r live_id live_version <<< "$(find_live "$1")" || true
  if [[ -z "$live_id" || "$live_version" == "$version" ]]; then
    return
  fi
  asc localizations list --version "$live_id" --output json > "$work/$1/live.json"
  for locale in "${locales[@]}"; do
    if jq -e --arg locale "$locale" --rawfile new "AppStore/$locale/text/whats-new.txt" \
      'def trim_end: (. // "") | sub("\\s+$"; "");
        any(.data[].attributes; .locale == $locale and (.whatsNew | trim_end) == ($new | trim_end))' "$work/$1/live.json" > /dev/null; then
      echo "::warning::What's New in $locale is still the one of $live_version, on the App Store for $1."
    fi
  done
}

# $1: the platform, $2: the version, then the options for asc
send_screenshots() {
  local platform="$1" target="$2" locale item
  shift 2
  for locale in "${locales[@]}"; do
    for item in $(screenshots_of "$platform"); do
      # One line for each folder: how many are already there, then each one sent or deleted
      asc screenshots upload --version "$target" --platform "$platform" --locale "$locale" \
        --path "AppStore/$locale/${item%%:*}" --device-type "${item##*:}" --replace "$@" --output json |
        jq -r --arg folder "$locale, ${item%%:*}" '
          [.localizations[].results[]]
          | "\($folder): \(map(select(.skipped)) | length) unchanged"
            + (map(select(.skipped | not) | ", \(.fileName) \(.state)") | add // "")'
    done
  done
}

preview() {
  local platform id state target
  for platform in "${platforms[@]}"; do
    step "$platform"
    target="$version"
    read -r id state <<< "$(find_version "$platform" "$version")" || true
    if [[ -z "$id" ]]; then
      # Compared with the version on the App Store, as a new one starts from its content
      read -r id target <<< "$(find_live "$platform")" || true
      if [[ -z "$id" ]]; then
        echo "There is no version on the App Store to compare with." >&2
        exit 1
      fi
      echo "Version $version doesn't exist yet: it would be created. Below, the differences with $target."
    else
      echo "Version $version exists: $state."
    fi

    step "$platform: build"
    asc builds list --version "$version" --platform "$platform" --processing-state all --output table

    write_metadata "$platform" "$target"
    step "$platform: texts"
    asc metadata validate --dir "$work/$platform/metadata" --output table
    asc metadata push --version "$target" --platform "$platform" --dir "$work/$platform/metadata" --dry-run --output table
    check_whats_new "$platform"
    step "$platform: screenshots"
    send_screenshots "$platform" "$target" --dry-run
    step "$platform: review notes"
    asc review details plan --version-id "$id" --file "$work/$platform/review.json" --output table
  done
}

prepare() {
  local platform id state build
  keep_editable
  for platform in "${todo[@]}"; do
    write_metadata "$platform" "$version"
    asc metadata validate --dir "$work/$platform/metadata" --output table
    check_whats_new "$platform"
  done

  # Nothing is created until all the builds are there
  for platform in "${todo[@]}"; do
    step "$platform: waiting for the build of Xcode Cloud and Apple"
    asc builds wait --latest --version "$version" --platform "$platform" --timeout 60m --fail-on-invalid \
      --output json > "$work/$platform/build.json"
    build=$(jq -r '.buildId // empty' "$work/$platform/build.json")
    if [[ -z "$build" ]]; then
      echo "The $platform build of $version wasn't found." >&2
      exit 1
    fi
  done

  for platform in "${todo[@]}"; do
    step "$platform: version"
    build=$(jq -r '.buildId' "$work/$platform/build.json")
    asc versions create --version "$version" --platform "$platform" --build-id "$build" --release-type AFTER_APPROVAL \
      --copyright "$(date +%Y) Baptiste C." --if-exists update --output table
    read_versions "$platform"
    read -r id state <<< "$(find_version "$platform" "$version")"

    step "$platform: texts"
    asc metadata push --version "$version" --platform "$platform" --dir "$work/$platform/metadata" --output table
    step "$platform: screenshots"
    send_screenshots "$platform" "$version" --confirm
    step "$platform: review notes"
    asc review details set --version-id "$id" --file "$work/$platform/review.json" --output table
  done

  for platform in "${todo[@]}"; do
    step "$platform: is anything missing?"
    asc validate --version "$version" --platform "$platform" --output table
  done
  printf '\nVersion %s is ready. Try its TestFlight builds, then submit it.\n' "$version"
}

submit() {
  local platform id state build
  keep_editable
  # Nothing is submitted until all the platforms are ready
  for platform in "${todo[@]}"; do
    read -r id state <<< "$(find_version "$platform" "$version")"
    # The build chosen by prepare, even if there is a newer one: it is the one that was tried
    build=$(asc versions view --version-id "$id" --include-build --output json | jq -r '.data.relationships.build.data.id // empty')
    if [[ -z "$build" ]]; then
      echo "Version $version has no $platform build: prepare it first." >&2
      exit 1
    fi
    echo "$build" > "$work/$platform/build"
    step "$platform: is anything missing?"
    asc validate --version "$version" --platform "$platform" --output table
  done

  for platform in "${todo[@]}"; do
    step "$platform: submission"
    read -r id state <<< "$(find_version "$platform" "$version")"
    asc review submit --version-id "$id" --build-id "$(cat "$work/$platform/build")" --platform "$platform" \
      --confirm --output table
  done
}

for platform in "${platforms[@]}"; do
  read_versions "$platform"
done
"$action"
