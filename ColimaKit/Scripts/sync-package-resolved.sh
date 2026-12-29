#!/bin/bash
# Not a plain copy: originHash differs between the package's and Xcode's Package.resolved by design.
# CI also runs this on Linux.
set -euo pipefail

cd "$(dirname "$0")/../.."
package_resolved=ColimaKit/Package.resolved
xcode_resolved=ColimaGUI.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved

origin_hash=$(jq -er .originHash "$xcode_resolved")
sed "s/\"originHash\" : \"[^\"]*\"/\"originHash\" : \"$origin_hash\"/" "$package_resolved" > "$xcode_resolved"
