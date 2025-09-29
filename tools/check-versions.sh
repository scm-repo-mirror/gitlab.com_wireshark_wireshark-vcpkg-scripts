#!/bin/bash

REPO_DIR="$( dirname "$0" )/.."

SINGLE_PACKAGES=()

while read -r PKG_GLCI ; do
    PKG_GLCI=${PKG_GLCI%/gitlab-ci.yml}
    PKG_GLCI=${PKG_GLCI##*/}
    SINGLE_PACKAGES+=("${PKG_GLCI%/gitlab-ci.yml}")
done < <( grep -l "extends: *.build-vcpkg-single" "$REPO_DIR"/*/gitlab-ci.yml )

printf "\n"
printf "vcpkg single\n"
printf "%-15s %10s %10s\n" "Package" "Our ver" "vcpkg ver"

for PKG in "${SINGLE_PACKAGES[@]}" ; do
    WIN_VER=$(grep '^  *PKG_VERSION' "$REPO_DIR/$PKG/gitlab-ci.yml" | awk '{gsub(/["${}]/, "", $2); print $2}')
    WIN_VER=${WIN_VER%-*}
    if [[ $WIN_VER == MACOS_*_VERSION ]] ; then
        WIN_VER=$(grep "${WIN_VER}:" "$REPO_DIR/.gitlab-ci.yml" | awk '{gsub(/"/, "", $2); print $2}')
    fi

    VCPKG_VER=$(
        curl --silent "https://raw.githubusercontent.com/microsoft/vcpkg/master/ports/$PKG/vcpkg.json" |
            jq --raw-output '.version // ."version-string" // ."version-semver"'
    )
    VCPKG_VER=${VCPKG_VER%\"}
    VCPKG_VER=${VCPKG_VER#\"}

    APPEND=""
    if [ "$WIN_VER" != "$VCPKG_VER" ] ; then
        APPEND=" ⬅︎"
    fi

    printf "%-15s %10s %10s%s\n" "$PKG" "$WIN_VER" "$VCPKG_VER" "$APPEND"
done

# glib bundle
CURRENT_VCPKG_TAG=$(awk '/CURRENT_VCPKG_TAG:/ {gsub(/"/, "", $2); print $2}' "$REPO_DIR/.gitlab-ci.yml")
VE_COMMIT=$(awk '/PORT_VCPKG_COMMIT:/ {gsub(/"/, "", $2); print $2}' "$REPO_DIR/glib/gitlab-ci.yml")

if [[ $VE_COMMIT == *CURRENT_VCPKG_TAG* ]] ; then
    VE_COMMIT=$CURRENT_VCPKG_TAG
fi

printf "\n"
printf "GLib2 bundle\n"
printf "%-15s %12s %12s %12s\n" "Package" "Windows ver" "macOS ver" "vcpkg ver"

# XXX Add libiconv and zlib when we have a commit that includes vcpkg.json.
for PKG in gettext glib libxml2 pcre2 ; do
    WIN_VER=$(
        curl --silent "https://raw.githubusercontent.com/microsoft/vcpkg/$VE_COMMIT/ports/$PKG/vcpkg.json" |
            jq --raw-output '.version // ."version-string" // ."version-semver"'
    )

    PKG_UPPER=$(echo "$PKG" | tr '[:lower:]' '[:upper:]' | tr '-' '_')
    MAC_VER=$(grep "MACOS_${PKG_UPPER}_VERSION:" .gitlab-ci.yml)
    MAC_VER=${MAC_VER#*\"}
    MAC_VER=${MAC_VER%*\"}

    VCPKG_VER=$(
        curl --silent "https://raw.githubusercontent.com/microsoft/vcpkg/master/ports/$PKG/vcpkg.json" |
            jq --raw-output '.version // ."version-string" // ."version-semver"'
    )

    APPEND=""
    if [[ $WIN_VER != "$VCPKG_VER" ]] || [[ $MAC_VER != "$VCPKG_VER" ]] ; then
        APPEND=" ⬅︎"
    fi

    printf "%-15s %12s %12s %12s%s\n" "$PKG" "$WIN_VER" "$MAC_VER" "$VCPKG_VER" "$APPEND"
done

# release-monitoring.org
RMO_PACKAGES=()

while read -r PKG_GLCI ; do
    PKG_GLCI=${PKG_GLCI%/gitlab-ci.yml}
    PKG_GLCI=${PKG_GLCI##*/}
    RMO_PACKAGES+=("${PKG_GLCI%/gitlab-ci.yml}")
done < <( grep -l '# release-monitoring-project-id:' "$REPO_DIR"/*/gitlab-ci.yml )

printf "\n"
printf "release-monitoring.org\n"
printf "%-15s %12s %12s %12s\n" "Package" "Windows ver" "macOS ver" "r-m.org ver"

for PKG in "${RMO_PACKAGES[@]}" ; do
    WIN_VER=$(grep '^  *PKG_VERSION:' "$REPO_DIR/$PKG/gitlab-ci.yml" | awk '{gsub(/["${}]/, "", $2); print $2}')
    WIN_VER=${WIN_VER%-*}
    if [[ $WIN_VER == MACOS_*_VERSION ]] ; then
        WIN_VER=$(grep "${WIN_VER}:" "$REPO_DIR/.gitlab-ci.yml" | awk '{gsub(/"/, "", $2); print $2}')
    fi

    if [[ $PKG =~ ^(libpcap|krb5)$ ]] ; then
        MAC_VER="-"
    else
        PKG_UPPER=$(echo "$PKG" | tr '[:lower:]' '[:upper:]' | tr '-' '_')
        MAC_VER=$(grep "MACOS_${PKG_UPPER}_VERSION:" .gitlab-ci.yml)
        MAC_VER=${MAC_VER#*\"}
        MAC_VER=${MAC_VER%*\"}
    fi

    RMO_PROJ=$(grep '# release-monitoring-project-id:' "$REPO_DIR/$PKG/gitlab-ci.yml" | awk '{print $3}')

    if [ -z "$RMO_PROJ" ] ; then
        continue
    fi

    RMO_VER=$(
        curl --silent "https://release-monitoring.org/api/v2/versions/?project_id=$RMO_PROJ" |
            jq --raw-output '.latest_version'
    )
    if [[ $PKG == krb5 ]] ; then
        RMO_VER=${RMO_VER%-final}
    fi

    APPEND=""
    if [[ $WIN_VER != "$RMO_VER" ]] || [[ ! $MAC_VER =~ ^(-|$RMO_VER) ]] ; then
        APPEND=" ⬅︎"
    fi

    printf "%-15s %12s %12s %12s%s\n" "$PKG" "$WIN_VER" "$MAC_VER" "$RMO_VER" "$APPEND"
done
