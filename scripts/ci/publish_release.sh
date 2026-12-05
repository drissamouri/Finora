#!/usr/bin/env bash
set -euo pipefail

mapfile -t manifests < <(git diff --name-only --diff-filter=A HEAD^ HEAD -- 'releases/v*.json')
[[ ${#manifests[@]} == 1 ]]
manifest=${manifests[0]}
tag=$(basename "$manifest" .json)
version=${tag#v}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
source=$(jq -er '.source' "$manifest")
[[ "$source" =~ ^[a-f0-9]{40}$ ]]
[[ $(gh api "repos/$GH_REPO/contents/pubspec.yaml?ref=$source" --jq .content | base64 -d | sed -nE 's/^version: ([0-9.]+)\+[0-9]+$/\1/p') == "$version" ]]

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/assets"

build_artifact() {
  local workflow=$1 run_id=$2 job=$3 artifact=$4 destination=$5
  [[ "$run_id" =~ ^[0-9]+$ ]]
  gh api "repos/$GH_REPO/actions/runs/$run_id" | jq -e \
    --arg source "$source" --arg workflow ".github/workflows/$workflow" \
    '.head_sha == $source and .path == $workflow and .event == "push" and .head_branch == "main"'
  gh api "repos/$GH_REPO/actions/runs/$run_id/jobs?filter=all&per_page=100" | jq -e \
    --arg job "$job" '.jobs | any(.name == $job and .conclusion == "success")'
  gh run download "$run_id" --name "$artifact" --dir "$destination"
}

build_artifact release.yml "$(jq -er .windowsRun "$manifest")" 'Windows installer' \
  "Finora-Windows-$version" "$work/windows"
build_artifact android-packaging.yml "$(jq -er .androidRun "$manifest")" \
  'Prepare the Android APK for offline signing' "Finora-Android-Build-Input-$version" "$work/android"
build_artifact linux-apple.yml "$(jq -er .desktopRun "$manifest")" \
  'Linux x64 bundle' 'Finora-Linux-x64' "$work/linux"
build_artifact linux-apple.yml "$(jq -er .desktopRun "$manifest")" \
  'macOS application' 'Finora-macOS' "$work/macos"

cp "$work/windows/Finora-Setup.exe" "$work/assets/"
cp "$work/linux/Finora-Linux-x64.tar.gz" "$work/assets/"
cp "$work/macos/Finora-macOS.zip" "$work/assets/"

# This delta contains only differences between the two APKs. Signing is done locally.
patch_path="$PWD/releases/$tag-android.patch"
(
  cd "$work/android"
  mv Finora-unsigned.apk Finora.apk
  git apply --check "$patch_path"
  git apply "$patch_path"
  java -jar apksigner.jar verify --verbose --print-certs Finora.apk | tee verification.txt
  grep -Fx 'Signer #1 certificate SHA-256 digest: 475a9be594a4fd3bc0ed1b00ce8f1fe2adfaff14579740e4782c760163d92a63' verification.txt
)
cp "$work/android/Finora.apk" "$work/assets/"

assets=(Finora-Setup.exe Finora.apk Finora-Linux-x64.tar.gz Finora-macOS.zip)
for asset in "${assets[@]}"; do
  hash=$(jq -er --arg file "$asset" '.sha256[$file]' "$manifest")
  [[ "$hash" =~ ^[a-f0-9]{64}$ ]]
  (cd "$work/assets" && printf '%s  %s\n' "$hash" "$asset" | sha256sum --check)
done
(cd "$work/assets" && sha256sum "${assets[@]}") > "$work/assets/SHA256SUMS.txt"

notes=$(awk -v heading="## $version" '$0 == heading { active = 1; next } /^## / && active { exit } active' CHANGELOG.md)
[[ -n "$notes" ]]
printf '%s\n' "$notes" > "$work/notes.md"
cat >> "$work/notes.md" <<'EOF'

### Install

- **Windows x64.** Run `Finora-Setup.exe`.
- **Android 7 or later.** Open `Finora.apk`. Install over your existing Finora app to keep your local data.
- **Linux x64.** Extract `Finora-Linux-x64.tar.gz` and run `./finora`. GTK 3, libsecret, and a desktop keyring are required.
- **macOS.** Extract `Finora-macOS.zip` and move `Finora.app` to Applications. This build is ad-hoc signed. macOS Gatekeeper may require approval before opening.
EOF

if release=$(gh release view "$tag" --json isDraft,targetCommitish,title 2>/dev/null); then
  jq -e --arg source "$source" --arg title "Finora $version" \
    '.isDraft and .targetCommitish == $source and .title == $title' <<< "$release"
else
  if gh api --silent "repos/$GH_REPO/git/ref/tags/$tag" 2>/dev/null; then
    echo "A tag with this version already exists."
    exit 1
  fi
  gh release create "$tag" --draft --target "$source" \
    --title "Finora $version" --notes-file "$work/notes.md"
fi
gh release upload "$tag" --clobber "$work/assets/"*
gh release edit "$tag" --draft=false
