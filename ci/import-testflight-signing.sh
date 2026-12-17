#!/bin/bash
# Install the signing identity and profiles on the disposable macOS runner.
set -euo pipefail
umask 077

: "${IOS_DISTRIBUTION_PRIVATE_KEY:?Missing distribution signing key}"
: "${IOS_DISTRIBUTION_CERTIFICATE:?Missing Apple Distribution certificate (base64 DER)}"
: "${IOS_APP_PROFILE:?Missing App Store Connect profile for Sprite Island (base64)}"
: "${IOS_WIDGET_PROFILE:?Missing App Store Connect profile for IslandWidget (base64)}"

work="$(mktemp -d "$RUNNER_TEMP/signing.XXXXXX")"
trap 'rm -rf "$work"' EXIT
printf '%s\n' "$IOS_DISTRIBUTION_PRIVATE_KEY" > "$work/key.pem"
printf '%s' "$IOS_DISTRIBUTION_CERTIFICATE" | base64 -D > "$work/cert.der"
unset IOS_DISTRIBUTION_PRIVATE_KEY IOS_DISTRIBUTION_CERTIFICATE
openssl x509 -inform DER -in "$work/cert.der" -out "$work/cert.pem"
password="$(openssl rand -hex 24)"
export P12_PASSWORD="$password"
openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 \
  -passout env:P12_PASSWORD -out "$work/identity.p12"
unset P12_PASSWORD

keychain="$RUNNER_TEMP/testflight.keychain-db"
security create-keychain -p "$password" "$keychain"
security unlock-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security import "$work/identity.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain" "$HOME/Library/Keychains/login.keychain-db"

options="$RUNNER_TEMP/TestFlightExport.plist"
cp ci/TestFlightExport.plist "$options"
case "${DISTRIBUTION:-internal}" in
  internal)  plutil -replace testFlightInternalTestingOnly -bool YES "$options" ;;
  app-store) plutil -replace testFlightInternalTestingOnly -bool NO "$options" ;;
  *) echo "::error::Unknown distribution mode."; exit 1 ;;
esac
profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profile_dir"
for target in app widget; do
  bundle=com.swarittumuluri.spriteisland
  if [[ "$target" == widget ]]; then
    bundle="$bundle.widget"
    printf '%s' "$IOS_WIDGET_PROFILE" | base64 -D > "$work/profile"
  else
    printf '%s' "$IOS_APP_PROFILE" | base64 -D > "$work/profile"
  fi
  security cms -D -i "$work/profile" -o "$work/$target.plist"
  app_id=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$work/$target.plist")
  team=$(/usr/libexec/PlistBuddy -c 'Print :teamID' "$options")
  if [[ "$app_id" != "$team.$bundle" ]]; then
    echo "::error::The $target provisioning profile does not match $bundle."
    exit 1
  fi
  uuid=$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$work/$target.plist")
  cp "$work/profile" "$profile_dir/$uuid.mobileprovision"
  /usr/libexec/PlistBuddy -c "Add :provisioningProfiles:$bundle string $uuid" "$options"
done
